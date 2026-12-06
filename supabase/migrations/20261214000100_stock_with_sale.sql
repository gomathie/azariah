-- Stock moves with a sale (owner's word of 2026-12-06: "make stock move with a sale").
--
-- * A sale may name the stock items that were sold. They leave the shelf in the same step as the sale is saved.
-- * rpc_create_sale is not changed. rpc_create_sale_with_items calls it and then moves the stock, so a sale
--   keeps every rule it had, and an older copy of the app keeps working.
-- * A sale is never refused because of stock. If the book says fewer are left than were sold, the shelf goes to
--   zero and no lower; an item that was removed, or a shop whose Stock tool is off, is passed over. The money is
--   what the sale records; the shelf is corrected with Count.
-- * Undoing the sale puts back exactly what that sale took.

alter table public.stock_movements
  add column transaction_id uuid references public.transactions (id) on delete cascade;
create index stock_movements_transaction_idx on public.stock_movements (transaction_id)
  where transaction_id is not null;

-- 'undone': a sale that took stock was undone, so the stock came back.
alter table public.stock_movements drop constraint stock_movements_kind_check;
alter table public.stock_movements
  add constraint stock_movements_kind_check check (kind in ('in', 'sold', 'count', 'undone'));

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
  p_items jsonb default '[]'::jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_items jsonb := coalesce(p_items, '[]'::jsonb);
  v_result jsonb;
  v_tx uuid;
  v_item record;
  v_now numeric;
  v_take numeric;
begin
  -- The list is checked before anything is saved: each line is an item id and a number above zero.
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

  -- The sale itself, with every check it always had. A repeated operation id gets the first answer back.
  v_result := public.rpc_create_sale(
    p_client_operation_id, p_business_id, p_occurred_at, p_amount_minor, p_received_minor,
    p_money_account_id, p_contact_id, p_category_id, p_description, p_note);
  v_tx := (v_result ->> 'transaction_id')::uuid;

  if jsonb_array_length(v_items) = 0 or not public.has_feature(p_business_id, 'stock')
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
    select coalesce(sum(quantity), 0) into v_now from public.stock_movements where item_id = v_item.id;
    v_take := least(v_item.quantity, greatest(v_now, 0));
    if v_take > 0 then
      insert into public.stock_movements (business_id, item_id, kind, quantity, transaction_id, created_by)
      values (p_business_id, v_item.id, 'sold', -v_take, v_tx, auth.uid());
    end if;
  end loop;
  return v_result;
end $$;
revoke all on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb) from public, anon;
grant execute on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb) to authenticated;

-- Undoing a sale puts its stock back, whichever function did the undoing.
create or replace function public.return_stock_on_reversal() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.status = 'reversed' and old.status = 'posted' and old.kind = 'sale' then
    insert into public.stock_movements (business_id, item_id, kind, quantity, transaction_id, created_by)
    select m.business_id, m.item_id, 'undone', -m.quantity, new.reversed_by_transaction_id, auth.uid()
    from public.stock_movements m
    where m.transaction_id = old.id and m.kind = 'sold';
  end if;
  return null;
end $$;
revoke all on function public.return_stock_on_reversal() from public, anon, authenticated;
create trigger transactions_return_stock after update of status on public.transactions
  for each row execute function public.return_stock_on_reversal();

-- "Sold in the last 30 days" no longer counts a sale that was undone.
create or replace function public.rpc_stock_list(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_rows jsonb;
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'stock');
  select coalesce(jsonb_agg(to_jsonb(x) order by x.low desc, x.name), '[]'::jsonb) into v_rows
  from (
    select i.id, i.name, i.low_at, coalesce(m.quantity, 0) as quantity, coalesce(m.sold_30d, 0) as sold_30d,
           (coalesce(m.quantity, 0) <= i.low_at) as low
    from public.stock_items i
    left join lateral (
      select sum(sm.quantity) as quantity,
             -sum(sm.quantity) filter (where sm.kind in ('sold', 'undone') and sm.created_at > now() - interval '30 days') as sold_30d
      from public.stock_movements sm where sm.item_id = i.id
    ) m on true
    where i.business_id = p_business_id and i.is_active
  ) x;
  return jsonb_build_object(
    'items', v_rows,
    'low_count', (select count(*) from jsonb_array_elements(v_rows) r where (r ->> 'low')::boolean));
end $$;
revoke all on function public.rpc_stock_list(uuid) from public, anon;
grant execute on function public.rpc_stock_list(uuid) to authenticated;
