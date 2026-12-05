-- A limit on how long an account manager earns from a shop (ADR-013, amended).
--
-- One number for everyone, set by a superadmin: the months, counted from the day a shop became
-- a manager's, during which that shop's payments earn the manager a share. Empty means no limit,
-- which is how it has worked until now, so nothing changes until a superadmin sets it.
-- A payment made after the last day earns nothing; shares already earned are never touched.

alter table public.account_manager_settings
  add column earning_months integer check (earning_months is null or earning_months between 1 and 120);

-- The day a shop stops earning for its manager; null when there is no limit.
create or replace function public.referral_earns_until(p_assigned_at timestamptz)
returns timestamptz
language sql stable security definer
set search_path = public, pg_temp
as $$
  select case when s.earning_months is null then null
              else p_assigned_at + make_interval(months => s.earning_months) end
  from public.account_manager_settings s;
$$;
revoke all on function public.referral_earns_until(timestamptz) from public, anon, authenticated;

-- Saving the rules, now with the limit. The three-value form stays for a phone that still runs
-- the older site: it keeps the limit as it is.
create or replace function public.rpc_admin_save_commission_settings(
  p_default_percent numeric, p_hold_days integer, p_min_payout_minor bigint, p_earning_months integer
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_super_admin();
  if p_default_percent is null or not public.commission_percent_ok(p_default_percent)
     or p_hold_days is null or p_hold_days not between 0 and 90
     or p_min_payout_minor is null or p_min_payout_minor < 0
     or (p_earning_months is not null and p_earning_months not between 1 and 120) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.account_manager_settings
  set default_percent = p_default_percent, hold_days = p_hold_days, min_payout_minor = p_min_payout_minor,
      earning_months = p_earning_months, updated_at = now();
  perform public.audit(null, 'account_manager.settings_saved', 'account_manager_settings', null,
    jsonb_build_object('default_percent', p_default_percent, 'hold_days', p_hold_days,
      'min_payout_minor', p_min_payout_minor, 'earning_months', p_earning_months));
  return jsonb_build_object('default_percent', p_default_percent, 'hold_days', p_hold_days,
    'min_payout_minor', p_min_payout_minor, 'earning_months', p_earning_months);
end $$;
revoke all on function public.rpc_admin_save_commission_settings(numeric, integer, bigint, integer) from public, anon;
grant execute on function public.rpc_admin_save_commission_settings(numeric, integer, bigint, integer) to authenticated;

create or replace function public.rpc_admin_save_commission_settings(
  p_default_percent numeric, p_hold_days integer, p_min_payout_minor bigint
) returns jsonb
language sql security definer
set search_path = public, pg_temp
as $$
  select public.rpc_admin_save_commission_settings(p_default_percent, p_hold_days, p_min_payout_minor,
    (select earning_months from public.account_manager_settings));
$$;

-- The share on a payment: nothing once the shop's earning time is over.
do $$
declare
  v_def text;
  v_old text := 'if not found then
    return;
  end if;
  -- Whole minor units, rounded down.';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'record_commission';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'earning months: record_commission has changed shape';
  end if;
  if position('referral_earns_until' in v_def) = 0 then
    execute replace(v_def, v_old, 'if not found then
    return;
  end if;
  -- Past the earning time for this shop: the payment earns nothing.
  if exists (
    select 1 from public.shop_referrals r
    where r.business_id = v_payment.business_id
      and public.referral_earns_until(r.assigned_at) is not null
      and now() >= public.referral_earns_until(r.assigned_at)
  ) then
    return;
  end if;
  -- Whole minor units, rounded down.');
  end if;
end $$;

-- The superadmin's list, the manager's own page and the manager's shops each learn the limit.
do $$
declare
  v_def text;
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_admin_list_account_managers';
  if v_def is null or position('''min_payout_minor'', v_settings.min_payout_minor)' in v_def) = 0 then
    raise exception 'earning months: the manager list has changed shape';
  end if;
  if position('earning_months' in v_def) = 0 then
    execute replace(v_def, '''min_payout_minor'', v_settings.min_payout_minor)',
      '''min_payout_minor'', v_settings.min_payout_minor, ''earning_months'', v_settings.earning_months)');
  end if;

  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_my_account_manager';
  if v_def is null or position('''min_payout_minor'', s.min_payout_minor)' in v_def) = 0 then
    raise exception 'earning months: the manager page has changed shape';
  end if;
  if position('earning_months' in v_def) = 0 then
    execute replace(v_def, '''min_payout_minor'', s.min_payout_minor)',
      '''min_payout_minor'', s.min_payout_minor, ''earning_months'', s.earning_months)');
  end if;

  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_my_referred_shops';
  if v_def is null or position('b.currency_code
      from public.shop_referrals r' in v_def) = 0 then
    raise exception 'earning months: the manager''s shop list has changed shape';
  end if;
  if position('earns_until' in v_def) = 0 then
    execute replace(v_def, 'b.currency_code
      from public.shop_referrals r', 'b.currency_code,
             public.referral_earns_until(r.assigned_at) as earns_until
      from public.shop_referrals r');
  end if;
end $$;
