-- Writing down a cash count difference (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 6).
-- A person chooses it and says why; it moves the account to what was counted. It is not a sale and not spending.

alter table public.day_closes add column adjustment_transaction_id uuid references public.transactions (id) on delete set null;

create or replace function public.rpc_adjust_count(
  p_client_operation_id uuid, p_business_id uuid, p_count_id uuid, p_reason text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_count public.day_closes%rowtype;
  v_reason text := btrim(coalesce(public.clean_text(p_reason), ''));
  v_diff bigint;
  v_currency char(3);
  v_tx uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'oversight');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or length(v_reason) not between 1 and 200 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select * into v_count from public.day_closes where id = p_count_id and business_id = p_business_id for update;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  v_diff := v_count.counted_minor - v_count.expected_minor;
  -- Once per count; an adjustment that was undone may be made again.
  if v_diff = 0 or exists (
    select 1 from public.transactions where id = v_count.adjustment_transaction_id and status = 'posted'
  ) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select currency_code into v_currency from public.businesses where id = p_business_id;
  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code,
    note, client_operation_id, created_by
  ) values (
    p_business_id, 'count_adjustment', v_count.created_at, v_count.business_date, abs(v_diff), v_currency,
    v_reason, p_client_operation_id, auth.uid()
  ) returning id into v_tx;
  insert into public.money_movements (business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date)
  values (p_business_id, v_tx, v_count.money_account_id, v_diff, v_count.created_at, v_count.business_date);
  update public.day_closes set adjustment_transaction_id = v_tx where id = v_count.id;
  perform public.audit(p_business_id, 'count.adjusted', 'money_account', v_count.money_account_id,
    jsonb_build_object('difference_minor', v_diff, 'reason', v_reason, 'transaction_id', v_tx));
  v_result := jsonb_build_object('transaction_id', v_tx, 'difference_minor', v_diff);
  return public.sync_record(p_business_id, p_client_operation_id, 'count_adjustment', v_result);
end $$;
revoke all on function public.rpc_adjust_count(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.rpc_adjust_count(uuid, uuid, uuid, text) to authenticated;

-- The day summary says which counts can still be written down.
do $$
declare
  v_def text;
  v_old text := 'jsonb_build_object(''account'', a.name, ''expected_minor'', c.expected_minor,';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_day_summary';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'count adjustment: the day summary no longer lists counts the expected way';
  end if;
  execute replace(v_def, v_old, 'jsonb_build_object(''id'', c.id, ''adjusted'', exists (
            select 1 from public.transactions x where x.id = c.adjustment_transaction_id and x.status = ''posted''),
          ''account'', a.name, ''expected_minor'', c.expected_minor,');
end $$;
