-- Sale lines (ADR-018): any shop may list what it sold on a sale, an invoice or a paid-now receipt:
-- a name, how many, and the price of one. The line amount is round(quantity x price), worked out here
-- and stored. The lines must add up to the sale amount or the save is refused. Lines are written only
-- inside rpc_create_sale_with_items, once per sale, so a retried save never stores them twice.
-- A stock item may carry a selling price that the app fills in when it is picked.

create table public.sale_lines (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  transaction_id uuid not null references public.transactions (id) on delete cascade,
  position smallint not null check (position between 1 and 50),
  name text not null check (char_length(name) between 1 and 80),
  quantity numeric(12, 2) not null check (quantity > 0 and quantity <= 1000000),
  unit_price_minor bigint not null check (unit_price_minor > 0 and unit_price_minor <= 100000000000),
  line_minor bigint not null check (line_minor >= 0),
  stock_item_id uuid references public.stock_items (id) on delete set null,
  created_at timestamptz not null default now(),
  unique (transaction_id, position)
);
create index sale_lines_business_tx_idx on public.sale_lines (business_id, transaction_id);
create index sale_lines_stock_item_idx on public.sale_lines (stock_item_id) where stock_item_id is not null;
alter table public.sale_lines enable row level security;
revoke all on public.sale_lines from public, anon, authenticated;
create trigger sale_lines_clean before insert or update on public.sale_lines
  for each row execute function public.clean_text_columns('name');

alter table public.stock_items
  add column price_minor bigint
  check (price_minor is null or (price_minor > 0 and price_minor <= 100000000000));

-- The selling price of one stock item. Blank (null) clears it.
create or replace function public.rpc_set_stock_price(
  p_client_operation_id uuid, p_business_id uuid, p_item_id uuid, p_price_minor bigint
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  if not (public.has_feature(p_business_id, 'stock') or public.has_feature(p_business_id, 'pharmacy')) then
    raise exception 'AZ_FEATURE_OFF' using errcode = '42501';
  end if;
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_item_id is null
     or (p_price_minor is not null and (p_price_minor <= 0 or p_price_minor > 100000000000)) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  update public.stock_items set price_minor = p_price_minor, updated_at = now()
  where id = p_item_id and business_id = p_business_id and is_active;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  perform public.audit(p_business_id, 'stock.price_set', 'stock_item', p_item_id,
    jsonb_build_object('has_price', p_price_minor is not null));
  v_result := jsonb_build_object('id', p_item_id, 'price_minor', p_price_minor);
  return public.sync_record(p_business_id, p_client_operation_id, 'set_stock_price', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then return v_existing; end if;
    raise;
end $$;
revoke all on function public.rpc_set_stock_price(uuid, uuid, uuid, bigint) from public, anon;
grant execute on function public.rpc_set_stock_price(uuid, uuid, uuid, bigint) to authenticated;

-- The stock list as in 20261218000200, with each item's selling price.
create or replace function public.rpc_stock_list(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_rows jsonb;
begin
  perform public.assert_member(p_business_id);
  if not (public.has_feature(p_business_id, 'stock') or public.has_feature(p_business_id, 'pharmacy')) then
    raise exception 'AZ_FEATURE_OFF' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.low desc, x.name), '[]'::jsonb) into v_rows
  from (
    select i.id, i.name, i.generic_name, i.unit_label, i.pack_size, i.low_at, i.price_minor,
           coalesce(m.quantity, 0) as quantity,
           coalesce(m.sold_30d, 0) as sold_30d,
           (coalesce(m.quantity, 0) <= i.low_at) as low,
           nb.next_expiry
    from public.stock_items i
    left join lateral (
      select sum(sm.quantity) as quantity,
             -sum(sm.quantity) filter (where sm.kind in ('sold', 'undone') and sm.created_at > now() - interval '30 days') as sold_30d
      from public.stock_movements sm where sm.item_id = i.id
    ) m on true
    left join lateral (
      select min(b.expiry_date) as next_expiry
      from public.stock_batches b
      where b.item_id = i.id and b.is_active and b.expiry_date is not null
        and coalesce((select sum(sm2.quantity) from public.stock_movements sm2 where sm2.batch_id = b.id), 0) > 0
    ) nb on true
    where i.business_id = p_business_id and i.is_active
  ) x;
  return jsonb_build_object(
    'items', v_rows,
    'low_count', (select count(*) from jsonb_array_elements(v_rows) r where (r ->> 'low')::boolean));
end $$;
revoke all on function public.rpc_stock_list(uuid) from public, anon;
grant execute on function public.rpc_stock_list(uuid) to authenticated;

-- Drop the 12-argument version so the new optional p_lines causes no overload ambiguity in PostgREST.
drop function if exists public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text);

create or replace function public.rpc_create_sale_with_items(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_received_minor bigint,
  p_money_account_id uuid default null,
  p_contact_id uuid default null,
  p_category_id uuid default null,
  p_description text default null,
  p_note text default null,
  p_items jsonb default '[]'::jsonb,
  p_prescription_ref text default null,
  p_lines jsonb default '[]'::jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_items jsonb := coalesce(p_items, '[]'::jsonb);
  v_lines jsonb := coalesce(p_lines, '[]'::jsonb);
  v_rx text := left(btrim(public.clean_text(coalesce(p_prescription_ref, ''))), 60);
  v_description text := p_description;
  v_today date := public.shop_today(p_business_id);
  v_result jsonb;
  v_tx uuid;
  v_item record;
  v_batch record;
  v_need numeric;
  v_take numeric;
  v_unbatched numeric;
  v_sum numeric;
  v_names text;
  v_linked jsonb;
  v_can_move boolean := public.has_feature(p_business_id, 'stock') or public.has_feature(p_business_id, 'pharmacy');
begin
  if jsonb_typeof(v_items) <> 'array' or jsonb_array_length(v_items) > 50 or exists (
    select 1 from jsonb_array_elements(v_items) e
    where jsonb_typeof(e) <> 'object'
       or coalesce(e ->> 'id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,7}(\.[0-9]{1,2})?$'
       or (e ->> 'quantity')::numeric <= 0
       or (e ->> 'quantity')::numeric > 1000000
  ) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  if jsonb_typeof(v_lines) <> 'array' or jsonb_array_length(v_lines) > 50 or exists (
    select 1 from jsonb_array_elements(v_lines) e
    where jsonb_typeof(e) <> 'object'
       or char_length(btrim(public.clean_text(coalesce(e ->> 'name', '')))) not between 1 and 80
       or coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,7}(\.[0-9]{1,2})?$'
       or (e ->> 'quantity')::numeric <= 0
       or (e ->> 'quantity')::numeric > 1000000
       or coalesce(e ->> 'unit_price_minor', '') !~ '^[0-9]{1,12}$'
       or (e ->> 'unit_price_minor')::bigint <= 0
       or (e ->> 'unit_price_minor')::bigint > 100000000000
       or (e ? 'stock_item_id' and jsonb_typeof(e -> 'stock_item_id') <> 'null'
           and coalesce(e ->> 'stock_item_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
  ) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  if jsonb_array_length(v_lines) > 0 then
    select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_minor')::bigint)),
           string_agg(btrim(public.clean_text(e ->> 'name')), ', ' order by n)
    into v_sum, v_names
    from jsonb_array_elements(v_lines) with ordinality as l(e, n);
    if v_sum is distinct from p_amount_minor::numeric then
      raise exception 'AZ_LINES_TOTAL' using errcode = '22023';
    end if;
    if btrim(coalesce(v_description, '')) = '' then
      v_description := left(v_names, 240);
    end if;
  end if;

  v_result := public.rpc_create_sale(
    p_client_operation_id, p_business_id, p_occurred_at, p_amount_minor, p_received_minor,
    p_money_account_id, p_contact_id, p_category_id, v_description, p_note);
  v_tx := (v_result ->> 'transaction_id')::uuid;

  if v_rx <> '' and public.has_feature(p_business_id, 'pharmacy') then
    update public.transactions
    set prescription_ref = v_rx
    where id = v_tx and prescription_ref is null;
  end if;

  -- Lines are stored once per sale; a replay finds them already there.
  if jsonb_array_length(v_lines) > 0
     and not exists (select 1 from public.sale_lines where transaction_id = v_tx) then
    insert into public.sale_lines (business_id, transaction_id, position, name, quantity, unit_price_minor, line_minor, stock_item_id)
    select p_business_id, v_tx, l.n, btrim(public.clean_text(l.e ->> 'name')),
           (l.e ->> 'quantity')::numeric, (l.e ->> 'unit_price_minor')::bigint,
           round((l.e ->> 'quantity')::numeric * (l.e ->> 'unit_price_minor')::bigint)::bigint,
           si.id
    from jsonb_array_elements(v_lines) with ordinality as l(e, n)
    left join public.stock_items si
      on si.business_id = p_business_id
     and si.id::text = lower(nullif(l.e ->> 'stock_item_id', ''));

    -- Lines picked from stock take their quantity off the shelf like p_items.
    select coalesce(jsonb_agg(jsonb_build_object('id', sl.stock_item_id, 'quantity', sl.quantity)), '[]'::jsonb)
    into v_linked
    from public.sale_lines sl where sl.transaction_id = v_tx and sl.stock_item_id is not null;
    v_items := v_items || v_linked;
  end if;

  if jsonb_array_length(v_items) = 0 or not v_can_move
     or exists (select 1 from public.stock_movements where transaction_id = v_tx) then
    return v_result;
  end if;

  for v_item in
    select (e ->> 'id')::uuid as id, sum((e ->> 'quantity')::numeric) as quantity
    from jsonb_array_elements(v_items) e group by 1 order by 1
  loop
    perform 1 from public.stock_items
    where id = v_item.id and business_id = p_business_id and is_active for update;
    continue when not found;

    v_need := v_item.quantity;

    -- FEFO: deduct from non-expired batches ordered by earliest expiry_date first.
    for v_batch in
      select b.id,
             coalesce((select sum(sm.quantity) from public.stock_movements sm where sm.batch_id = b.id), 0) as qty,
             (b.expiry_date is not null and b.expiry_date < v_today) as is_expired,
             b.expiry_date,
             b.created_at
      from public.stock_batches b
      where b.item_id = v_item.id and b.is_active
      order by (b.expiry_date is not null and b.expiry_date < v_today) asc,
               b.expiry_date asc nulls last,
               b.created_at asc,
               b.id asc
    loop
      exit when v_need <= 0;
      continue when v_batch.qty <= 0;
      v_take := least(v_need, v_batch.qty);
      insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, transaction_id, created_by)
      values (p_business_id, v_item.id, v_batch.id, 'sold', -v_take, v_tx, auth.uid());
      v_need := v_need - v_take;
    end loop;

    if v_need > 0 then
      select coalesce(sum(quantity) filter (where batch_id is null), 0) into v_unbatched
      from public.stock_movements where item_id = v_item.id;
      v_take := least(v_need, greatest(v_unbatched, 0));
      if v_take > 0 then
        insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, transaction_id, created_by)
        values (p_business_id, v_item.id, null, 'sold', -v_take, v_tx, auth.uid());
      end if;
    end if;
  end loop;
  return v_result;
end $$;
revoke all on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, jsonb) from public, anon;
grant execute on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, jsonb) to authenticated;

-- The lines of one sale for an invoice or receipt, in the order they were typed.
create or replace function public.document_lines(p_transaction_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'name', sl.name,
    'quantity', sl.quantity,
    'unit_price_minor', sl.unit_price_minor,
    'line_minor', sl.line_minor) order by sl.position), '[]'::jsonb)
  from public.sale_lines sl where sl.transaction_id = p_transaction_id;
$$;
revoke all on function public.document_lines(uuid) from public, anon, authenticated;

-- Invoices and receipts carry the lines, for the shop and for a customer with a link.
do $$
declare
  v_def text;
  v_old text := '''paid_into'', (';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'document_payload';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'sale lines: the document payload has changed shape';
  end if;
  if position('document_lines' in v_def) = 0 then
    execute replace(v_def, v_old, '''lines'', public.document_lines(d.transaction_id),' || E'\n    ' || v_old);
  end if;
end $$;
