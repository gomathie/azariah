-- Invoices and Receipts beside Reports (owner, 2026-12-19): a list of the shop's documents, newest first,
-- with a search by customer or number and, for invoices, Not paid or Paid. Read only.
--
-- left_minor is what is still owed on the sale TODAY. The figures printed on the document stay as they were
-- when it was made; a list that went by those would call a customer who has paid since "not paid".
-- The scan follows documents_business_idx and stops when the page is full.
create or replace function public.rpc_list_documents(
  p_business_id uuid,
  p_kind text,
  p_filter text default 'all',
  p_search text default null,
  p_cursor jsonb default null,
  p_limit integer default 30
) returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 30), 1), 100);
  v_search text := nullif(lower(btrim(coalesce(p_search, ''))), '');
  v_date date;
  v_at timestamptz;
  v_id uuid;
  v_rows jsonb;
  v_more boolean;
begin
  -- The same people who may open a document (rpc_get_document).
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  if p_kind is null or p_kind not in ('invoice', 'receipt')
     or p_filter is null or p_filter not in ('all', 'unpaid', 'paid')
     or char_length(v_search) > 80 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if p_cursor is not null then
    begin
      v_date := (p_cursor ->> 'business_date')::date;
      v_at := (p_cursor ->> 'created_at')::timestamptz;
      v_id := (p_cursor ->> 'id')::uuid;
    exception when others then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end;
    if v_date is null or v_at is null or v_id is null then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
  end if;

  with page as (
    select d.id, d.status, d.display_number, d.contact_name, d.total_minor, d.business_date, d.created_at,
           o.left_minor,
           row_number() over (order by d.business_date desc, d.created_at desc, d.id desc) as n
    from public.documents d
    cross join lateral (
      select case when d.status = 'void' then 0 else greatest(coalesce((
        select r.amount_minor - coalesce((select sum(a.amount_minor) from public.credit_allocations a
                                          where a.receivable_id = r.id), 0)
        from public.receivables r
        where r.transaction_id = d.transaction_id and r.status <> 'reversed'), 0), 0) end::bigint as left_minor
    ) o
    where d.business_id = p_business_id
      and d.kind = p_kind
      and (v_date is null or (d.business_date, d.created_at, d.id) < (v_date, v_at, v_id))
      and (v_search is null
           or position(v_search in lower(coalesce(d.contact_name, ''))) > 0
           or position(v_search in lower(d.display_number)) > 0)
      and (p_filter = 'all'
           or (d.status = 'issued' and (p_filter = 'unpaid') = (o.left_minor > 0)))
    order by d.business_date desc, d.created_at desc, d.id desc
    limit v_limit + 1
  )
  select coalesce(jsonb_agg(to_jsonb(page) - 'n' order by n) filter (where n <= v_limit), '[]'::jsonb),
         coalesce(max(n), 0) > v_limit
  into v_rows, v_more
  from page;

  return jsonb_build_object('rows', v_rows, 'more', v_more);
end $$;

revoke all on function public.rpc_list_documents(uuid, text, text, text, jsonb, integer) from public, anon;
grant execute on function public.rpc_list_documents(uuid, text, text, text, jsonb, integer) to authenticated;
