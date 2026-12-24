-- Counting the money and writing down a difference are free for every shop (owner, 2026-12-24). The rest of
-- "Your shop's day" stays behind the oversight tool.

do $$
declare
  v_fn text;
  v_def text;
  v_old text := 'perform public.assert_feature(p_business_id, ''oversight'');';
begin
  foreach v_fn in array array['rpc_close_day', 'rpc_adjust_count'] loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_fn;
    if v_def is null or position(v_old in v_def) = 0 then
      raise exception 'free count: % has no tool check to remove', v_fn;
    end if;
    execute replace(v_def, v_old, '');
  end loop;
end $$;

-- The latest counts, for the owner or a manager: staff count without being shown what the books expect.
create or replace function public.rpc_list_counts(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', x.id, 'date', x.business_date, 'account', x.name, 'expected_minor', x.expected_minor,
      'counted_minor', x.counted_minor, 'difference_minor', x.counted_minor - x.expected_minor, 'note', x.note,
      'by', public.person_label(x.closed_by), 'adjusted', x.adjusted) order by x.created_at desc, x.id), '[]'::jsonb)
    from (
      select c.*, a.name, exists (
        select 1 from public.transactions t where t.id = c.adjustment_transaction_id and t.status = 'posted'
      ) as adjusted
      from public.day_closes c join public.money_accounts a on a.id = c.money_account_id
      where c.business_id = p_business_id
      order by c.business_date desc, c.created_at desc
      limit 30
    ) x);
end $$;
revoke all on function public.rpc_list_counts(uuid) from public, anon;
grant execute on function public.rpc_list_counts(uuid) to authenticated;
