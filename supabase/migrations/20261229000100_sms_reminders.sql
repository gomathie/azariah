-- SMS reminders for Premium (ADR-015, amended 2026-12-14; design docs/superpowers/specs/2026-12-18-sms-reminders-design.md).
-- The Edge Function `sms-send` reserves a slot here as the signed-in person, sends through mNotify (Arkesel as
-- backup), then records the answer with the service role. One row per operation id: a repeated tap never sends
-- twice and never counts twice. 50 a month per shop; a tap counts once whatever the number of SMS parts.

create table public.sms_messages (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  contact_id uuid references public.contacts (id) on delete set null,
  client_operation_id uuid not null unique,
  phone text not null check (phone ~ '^233[0-9]{9}$'),
  body text check (body is null or char_length(body) <= 480),
  status text not null default 'sending' check (status in ('sending', 'sent', 'failed')),
  provider text check (provider is null or provider in ('mnotify', 'arkesel')),
  provider_ref text check (provider_ref is null or char_length(provider_ref) <= 200),
  sent_by uuid references auth.users (id) on delete set null,
  month date not null,
  created_at timestamptz not null default now(),
  finished_at timestamptz
);
create index sms_messages_month_idx on public.sms_messages (business_id, month) where status in ('sending', 'sent');
create index sms_messages_contact_idx on public.sms_messages (contact_id);
alter table public.sms_messages enable row level security;
revoke all on public.sms_messages from public, anon, authenticated;

create or replace function public.sms_monthly_limit()
returns integer language sql immutable set search_path = public, pg_temp as $$ select 50 $$;
revoke all on function public.sms_monthly_limit() from public, anon, authenticated;

-- Ghana only for now: 0XXXXXXXXX becomes 233XXXXXXXXX; 233XXXXXXXXX stays; anything else is null.
create or replace function public.sms_ghana_number(p_phone text)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
declare
  v text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
begin
  if v ~ '^0[0-9]{9}$' then return '233' || substr(v, 2); end if;
  if v ~ '^233[0-9]{9}$' then return v; end if;
  return null;
end $$;
revoke all on function public.sms_ghana_number(text) from public, anon, authenticated;

-- SMS counted this month (sending or sent), in the shop's own time zone.
create or replace function public.sms_used(p_business_id uuid)
returns integer language sql stable security definer set search_path = public, pg_temp as $$
  select count(*)::integer from public.sms_messages
  where business_id = p_business_id
    and month = date_trunc('month', public.shop_today(p_business_id))::date
    and status in ('sending', 'sent');
$$;
revoke all on function public.sms_used(uuid) from public, anon, authenticated;

-- Reserve one SMS for one customer. A repeat with the same operation id answers what happened the first time:
-- sent, maybe_sent (the provider never answered; nothing is sent again), or, after a clear failure, a fresh try.
create or replace function public.rpc_sms_reserve(p_client_operation_id uuid, p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_row public.sms_messages%rowtype;
  v_found boolean;
  v_contact public.contacts%rowtype;
  v_phone text;
  v_owed bigint;
  v_used integer;
  v_limit integer := public.sms_monthly_limit();
  v_month date;
  v_token text;
  v_id uuid;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'collect');
  if p_client_operation_id is null or p_contact_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  -- One shop at a time, so two taps at 49 cannot both pass.
  perform pg_advisory_xact_lock(hashtextextended('sms:' || p_business_id::text, 0));

  select * into v_row from public.sms_messages where client_operation_id = p_client_operation_id;
  v_found := found;
  if v_found then
    if v_row.business_id <> p_business_id or v_row.contact_id is distinct from p_contact_id then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
    if v_row.status in ('sent', 'sending') then
      return jsonb_build_object('state', case v_row.status when 'sent' then 'sent' else 'maybe_sent' end,
                                'used', public.sms_used(p_business_id), 'limit', v_limit);
    end if;
  end if;

  select * into v_contact from public.contacts where id = p_contact_id and business_id = p_business_id;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  v_phone := public.sms_ghana_number(v_contact.phone);
  if v_phone is null then raise exception 'AZ_SMS_BAD_NUMBER' using errcode = '22023'; end if;
  select coalesce(sum(d.left_minor), 0)::bigint into v_owed from public.open_debts(p_business_id, p_contact_id) d;
  if v_owed <= 0 then raise exception 'AZ_NOTHING_OWED' using errcode = '22023'; end if;
  v_used := public.sms_used(p_business_id);
  if v_used >= v_limit then raise exception 'AZ_SMS_USED_UP' using errcode = '22023'; end if;

  -- The customer's link, made the same way as for WhatsApp.
  select token into v_token from public.customer_statement_shares
  where contact_id = p_contact_id and revoked_at is null for update;
  if v_token is null then
    v_token := public.new_share_token();
    insert into public.customer_statement_shares (business_id, contact_id, token, created_by)
    values (p_business_id, p_contact_id, v_token, auth.uid());
    perform public.audit(p_business_id, 'customer.statement_shared', 'contact', p_contact_id, null);
  end if;

  v_month := date_trunc('month', public.shop_today(p_business_id))::date;
  if v_found then
    update public.sms_messages
      set status = 'sending', phone = v_phone, provider = null, provider_ref = null, finished_at = null,
          sent_by = auth.uid(), month = v_month
      where id = v_row.id;
    v_id := v_row.id;
  else
    insert into public.sms_messages (business_id, contact_id, client_operation_id, phone, sent_by, month)
    values (p_business_id, p_contact_id, p_client_operation_id, v_phone, auth.uid(), v_month)
    returning id into v_id;
  end if;

  return jsonb_build_object(
    'state', 'reserved', 'id', v_id, 'phone', v_phone, 'name', v_contact.name, 'amount_minor', v_owed,
    'currency_code', (select currency_code from public.businesses where id = p_business_id),
    'shop', (select name from public.businesses where id = p_business_id),
    'momo_number', (select momo_number from public.collect_settings where business_id = p_business_id),
    'token', v_token, 'used', v_used + 1, 'limit', v_limit);
end $$;
revoke all on function public.rpc_sms_reserve(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_sms_reserve(uuid, uuid, uuid) to authenticated;

-- The function's answer after calling the providers. Service role only. Only a row still sending changes.
create or replace function public.sms_finish(p_id uuid, p_status text, p_provider text, p_ref text, p_body text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_row public.sms_messages%rowtype;
begin
  if p_status not in ('sent', 'failed') or (p_status = 'sent' and p_provider not in ('mnotify', 'arkesel')) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.sms_messages
    set status = p_status, provider = case when p_status = 'sent' then p_provider end,
        provider_ref = left(p_ref, 200), body = left(p_body, 480), finished_at = now()
    where id = p_id and status = 'sending'
    returning * into v_row;
  if not found then
    select * into v_row from public.sms_messages where id = p_id;
    if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  elsif p_status = 'sent' then
    if v_row.contact_id is not null then
      insert into public.debt_reminders (business_id, contact_id, sent_by) values (v_row.business_id, v_row.contact_id, v_row.sent_by);
    end if;
    insert into public.audit_events (business_id, actor_id, action, entity_type, entity_id, data)
    values (v_row.business_id, v_row.sent_by, 'customer.sms_sent', 'contact', v_row.contact_id,
            jsonb_build_object('provider', p_provider));
  end if;
  return jsonb_build_object('state', v_row.status, 'used', public.sms_used(v_row.business_id), 'limit', public.sms_monthly_limit());
end $$;
revoke all on function public.sms_finish(uuid, text, text, text, text) from public, anon, authenticated;
grant execute on function public.sms_finish(uuid, text, text, text, text) to service_role;

-- SMS used this month, for the shop's own screen.
create or replace function public.rpc_sms_allowance(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'collect');
  return jsonb_build_object('used', public.sms_used(p_business_id), 'limit', public.sms_monthly_limit());
end $$;
revoke all on function public.rpc_sms_allowance(uuid) from public, anon;
grant execute on function public.rpc_sms_allowance(uuid) to authenticated;

-- SMS used this month, for the Admin console's shop panel.
create or replace function public.rpc_admin_shop_sms(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_platform_admin('view_shops');
  perform public.assert_admin_sees_shop(p_business_id);
  return jsonb_build_object('used', public.sms_used(p_business_id), 'limit', public.sms_monthly_limit());
end $$;
revoke all on function public.rpc_admin_shop_sms(uuid) from public, anon;
grant execute on function public.rpc_admin_shop_sms(uuid) to authenticated;
