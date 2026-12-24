-- Daybook day totals (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 2b): money in, money
-- out and the money in all accounts at the end of each day. Moving money between accounts is neither in nor out.
create or replace function public.rpc_daybook_days(p_business_id uuid, p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_before bigint;
  v_days jsonb;
begin
  perform public.assert_member(p_business_id);
  if p_from is null or p_to is null or p_from > p_to then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select coalesce(sum(amount_minor), 0) into v_before
  from public.money_movements
  where business_id = p_business_id and business_date < p_from;

  with moves as (
    select mm.business_date, mm.amount_minor,
           -- An undone pair of one date adds nothing to the day's in or out; nor does moving money.
           not public.cancels_same_day(t) and coalesce(o.kind, t.kind) <> 'transfer' as counted
    from public.money_movements mm
    join public.transactions t on t.id = mm.transaction_id
    left join public.transactions o on o.id = t.reverses_transaction_id
    where mm.business_id = p_business_id and mm.business_date between p_from and p_to
  ), days as (
    select business_date,
           coalesce(sum(amount_minor) filter (where counted and amount_minor > 0), 0) as in_minor,
           coalesce(-sum(amount_minor) filter (where counted and amount_minor < 0), 0) as out_minor,
           sum(amount_minor) as net_minor
    from moves
    group by business_date
  ), running as (
    select business_date, in_minor, out_minor,
           v_before + sum(net_minor) over (order by business_date) as close_minor
    from days
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'date', business_date, 'in_minor', in_minor, 'out_minor', out_minor, 'close_minor', close_minor
  ) order by business_date desc), '[]'::jsonb)
  into v_days from running;
  return v_days;
end $$;
revoke all on function public.rpc_daybook_days(uuid, date, date) from public, anon;
grant execute on function public.rpc_daybook_days(uuid, date, date) to authenticated;

-- The totals add every account's movements by date.
create index if not exists money_movements_business_date_idx on public.money_movements (business_id, business_date);
