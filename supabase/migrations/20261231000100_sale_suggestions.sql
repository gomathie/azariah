-- "What did you sell?" on the sale form offers up to 8 words to tap (owner, 2026-12-19; ADR-018 amended):
-- first what was sold most recently (item names and descriptions of posted sales in the last 90 days),
-- then the shop's stock items when it has Stock. Read only. The scan stops at the latest 200 sales,
-- so the cost does not grow with the shop's history.
create or replace function public.rpc_sale_suggestions(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_stock boolean;
begin
  perform public.assert_member(p_business_id);
  v_stock := public.has_feature(p_business_id, 'stock') or public.has_feature(p_business_id, 'pharmacy');
  return coalesce((
    with recent as (
      select t.id, t.description, t.created_at
      from public.transactions t
      where t.business_id = p_business_id
        and t.kind = 'sale'
        and t.status = 'posted'
        and t.business_date > current_date - 90
      order by t.business_date desc, t.created_at desc
      limit 200
    ),
    words as (
      select btrim(r.description) as word, 0 as source, r.created_at as at
      from recent r
      where char_length(btrim(coalesce(r.description, ''))) between 2 and 80
      union all
      select btrim(l.name), 0, r.created_at
      from recent r
      join public.sale_lines l on l.business_id = p_business_id and l.transaction_id = r.id
      union all
      (select btrim(i.name), 1, i.updated_at
       from public.stock_items i
       where v_stock and i.business_id = p_business_id and i.is_active
       order by i.updated_at desc
       limit 50)
    ),
    once as (
      select distinct on (lower(w.word)) w.word, w.source, w.at
      from words w
      order by lower(w.word), w.source, w.at desc
    ),
    top as (
      select o.* from once o order by o.source, o.at desc, o.word limit 8
    )
    select jsonb_agg(top.word order by top.source, top.at desc, top.word) from top
  ), '[]'::jsonb);
end $$;
revoke all on function public.rpc_sale_suggestions(uuid) from public, anon;
grant execute on function public.rpc_sale_suggestions(uuid) to authenticated;
