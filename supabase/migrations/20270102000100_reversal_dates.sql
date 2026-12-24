-- Undone and edited entries must not move money on a day it did not happen
-- (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 1).
--
-- Before: a reversal was dated today while the corrected entry kept the old date, so the old day showed both
-- amounts. The cash movement report also dropped the undone entry but kept its reversal, giving a negative net.
-- Now: a reversal takes the business date of the entry it undoes. occurred_at and created_at still say when it
-- was done. Rows already recorded are not rewritten.

-- 1. The reversal's date. Patched in place, as earlier migrations did, so later additions stay.
do $$
declare
  v_def text;
  v_old text := 'v_date := public.business_local_date(p_business_id, now());';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_reverse_transaction';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'reversal dates: the reversal function no longer dates its entry the expected way';
  end if;
  execute replace(v_def, v_old, 'v_date := v_tx.business_date;');
end $$;

-- 2. "Your shop's day" lists what was undone by the day it was done, not by the date it carries.
do $$
declare
  v_def text;
  v_old text := 'r.kind = ''reversal'' and r.business_date = v_day';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_day_summary';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'reversal dates: the day summary no longer lists undone entries the expected way';
  end if;
  execute replace(v_def, v_old, 'r.kind = ''reversal''
        and (r.created_at at time zone (select timezone from public.businesses where id = p_business_id))::date = v_day');
end $$;

-- 3. True for an undone entry, or its reversal, when both carry the same date: they add to zero and are not listed.
-- A pair with two dates (recorded before this change) stays listed, so balances stay right.
create or replace function public.cancels_same_day(p_tx public.transactions)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.transactions o
    where o.id = case when p_tx.kind = 'reversal' then p_tx.reverses_transaction_id else p_tx.reversed_by_transaction_id end
      and o.business_date = p_tx.business_date
  );
$$;
revoke all on function public.cancels_same_day(public.transactions) from public, anon, authenticated;

create or replace function public.rpc_report_cash_movement(p_business_id uuid, p_from date, p_to date, p_filters jsonb default '{}')
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_net bigint;
  v_lines jsonb;
begin
  perform public.assert_member(p_business_id);
  -- Every movement counts, undone or not, so this report agrees with the account statements and with Home.
  select coalesce(sum(mm.amount_minor), 0) into v_net
  from public.money_movements mm
  join public.transactions t on t.id = mm.transaction_id
  where mm.business_id = p_business_id and t.kind <> 'transfer'
    and mm.business_date between p_from and p_to;
  select coalesce(jsonb_agg(jsonb_build_object(
    'date', t.business_date,
    'kind', t.kind,
    'amount_minor', mm.amount_minor,
    'counted', t.kind <> 'transfer'
  ) order by t.business_date, t.created_at), '[]'::jsonb) into v_lines
  from public.money_movements mm
  join public.transactions t on t.id = mm.transaction_id
  where mm.business_id = p_business_id
    and not public.cancels_same_day(t)
    and mm.business_date between p_from and p_to;
  return jsonb_build_object('net_minor', v_net, 'lines', v_lines);
end $$;
