-- Account managers (ADR-013).
--
-- An account manager brings shops to Azaria with a personal code or link. A shop that signs up
-- through it is linked to them, and each time a linked shop pays for Azaria Plus the manager
-- earns a share: the shop's own rate if a superadmin set one, else the manager's rate, else the
-- default (5%).
--
-- Rules this migration enforces:
--   1. Account managers are NOT platform admins. They live in their own table and can never open
--      a shop or read its books. They see their shops' names, state and Plus payments only.
--   2. A share is earned only on money that came in. It is written in billing_mark_paid, the one
--      place a payment becomes paid (ADR-010), once per payment, with the rate copied onto the row
--      so a later rate change never rewrites what is already owed.
--   3. A share can be paid out only after a hold (14 days by default), so a refund inside that
--      time never needs money back from a manager.
--   4. Only a superadmin adds managers, sets rates, moves shops and records payouts.
--   5. A manager earns nothing from their own shop.
--
-- Live data: shops that exist today stay without a manager until a superadmin assigns one, and no
-- share is created for payments made before that. Shop set-up keeps working for a phone that still
-- runs the older site: the six values it sends are accepted as before.

-- ---------------------------------------------------------------------------
-- tables (closed to the API: only the functions below touch them)
-- ---------------------------------------------------------------------------
create table public.account_manager_settings (
  id boolean primary key default true check (id),
  default_percent numeric(5,2) not null default 5 check (default_percent between 0 and 50),
  -- Days between a payment and the day its share may be paid out.
  hold_days integer not null default 14 check (hold_days between 0 and 90),
  -- Payouts below this are left to add up. GHS 50.00 by default.
  min_payout_minor bigint not null default 5000 check (min_payout_minor >= 0),
  updated_at timestamptz not null default now()
);
insert into public.account_manager_settings (id) values (true);
alter table public.account_manager_settings enable row level security;
revoke all on public.account_manager_settings from anon, authenticated;

create table public.account_managers (
  user_id uuid primary key references auth.users (id) on delete restrict,
  -- Capitals and digits only, so a code can be read out over the phone.
  code text not null unique check (code ~ '^[A-Z0-9]{4,12}$'),
  -- null means "use the default rate".
  percent numeric(5,2) check (percent is null or percent between 0 and 50),
  active boolean not null default true,
  note text check (note is null or length(note) <= 200),
  added_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.account_managers enable row level security;
revoke all on public.account_managers from anon, authenticated;

-- One row per shop at most. A row with no manager holds only the "who told you" answer.
create table public.shop_referrals (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  account_manager_id uuid references public.account_managers (user_id) on delete set null,
  -- null means "use the manager's rate".
  percent numeric(5,2) check (percent is null or percent between 0 and 50),
  source text not null check (source in ('code', 'link', 'admin')),
  heard_from text check (heard_from is null or length(heard_from) <= 120),
  assigned_by uuid references auth.users (id) on delete set null,
  assigned_at timestamptz not null default now()
);
create index shop_referrals_manager_idx on public.shop_referrals (account_manager_id, assigned_at desc);
alter table public.shop_referrals enable row level security;
revoke all on public.shop_referrals from anon, authenticated;

create table public.commissions (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null unique references public.billing_payments (id) on delete restrict,
  account_manager_id uuid not null references public.account_managers (user_id) on delete restrict,
  business_id uuid not null references public.businesses (id) on delete restrict,
  base_amount_minor bigint not null check (base_amount_minor > 0),
  percent numeric(5,2) not null check (percent between 0 and 50),
  amount_minor bigint not null check (amount_minor > 0),
  currency_code char(3) not null,
  status text not null default 'owed' check (status in ('owed', 'paid_out', 'cancelled')),
  payable_at timestamptz not null,
  paid_out_at timestamptz,
  paid_out_by uuid references auth.users (id) on delete set null,
  payout_reference text check (payout_reference is null or length(payout_reference) <= 80),
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 200),
  created_at timestamptz not null default now()
);
create index commissions_manager_idx on public.commissions (account_manager_id, created_at desc);
create index commissions_business_idx on public.commissions (business_id);
create index commissions_owed_idx on public.commissions (payable_at) where status = 'owed';
alter table public.commissions enable row level security;
revoke all on public.commissions from anon, authenticated;

-- ---------------------------------------------------------------------------
-- helpers (none can be called from the browser)
-- ---------------------------------------------------------------------------
create or replace function public.is_account_manager()
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.account_managers where user_id = auth.uid() and active);
$$;
revoke all on function public.is_account_manager() from public, anon, authenticated;

create or replace function public.assert_account_manager()
returns void
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not public.is_account_manager() then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
end $$;
revoke all on function public.assert_account_manager() from public, anon, authenticated;

-- " az-k7p2q " and "AZK7P2Q" are the same code. Nothing left means no code.
create or replace function public.normalise_referral_code(p_code text)
returns text
language sql immutable
set search_path = public, pg_temp
as $$
  select nullif(upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), '');
$$;
revoke all on function public.normalise_referral_code(text) from public, anon, authenticated;

-- Six characters with no 0, O, 1, I or L, so a code survives being read out or written by hand.
create or replace function public.new_referral_code()
returns text
language plpgsql volatile security definer
set search_path = public, pg_temp
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code text;
begin
  loop
    select string_agg(substr(v_alphabet, 1 + floor(random() * length(v_alphabet))::int, 1), '')
    into v_code from generate_series(1, 6);
    exit when not exists (select 1 from public.account_managers where code = v_code);
  end loop;
  return v_code;
end $$;
revoke all on function public.new_referral_code() from public, anon, authenticated;

-- A rate must be between 0 and 50 with at most two decimals. null is allowed (follow the default).
create or replace function public.commission_percent_ok(p_percent numeric)
returns boolean
language sql immutable
set search_path = public, pg_temp
as $$
  select p_percent is null or (p_percent between 0 and 50 and p_percent = round(p_percent, 2));
$$;
revoke all on function public.commission_percent_ok(numeric) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- superadmin: managers and the rules
-- ---------------------------------------------------------------------------
-- Adds a manager, or changes one. The person must already have an Azaria account.
create or replace function public.rpc_admin_save_account_manager(
  p_email text, p_percent numeric default null, p_code text default null, p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_user uuid;
  v_code text := public.normalise_referral_code(p_code);
  v_row public.account_managers;
  v_default numeric;
begin
  perform public.assert_super_admin();
  if p_email is null or length(btrim(p_email)) not between 3 and 320
     or not public.commission_percent_ok(p_percent)
     or (p_note is not null and length(p_note) > 200)
     or (p_code is not null and btrim(p_code) <> '' and (v_code is null or length(v_code) not between 4 and 12)) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select id into v_user from auth.users where lower(email) = lower(btrim(p_email));
  if v_user is null then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  begin
    insert into public.account_managers as m (user_id, code, percent, note, added_by)
    values (v_user, coalesce(v_code, public.new_referral_code()), p_percent,
            public.clean_text(nullif(btrim(p_note), '')), auth.uid())
    on conflict (user_id) do update
      set code = coalesce(v_code, m.code),
          percent = p_percent,
          note = coalesce(excluded.note, m.note),
          active = true,
          updated_at = now()
    returning * into v_row;
  exception when unique_violation then
    raise exception 'AZ_CODE_TAKEN' using errcode = '22023';
  end;

  select default_percent into v_default from public.account_manager_settings;
  perform public.audit(null, 'account_manager.saved', 'account_manager', v_user,
    jsonb_build_object('code', v_row.code, 'percent', v_row.percent));
  return jsonb_build_object('user_id', v_user, 'email', lower(btrim(p_email)), 'code', v_row.code,
    'percent', v_row.percent, 'effective_percent', coalesce(v_row.percent, v_default), 'active', v_row.active);
end $$;
revoke all on function public.rpc_admin_save_account_manager(text, numeric, text, text) from public, anon;
grant execute on function public.rpc_admin_save_account_manager(text, numeric, text, text) to authenticated;

-- Turning a manager off keeps their shops and what they have earned. They earn nothing new and
-- their code stops linking shops.
create or replace function public.rpc_admin_set_account_manager_active(p_user_id uuid, p_active boolean)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_super_admin();
  if p_active is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.account_managers set active = p_active, updated_at = now() where user_id = p_user_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  perform public.audit(null, case when p_active then 'account_manager.activated' else 'account_manager.deactivated' end,
    'account_manager', p_user_id, null);
  return jsonb_build_object('user_id', p_user_id, 'active', p_active);
end $$;
revoke all on function public.rpc_admin_set_account_manager_active(uuid, boolean) from public, anon;
grant execute on function public.rpc_admin_set_account_manager_active(uuid, boolean) to authenticated;

create or replace function public.rpc_admin_save_commission_settings(
  p_default_percent numeric, p_hold_days integer, p_min_payout_minor bigint
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_super_admin();
  if p_default_percent is null or not public.commission_percent_ok(p_default_percent)
     or p_hold_days is null or p_hold_days not between 0 and 90
     or p_min_payout_minor is null or p_min_payout_minor < 0 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.account_manager_settings
  set default_percent = p_default_percent, hold_days = p_hold_days, min_payout_minor = p_min_payout_minor,
      updated_at = now();
  perform public.audit(null, 'account_manager.settings_saved', 'account_manager_settings', null,
    jsonb_build_object('default_percent', p_default_percent, 'hold_days', p_hold_days,
      'min_payout_minor', p_min_payout_minor));
  return jsonb_build_object('default_percent', p_default_percent, 'hold_days', p_hold_days,
    'min_payout_minor', p_min_payout_minor);
end $$;
revoke all on function public.rpc_admin_save_commission_settings(numeric, integer, bigint) from public, anon;
grant execute on function public.rpc_admin_save_commission_settings(numeric, integer, bigint) to authenticated;

create or replace function public.rpc_admin_list_account_managers()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_settings public.account_manager_settings;
  v_rows jsonb;
begin
  perform public.assert_super_admin();
  select * into v_settings from public.account_manager_settings;
  select coalesce(jsonb_agg(row_to_json(x) order by x.active desc, x.created_at desc), '[]'::jsonb) into v_rows
  from (
    select m.user_id, u.email, p.display_name as name, m.code, m.percent,
           coalesce(m.percent, v_settings.default_percent) as effective_percent,
           m.active, m.note, m.created_at,
           (select count(*) from public.shop_referrals r where r.account_manager_id = m.user_id) as shop_count,
           coalesce((
             select jsonb_agg(jsonb_build_object('currency_code', t.currency_code, 'waiting_minor', t.waiting,
                                                 'payable_minor', t.payable, 'paid_out_minor', t.paid))
             from (
               select c.currency_code,
                      coalesce(sum(c.amount_minor) filter (where c.status = 'owed' and c.payable_at > now()), 0) as waiting,
                      coalesce(sum(c.amount_minor) filter (where c.status = 'owed' and c.payable_at <= now()), 0) as payable,
                      coalesce(sum(c.amount_minor) filter (where c.status = 'paid_out'), 0) as paid
               from public.commissions c where c.account_manager_id = m.user_id group by c.currency_code
             ) t), '[]'::jsonb) as money
    from public.account_managers m
    join auth.users u on u.id = m.user_id
    left join public.profiles p on p.id = m.user_id
  ) x;
  return jsonb_build_object(
    'settings', jsonb_build_object('default_percent', v_settings.default_percent,
      'hold_days', v_settings.hold_days, 'min_payout_minor', v_settings.min_payout_minor),
    'rows', v_rows);
end $$;
revoke all on function public.rpc_admin_list_account_managers() from public, anon;
grant execute on function public.rpc_admin_list_account_managers() to authenticated;

-- ---------------------------------------------------------------------------
-- linking a shop at set-up
-- ---------------------------------------------------------------------------
-- The function that makes a shop keeps its body untouched. It moves to an inner name that the
-- browser cannot call, and a new outer function with the old name calls it and then links the shop.
-- A call with the six old values still lands on the outer function, because the three new ones
-- have defaults.
alter function public.rpc_create_business_and_owner(uuid, text, text, text, text, text)
  rename to create_business_core;
revoke all on function public.create_business_core(uuid, text, text, text, text, text) from public, anon, authenticated;

create function public.rpc_create_business_and_owner(
  p_client_operation_id uuid,
  p_name text,
  p_business_type text,
  p_country_code text,
  p_timezone text,
  p_currency_code text,
  p_referral_code text default null,
  p_referral_source text default 'code',
  p_heard_from text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
  v_business_id uuid;
  v_code text := public.normalise_referral_code(p_referral_code);
  v_heard text := public.clean_text(nullif(btrim(left(coalesce(p_heard_from, ''), 120)), ''));
  v_manager uuid;
begin
  -- A repeat of a call that already went through returns the first answer and links nothing new.
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  v_result := public.create_business_core(p_client_operation_id, p_name, p_business_type, p_country_code,
                                          p_timezone, p_currency_code);
  v_business_id := (v_result ->> 'business_id')::uuid;

  if v_code is not null then
    -- An unknown code, a code that was turned off, or the manager's own code links nobody.
    select m.user_id into v_manager from public.account_managers m
    where m.code = v_code and m.active and m.user_id <> auth.uid();
  end if;

  if v_manager is not null then
    insert into public.shop_referrals (business_id, account_manager_id, source, heard_from)
    values (v_business_id, v_manager, case when p_referral_source = 'link' then 'link' else 'code' end, v_heard)
    on conflict (business_id) do nothing;
    if found then
      perform public.audit(v_business_id, 'shop.referred', 'business', v_business_id,
        jsonb_build_object('account_manager_id', v_manager,
          'source', case when p_referral_source = 'link' then 'link' else 'code' end));
    end if;
  elsif v_code is not null or v_heard is not null then
    -- Nothing to link, but keep what the person told us so a superadmin can decide.
    insert into public.shop_referrals (business_id, account_manager_id, source, heard_from)
    values (v_business_id, null, 'code', coalesce(v_heard, left(v_code, 120)))
    on conflict (business_id) do nothing;
  end if;
  return v_result;
end $$;
revoke all on function public.rpc_create_business_and_owner(uuid, text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.rpc_create_business_and_owner(uuid, text, text, text, text, text, text, text, text) to authenticated;

-- Who is behind a code, for the page a shared link opens. It answers with a first name at most,
-- and only for a code that is in use, so a code cannot be used to look a person up. Anyone may
-- ask, because the person opening a link has no account yet.
create or replace function public.public_referral_inviter(p_code text)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select jsonb_build_object('valid', true, 'name',
      -- A name the person never set is the front of their email address; that is not shown.
      case when p.display_name is null or btrim(p.display_name) = ''
                or lower(btrim(p.display_name)) = lower(split_part(coalesce(u.email, ''), '@', 1))
           then null
           else left(public.clean_text(split_part(btrim(p.display_name), ' ', 1)), 40) end)
    from public.account_managers m
    join auth.users u on u.id = m.user_id
    left join public.profiles p on p.id = m.user_id
    where m.code = public.normalise_referral_code(p_code) and m.active
  ), jsonb_build_object('valid', false, 'name', null));
$$;
revoke all on function public.public_referral_inviter(text) from public;
grant execute on function public.public_referral_inviter(text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- superadmin: which shop belongs to whom
-- ---------------------------------------------------------------------------
create or replace function public.rpc_admin_shop_referral(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_result jsonb;
begin
  perform public.assert_super_admin();
  select jsonb_build_object(
    'account_manager_id', r.account_manager_id,
    'manager_email', u.email,
    'manager_name', p.display_name,
    'manager_active', m.active,
    'percent', r.percent,
    'effective_percent', case when m.user_id is null then null else coalesce(r.percent, m.percent, s.default_percent) end,
    'source', r.source,
    'heard_from', r.heard_from,
    'assigned_at', r.assigned_at)
  into v_result
  from public.shop_referrals r
  cross join public.account_manager_settings s
  left join public.account_managers m on m.user_id = r.account_manager_id
  left join auth.users u on u.id = m.user_id
  left join public.profiles p on p.id = m.user_id
  where r.business_id = p_business_id;
  return coalesce(v_result, jsonb_build_object('account_manager_id', null, 'heard_from', null));
end $$;
revoke all on function public.rpc_admin_shop_referral(uuid) from public, anon;
grant execute on function public.rpc_admin_shop_referral(uuid) to authenticated;

-- Gives a shop to a manager, moves it, or (with no manager) takes it away. Future payments only.
create or replace function public.rpc_admin_assign_shop(
  p_business_id uuid, p_account_manager_id uuid, p_reason text, p_percent numeric default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_old uuid;
  v_reason text := public.clean_text(nullif(btrim(coalesce(p_reason, '')), ''));
begin
  perform public.assert_super_admin();
  if v_reason is null or length(v_reason) > 200 or not public.commission_percent_ok(p_percent)
     or (p_account_manager_id is null and p_percent is not null) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if not exists (select 1 from public.businesses where id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if p_account_manager_id is not null then
    if not exists (select 1 from public.account_managers where user_id = p_account_manager_id) then
      raise exception 'AZ_NOT_FOUND' using errcode = '22023';
    end if;
    -- Not a manager who was turned off, and not a manager who works in this shop.
    if not exists (select 1 from public.account_managers where user_id = p_account_manager_id and active)
       or exists (select 1 from public.business_memberships bm
                  where bm.business_id = p_business_id and bm.user_id = p_account_manager_id and bm.status = 'active') then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
  end if;

  select account_manager_id into v_old from public.shop_referrals where business_id = p_business_id for update;
  insert into public.shop_referrals as r (business_id, account_manager_id, percent, source, assigned_by)
  values (p_business_id, p_account_manager_id, p_percent, 'admin', auth.uid())
  on conflict (business_id) do update
    set account_manager_id = excluded.account_manager_id, percent = excluded.percent, source = 'admin',
        assigned_by = auth.uid(), assigned_at = now();

  perform public.audit(p_business_id, 'shop.referral_changed', 'business', p_business_id,
    jsonb_build_object('from', v_old, 'to', p_account_manager_id, 'percent', p_percent, 'reason', v_reason));
  return jsonb_build_object('business_id', p_business_id, 'account_manager_id', p_account_manager_id, 'percent', p_percent);
end $$;
revoke all on function public.rpc_admin_assign_shop(uuid, uuid, text, numeric) from public, anon;
grant execute on function public.rpc_admin_assign_shop(uuid, uuid, text, numeric) to authenticated;

-- A rate for one shop. null goes back to the manager's rate. Future payments only.
create or replace function public.rpc_admin_set_shop_commission(p_business_id uuid, p_percent numeric)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_super_admin();
  if not public.commission_percent_ok(p_percent) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.shop_referrals set percent = p_percent
  where business_id = p_business_id and account_manager_id is not null;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  perform public.audit(p_business_id, 'commission.shop_rate_set', 'business', p_business_id,
    jsonb_build_object('percent', p_percent));
  return jsonb_build_object('business_id', p_business_id, 'percent', p_percent);
end $$;
revoke all on function public.rpc_admin_set_shop_commission(uuid, numeric) from public, anon;
grant execute on function public.rpc_admin_set_shop_commission(uuid, numeric) to authenticated;

-- Shops with no manager whose owner named someone at set-up. Newest first.
create or replace function public.rpc_admin_list_unassigned_shops(
  p_before timestamptz default null, p_limit integer default 25
) returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_rows jsonb;
begin
  perform public.assert_super_admin();
  select coalesce(jsonb_agg(row_to_json(x) order by x.created_at desc), '[]'::jsonb) into v_rows
  from (
    select b.id as business_id, b.name, b.business_type, b.created_at, u.email as owner_email,
           b.phone as shop_phone, r.heard_from
    from public.shop_referrals r
    join public.businesses b on b.id = r.business_id
    left join auth.users u on u.id = b.created_by
    where r.account_manager_id is null and r.heard_from is not null
      and (p_before is null or b.created_at < p_before)
    order by b.created_at desc
    limit least(greatest(coalesce(p_limit, 25), 1), 50)
  ) x;
  return v_rows;
end $$;
revoke all on function public.rpc_admin_list_unassigned_shops(timestamptz, integer) from public, anon;
grant execute on function public.rpc_admin_list_unassigned_shops(timestamptz, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- the share on every paid payment
-- ---------------------------------------------------------------------------
create or replace function public.record_commission(p_payment_id uuid)
returns void
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_payment public.billing_payments;
  v_manager uuid;
  v_percent numeric;
  v_hold integer;
  v_amount bigint;
begin
  select * into v_payment from public.billing_payments where id = p_payment_id;
  if not found or v_payment.amount_minor <= 0 then
    return;
  end if;
  select r.account_manager_id, coalesce(r.percent, m.percent, s.default_percent), s.hold_days
  into v_manager, v_percent, v_hold
  from public.shop_referrals r
  join public.account_managers m on m.user_id = r.account_manager_id and m.active
  cross join public.account_manager_settings s
  where r.business_id = v_payment.business_id;
  if not found then
    return;
  end if;
  -- Whole minor units, rounded down.
  v_amount := floor(v_payment.amount_minor * v_percent / 100)::bigint;
  if v_amount <= 0 then
    return;
  end if;
  insert into public.commissions (payment_id, account_manager_id, business_id, base_amount_minor, percent,
                                  amount_minor, currency_code, payable_at)
  values (v_payment.id, v_manager, v_payment.business_id, v_payment.amount_minor, v_percent,
          v_amount, v_payment.currency_code, now() + make_interval(days => v_hold))
  on conflict (payment_id) do nothing;
  if found then
    perform public.audit(v_payment.business_id, 'commission.earned', 'billing_payment', v_payment.id,
      jsonb_build_object('account_manager_id', v_manager, 'percent', v_percent, 'amount_minor', v_amount));
  end if;
end $$;
revoke all on function public.record_commission(uuid) from public, anon, authenticated;

-- billing_mark_paid gains one line, just before it answers for a payment it has marked paid for
-- the first time. Its body is otherwise unchanged; the block fails loudly if that line has moved.
do $$
declare
  v_def text;
  v_old constant text := E'  return jsonb_build_object(''status'', ''paid'', ''already_paid'', false, ''plus_until'', v_until);';
begin
  select pg_get_functiondef(p.oid) into strict v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'billing_mark_paid';
  if position(v_old in v_def) = 0 then
    raise exception 'account managers: billing_mark_paid has no final answer to extend';
  end if;
  execute replace(v_def, v_old, E'  perform public.record_commission(v_payment.id);\n' || v_old);
end $$;

-- ---------------------------------------------------------------------------
-- superadmin: paying managers
-- ---------------------------------------------------------------------------
-- What can be paid out today, one group per manager and currency.
create or replace function public.rpc_admin_list_payouts()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_min bigint;
  v_rows jsonb;
begin
  perform public.assert_super_admin();
  select min_payout_minor into v_min from public.account_manager_settings;
  select coalesce(jsonb_agg(row_to_json(g) order by g.total_minor desc), '[]'::jsonb) into v_rows
  from (
    select c.account_manager_id, u.email, p.display_name as name, c.currency_code,
           sum(c.amount_minor) as total_minor, count(*) as count,
           sum(c.amount_minor) >= v_min as above_minimum,
           jsonb_agg(jsonb_build_object('id', c.id, 'shop_name', b.name, 'base_amount_minor', c.base_amount_minor,
                                        'percent', c.percent, 'amount_minor', c.amount_minor,
                                        'created_at', c.created_at) order by c.created_at) as rows
    from public.commissions c
    join public.businesses b on b.id = c.business_id
    join auth.users u on u.id = c.account_manager_id
    left join public.profiles p on p.id = c.account_manager_id
    where c.status = 'owed' and c.payable_at <= now()
    group by c.account_manager_id, u.email, p.display_name, c.currency_code
  ) g;
  return jsonb_build_object('min_payout_minor', v_min, 'groups', v_rows);
end $$;
revoke all on function public.rpc_admin_list_payouts() from public, anon;
grant execute on function public.rpc_admin_list_payouts() to authenticated;

-- Records that these shares were paid to the manager (by Mobile Money or bank, outside Azaria).
-- Only shares that are owed and past their hold change; asking twice changes nothing the second time.
create or replace function public.rpc_admin_mark_commissions_paid(p_ids uuid[], p_reference text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_reference text := public.clean_text(nullif(btrim(coalesce(p_reference, '')), ''));
  v_count integer;
  v_total bigint;
  v_done uuid[];
begin
  perform public.assert_super_admin();
  if v_reference is null or length(v_reference) > 80 or p_ids is null or cardinality(p_ids) not between 1 and 500 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  with done as (
    update public.commissions
    set status = 'paid_out', paid_out_at = now(), paid_out_by = auth.uid(), payout_reference = v_reference
    where id = any (p_ids) and status = 'owed' and payable_at <= now()
    returning id, amount_minor
  )
  select count(*), coalesce(sum(amount_minor), 0), array_agg(id) into v_count, v_total, v_done from done;
  if v_count > 0 then
    perform public.audit(null, 'commission.paid_out', 'commission', null,
      jsonb_build_object('ids', to_jsonb(v_done), 'total_minor', v_total, 'reference', v_reference));
  end if;
  return jsonb_build_object('updated', v_count, 'total_minor', v_total);
end $$;
revoke all on function public.rpc_admin_mark_commissions_paid(uuid[], text) from public, anon;
grant execute on function public.rpc_admin_mark_commissions_paid(uuid[], text) to authenticated;

-- For a payment that was refunded. Only a share that has not been paid out can be cancelled.
create or replace function public.rpc_admin_cancel_commission(p_id uuid, p_reason text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_reason text := public.clean_text(nullif(btrim(coalesce(p_reason, '')), ''));
  v_business uuid;
begin
  perform public.assert_super_admin();
  if v_reason is null or length(v_reason) > 200 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.commissions set status = 'cancelled', cancel_reason = v_reason
  where id = p_id and status = 'owed'
  returning business_id into v_business;
  if not found then
    return jsonb_build_object('updated', 0);
  end if;
  perform public.audit(v_business, 'commission.cancelled', 'commission', p_id, jsonb_build_object('reason', v_reason));
  return jsonb_build_object('updated', 1);
end $$;
revoke all on function public.rpc_admin_cancel_commission(uuid, text) from public, anon;
grant execute on function public.rpc_admin_cancel_commission(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- the manager's own page
-- ---------------------------------------------------------------------------
-- null for anyone who is not an active manager, so the app can ask without an error.
create or replace function public.rpc_my_account_manager()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'code', m.code,
    'effective_percent', coalesce(m.percent, s.default_percent),
    'payments_on', public.billing_payments_on(),
    'hold_days', s.hold_days,
    'min_payout_minor', s.min_payout_minor)
  from public.account_managers m
  cross join public.account_manager_settings s
  where m.user_id = auth.uid() and m.active;
$$;
revoke all on function public.rpc_my_account_manager() from public, anon;
grant execute on function public.rpc_my_account_manager() to authenticated;

-- The manager's shops, those that need a visit first: Plus ending within a week, then not
-- started, then gone quiet, then the rest. No shop id leaves the database, so nothing here can be
-- used to call a shop function; and no sale, customer or balance is read, only the day of the
-- last entry.
create or replace function public.rpc_my_referred_shops(p_limit integer default 100)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_total integer;
  v_rows jsonb;
begin
  perform public.assert_account_manager();
  select count(*) into v_total from public.shop_referrals where account_manager_id = auth.uid();
  select coalesce(jsonb_agg(to_jsonb(x) - 'rank' order by x.rank, x.joined_at desc), '[]'::jsonb) into v_rows
  from (
    select y.*,
           case when y.plus_days_left between 0 and 7 then 0
                when y.state = 'never' then 1
                when y.state = 'quiet' then 2
                else 3 end as rank
    from (
      select b.name, b.business_type, r.assigned_at as joined_at,
             coalesce(r.percent, m.percent, s.default_percent) as percent,
             public.admin_shop_activity((select max(t.business_date) from public.transactions t where t.business_id = b.id)) as state,
             e.plus_until,
             case when e.plus_until > now() then ceil(extract(epoch from e.plus_until - now()) / 86400)::int end as plus_days_left,
             (select max(bp.paid_at) from public.billing_payments bp where bp.business_id = b.id and bp.status = 'paid' and bp.amount_minor > 0) as last_paid_at,
             coalesce((select sum(c.amount_minor) from public.commissions c
                       where c.business_id = b.id and c.account_manager_id = auth.uid() and c.status <> 'cancelled'), 0) as earned_minor,
             b.currency_code
      from public.shop_referrals r
      join public.businesses b on b.id = r.business_id
      join public.account_managers m on m.user_id = r.account_manager_id
      cross join public.account_manager_settings s
      left join public.business_entitlements e on e.business_id = b.id
      where r.account_manager_id = auth.uid()
    ) y
    order by rank, y.joined_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 200)
  ) x;
  return jsonb_build_object('total', v_total, 'rows', v_rows);
end $$;
revoke all on function public.rpc_my_referred_shops(integer) from public, anon;
grant execute on function public.rpc_my_referred_shops(integer) to authenticated;

-- What the manager has earned: totals by currency, the last six months, and the latest rows.
create or replace function public.rpc_my_commissions(p_before timestamptz default null, p_limit integer default 25)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_totals jsonb;
  v_months jsonb;
  v_rows jsonb;
begin
  perform public.assert_account_manager();
  select coalesce(jsonb_agg(row_to_json(t)), '[]'::jsonb) into v_totals
  from (
    select c.currency_code,
           coalesce(sum(c.amount_minor) filter (where c.status = 'owed' and c.payable_at > now()), 0) as waiting_minor,
           coalesce(sum(c.amount_minor) filter (where c.status = 'owed' and c.payable_at <= now()), 0) as payable_minor,
           coalesce(sum(c.amount_minor) filter (where c.status = 'paid_out'), 0) as paid_out_minor
    from public.commissions c where c.account_manager_id = auth.uid() group by c.currency_code
  ) t;
  select coalesce(jsonb_agg(row_to_json(mo) order by mo.month desc), '[]'::jsonb) into v_months
  from (
    select to_char(date_trunc('month', c.created_at), 'YYYY-MM') as month, c.currency_code,
           coalesce(sum(c.amount_minor) filter (where c.status <> 'cancelled'), 0) as earned_minor,
           coalesce(sum(c.amount_minor) filter (where c.status = 'paid_out'), 0) as paid_out_minor
    from public.commissions c
    where c.account_manager_id = auth.uid() and c.created_at >= date_trunc('month', now()) - interval '5 months'
    group by 1, 2
  ) mo;
  select coalesce(jsonb_agg(row_to_json(x) order by x.created_at desc), '[]'::jsonb) into v_rows
  from (
    select b.name as shop_name, c.base_amount_minor, c.percent, c.amount_minor, c.currency_code, c.status,
           c.created_at, c.payable_at, c.paid_out_at, c.payout_reference
    from public.commissions c
    join public.businesses b on b.id = c.business_id
    where c.account_manager_id = auth.uid() and (p_before is null or c.created_at < p_before)
    order by c.created_at desc
    limit least(greatest(coalesce(p_limit, 25), 1), 50)
  ) x;
  return jsonb_build_object('totals', v_totals, 'months', v_months, 'rows', v_rows);
end $$;
revoke all on function public.rpc_my_commissions(timestamptz, integer) from public, anon;
grant execute on function public.rpc_my_commissions(timestamptz, integer) to authenticated;
