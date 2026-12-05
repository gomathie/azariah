-- Early features 1 and 2 (ADR-015): "Get your money back" (`collect`) and "Your name on your receipts"
-- (`branding`). Both stay hidden until the team switches them on for a shop (20261213000100).

-- ---------------------------------------------------------------------------------------------------------
-- 1. collect: who to chase today, a record of each reminder, and a statement the customer opens by link.
-- ---------------------------------------------------------------------------------------------------------

create table public.collect_settings (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  momo_number text check (momo_number is null or momo_number ~ '^[0-9+ ]{6,20}$'),
  momo_name text check (momo_name is null or char_length(momo_name) between 1 and 60),
  remind_every_days integer not null default 7 check (remind_every_days between 1 and 60),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);
alter table public.collect_settings enable row level security;
revoke all on public.collect_settings from public, anon, authenticated;
create trigger collect_settings_clean before insert or update on public.collect_settings
  for each row execute function public.clean_text_columns('momo_name');

create table public.debt_reminders (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  contact_id uuid not null references public.contacts (id) on delete cascade,
  sent_by uuid references auth.users (id) on delete set null,
  sent_at timestamptz not null default now()
);
create index debt_reminders_contact_idx on public.debt_reminders (business_id, contact_id, sent_at desc);
alter table public.debt_reminders enable row level security;
revoke all on public.debt_reminders from public, anon, authenticated;

create table public.customer_statement_shares (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  contact_id uuid not null references public.contacts (id) on delete cascade,
  token text not null unique check (token ~ '^[A-Za-z0-9_-]{22}$'),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
create unique index customer_statement_shares_one_active_idx
  on public.customer_statement_shares (contact_id) where revoked_at is null;
create index customer_statement_shares_business_idx on public.customer_statement_shares (business_id, created_at desc);
alter table public.customer_statement_shares enable row level security;
revoke all on public.customer_statement_shares from public, anon, authenticated;

-- Each debt still open for one customer: what was sold on credit and what is left of it.
create or replace function public.open_debts(p_business_id uuid, p_contact_id uuid default null)
returns table (contact_id uuid, business_date date, description text, amount_minor bigint, left_minor bigint)
language sql stable security definer
set search_path = public, pg_temp
as $$
  select r.contact_id, t.business_date, coalesce(t.description, ''), r.amount_minor,
         (r.amount_minor - coalesce((select sum(a.amount_minor) from public.credit_allocations a
                                     where a.receivable_id = r.id), 0))::bigint
  from public.receivables r
  join public.transactions t on t.id = r.transaction_id
  where r.business_id = p_business_id and r.status <> 'reversed'
    and (p_contact_id is null or r.contact_id = p_contact_id);
$$;
revoke all on function public.open_debts(uuid, uuid) from public, anon, authenticated;

-- Who owes, oldest debt first, and who is due for a reminder today.
create or replace function public.rpc_collect_list(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_days integer;
  v_today date := public.shop_today(p_business_id);
  v_rows jsonb;
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'collect');
  select coalesce((select remind_every_days from public.collect_settings where business_id = p_business_id), 7) into v_days;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.due desc, x.oldest_date, x.name), '[]'::jsonb) into v_rows
  from (
    select o.contact_id, c.name, c.phone, o.outstanding_minor, o.oldest_date,
           (v_today - o.oldest_date) as days_owing,
           lr.last_reminded_at,
           (lr.last_reminded_at is null or lr.last_reminded_at < now() - make_interval(days => v_days)) as due
    from (
      select d.contact_id, sum(d.left_minor)::bigint as outstanding_minor,
             min(d.business_date) filter (where d.left_minor > 0) as oldest_date
      from public.open_debts(p_business_id) d
      group by d.contact_id
      having sum(d.left_minor) > 0
    ) o
    join public.contacts c on c.id = o.contact_id
    left join lateral (
      select max(r.sent_at) as last_reminded_at from public.debt_reminders r
      where r.business_id = p_business_id and r.contact_id = o.contact_id
    ) lr on true
  ) x;

  return jsonb_build_object(
    'settings', (select jsonb_build_object('momo_number', s.momo_number, 'momo_name', s.momo_name,
                                           'remind_every_days', coalesce(s.remind_every_days, 7))
                 from (select 1) one
                 left join public.collect_settings s on s.business_id = p_business_id),
    'total_minor', coalesce((select sum((r ->> 'outstanding_minor')::bigint) from jsonb_array_elements(v_rows) r), 0),
    'due_count', (select count(*) from jsonb_array_elements(v_rows) r where (r ->> 'due')::boolean),
    'customers', v_rows);
end $$;
revoke all on function public.rpc_collect_list(uuid) from public, anon;
grant execute on function public.rpc_collect_list(uuid) to authenticated;

create or replace function public.rpc_save_collect_settings(
  p_client_operation_id uuid, p_business_id uuid, p_momo_number text, p_momo_name text, p_remind_every_days integer
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_number text := nullif(btrim(coalesce(p_momo_number, '')), '');
  v_name text := nullif(btrim(public.clean_text(coalesce(p_momo_name, ''))), '');
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'collect');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null
     or (v_number is not null and v_number !~ '^[0-9+ ]{6,20}$')
     or (v_name is not null and char_length(v_name) > 60)
     or coalesce(p_remind_every_days, 7) not between 1 and 60 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  insert into public.collect_settings (business_id, momo_number, momo_name, remind_every_days, updated_by)
  values (p_business_id, v_number, v_name, coalesce(p_remind_every_days, 7), auth.uid())
  on conflict (business_id) do update
    set momo_number = excluded.momo_number, momo_name = excluded.momo_name,
        remind_every_days = excluded.remind_every_days, updated_at = now(), updated_by = excluded.updated_by;
  perform public.audit(p_business_id, 'collect.settings_saved', 'business', p_business_id, null);
  v_result := jsonb_build_object('momo_number', v_number, 'momo_name', v_name,
                                 'remind_every_days', coalesce(p_remind_every_days, 7));
  return public.sync_record(p_business_id, p_client_operation_id, 'save_collect_settings', v_result);
end $$;
revoke all on function public.rpc_save_collect_settings(uuid, uuid, text, text, integer) from public, anon;
grant execute on function public.rpc_save_collect_settings(uuid, uuid, text, text, integer) to authenticated;

-- A reminder was sent (the person tapped "Send reminder"). Azaria sends nothing by itself.
create or replace function public.rpc_log_reminder(p_client_operation_id uuid, p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'collect');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null
     or not exists (select 1 from public.contacts where id = p_contact_id and business_id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  insert into public.debt_reminders (business_id, contact_id, sent_by) values (p_business_id, p_contact_id, auth.uid());
  v_result := jsonb_build_object('contact_id', p_contact_id, 'sent_at', now());
  return public.sync_record(p_business_id, p_client_operation_id, 'log_reminder', v_result);
end $$;
revoke all on function public.rpc_log_reminder(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_log_reminder(uuid, uuid, uuid) to authenticated;

-- Make (or return) the link to one customer's statement.
create or replace function public.rpc_share_customer_statement(p_client_operation_id uuid, p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_token text;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'collect');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null
     or not exists (select 1 from public.contacts where id = p_contact_id and business_id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  select token into v_token from public.customer_statement_shares
  where contact_id = p_contact_id and revoked_at is null for update;
  if v_token is null then
    v_token := public.new_share_token();
    insert into public.customer_statement_shares (business_id, contact_id, token, created_by)
    values (p_business_id, p_contact_id, v_token, auth.uid());
    perform public.audit(p_business_id, 'customer.statement_shared', 'contact', p_contact_id, null);
  end if;
  v_result := jsonb_build_object('token', v_token);
  return public.sync_record(p_business_id, p_client_operation_id, 'share_customer_statement', v_result);
end $$;
revoke all on function public.rpc_share_customer_statement(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_share_customer_statement(uuid, uuid, uuid) to authenticated;

-- Turn the link off. Never needs the feature, so a shop can always stop a link.
create or replace function public.rpc_stop_customer_statement(p_client_operation_id uuid, p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_count integer;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.customer_statement_shares set revoked_at = now()
  where business_id = p_business_id and contact_id = p_contact_id and revoked_at is null;
  get diagnostics v_count = row_count;
  if v_count > 0 then
    perform public.audit(p_business_id, 'customer.statement_share_stopped', 'contact', p_contact_id, null);
  end if;
  v_result := jsonb_build_object('stopped', v_count > 0);
  return public.sync_record(p_business_id, p_client_operation_id, 'stop_customer_statement', v_result);
end $$;
revoke all on function public.rpc_stop_customer_statement(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_stop_customer_statement(uuid, uuid, uuid) to authenticated;

create or replace function public.rpc_get_customer_statement_share(p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return jsonb_build_object('token', (select token from public.customer_statement_shares
    where business_id = p_business_id and contact_id = p_contact_id and revoked_at is null));
end $$;
revoke all on function public.rpc_get_customer_statement_share(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_customer_statement_share(uuid, uuid) to authenticated;

-- What the customer sees through the link: what they still owe, as the books stand now, and how to pay.
-- Display fields only, no ids. Null for any code that is not an active link.
create or replace function public.public_get_customer_statement(p_token text)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_business uuid;
  v_contact uuid;
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{22}$' then
    return null;
  end if;
  select business_id, contact_id into v_business, v_contact from public.customer_statement_shares
  where token = p_token and revoked_at is null;
  if v_contact is null then
    return null;
  end if;
  return (
    select jsonb_build_object(
      'business_name', b.name,
      'business_phone', b.phone,
      'momo_number', s.momo_number,
      'momo_name', s.momo_name,
      'customer_name', c.name,
      'currency_code', b.currency_code,
      'as_of', public.shop_today(v_business),
      'outstanding_minor', coalesce((select sum(d.left_minor) from public.open_debts(v_business, v_contact) d), 0),
      'lines', coalesce((
        select jsonb_agg(jsonb_build_object('date', d.business_date, 'description', d.description,
                                            'amount_minor', d.amount_minor, 'left_minor', d.left_minor)
                         order by d.business_date)
        from public.open_debts(v_business, v_contact) d where d.left_minor > 0), '[]'::jsonb),
      'branding', public.document_branding(v_business))
    from public.businesses b
    join public.contacts c on c.id = v_contact
    left join public.collect_settings s on s.business_id = b.id
    where b.id = v_business);
end $$;

-- ---------------------------------------------------------------------------------------------------------
-- 2. branding: the shop's own logo and colour on invoices, receipts and statements, and no Azaria footer.
-- ---------------------------------------------------------------------------------------------------------

create table public.business_branding (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  -- A small picture kept as text (the app shrinks it first). No file storage, so nothing public to guess.
  logo text check (logo is null or (char_length(logo) <= 120000 and logo ~ '^data:image/(png|jpeg);base64,[A-Za-z0-9+/=]+$')),
  colour text check (colour is null or colour ~ '^#[0-9a-f]{6}$'),
  hide_footer boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);
alter table public.business_branding enable row level security;
revoke all on public.business_branding from public, anon, authenticated;

-- What a document carries. Null when the team has not switched branding on for the shop.
create or replace function public.document_branding(p_business_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object('logo', r.logo, 'colour', r.colour, 'hide_footer', r.hide_footer)
  from public.business_branding r
  where r.business_id = p_business_id and public.feature_switched_on(p_business_id, 'branding');
$$;
revoke all on function public.document_branding(uuid) from public, anon, authenticated;

revoke all on function public.public_get_customer_statement(text) from public;
grant execute on function public.public_get_customer_statement(text) to anon, authenticated;

create or replace function public.rpc_get_branding(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'branding');
  return coalesce(
    (select jsonb_build_object('logo', r.logo, 'colour', r.colour, 'hide_footer', r.hide_footer)
     from public.business_branding r where r.business_id = p_business_id),
    jsonb_build_object('logo', null, 'colour', null, 'hide_footer', false));
end $$;
revoke all on function public.rpc_get_branding(uuid) from public, anon;
grant execute on function public.rpc_get_branding(uuid) to authenticated;

create or replace function public.rpc_save_branding(
  p_client_operation_id uuid, p_business_id uuid, p_logo text, p_colour text, p_hide_footer boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_colour text := nullif(lower(btrim(coalesce(p_colour, ''))), '');
  v_logo text := nullif(p_logo, '');
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'branding');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null
     or (v_colour is not null and v_colour !~ '^#[0-9a-f]{6}$')
     or (v_logo is not null and (char_length(v_logo) > 120000
                                 or v_logo !~ '^data:image/(png|jpeg);base64,[A-Za-z0-9+/=]+$')) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  insert into public.business_branding (business_id, logo, colour, hide_footer, updated_by)
  values (p_business_id, v_logo, v_colour, coalesce(p_hide_footer, false), auth.uid())
  on conflict (business_id) do update
    set logo = excluded.logo, colour = excluded.colour, hide_footer = excluded.hide_footer,
        updated_at = now(), updated_by = excluded.updated_by;
  perform public.audit(p_business_id, 'branding.saved', 'business', p_business_id,
    jsonb_build_object('has_logo', v_logo is not null, 'colour', v_colour, 'hide_footer', coalesce(p_hide_footer, false)));
  v_result := jsonb_build_object('saved', true);
  return public.sync_record(p_business_id, p_client_operation_id, 'save_branding', v_result);
end $$;
revoke all on function public.rpc_save_branding(uuid, uuid, text, text, boolean) from public, anon;
grant execute on function public.rpc_save_branding(uuid, uuid, text, text, boolean) to authenticated;

-- Invoices and receipts carry the branding, for the shop and for a customer with a link.
do $$
declare
  v_def text;
  v_old text := '''paid_into'', (';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'document_payload';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'branding: the document payload has changed shape';
  end if;
  if position('document_branding' in v_def) = 0 then
    execute replace(v_def, v_old, '''branding'', public.document_branding(d.business_id),' || E'\n    ' || v_old);
  end if;
end $$;
