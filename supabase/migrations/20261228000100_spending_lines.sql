-- Lines on spending (ADR-018, last part; design docs/superpowers/specs/2026-12-15-spending-lines-design.md).
-- Both kinds of spending may list what was bought: a name, how many and the price of one, adding up to the
-- amount. On a stock purchase, a line picked from the shop's stock adds its quantity to the shelf and becomes
-- the item's buying price (stock_items.cost_minor). Undoing the purchase takes the quantity back off (kind
-- 'purchase_undone', not counted as sold) and puts the old buying price back unless a later purchase changed it.
-- Also: the spending form's recent descriptions and a check for a possible double entry.

create table public.expense_lines (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  transaction_id uuid not null references public.transactions (id) on delete cascade,
  position smallint not null check (position between 1 and 50),
  name text not null check (char_length(name) between 1 and 80),
  quantity numeric(12, 2) not null check (quantity > 0 and quantity <= 1000000),
  unit_price_minor bigint not null check (unit_price_minor > 0 and unit_price_minor <= 100000000000),
  line_minor bigint not null check (line_minor >= 0),
  stock_item_id uuid references public.stock_items (id) on delete set null,
  -- The item's buying price before this purchase, so an undo can put it back.
  previous_cost_minor bigint,
  created_at timestamptz not null default now(),
  unique (transaction_id, position)
);
create index expense_lines_business_tx_idx on public.expense_lines (business_id, transaction_id);
create index expense_lines_stock_item_idx on public.expense_lines (stock_item_id, created_at) where stock_item_id is not null;
alter table public.expense_lines enable row level security;
revoke all on public.expense_lines from public, anon, authenticated;
create trigger expense_lines_clean before insert or update on public.expense_lines
  for each row execute function public.clean_text_columns('name');

alter table public.stock_items
  add column cost_minor bigint
  check (cost_minor is null or (cost_minor > 0 and cost_minor <= 100000000000));

alter table public.stock_movements drop constraint stock_movements_kind_check;
alter table public.stock_movements
  add constraint stock_movements_kind_check
  check (kind in ('in', 'sold', 'count', 'undone', 'expired', 'purchase_undone'));

-- Checks the lines, then stores them once for the spending entry, and for a stock purchase adds linked
-- items to the shelf and sets their buying price. Called only by the two spending RPCs.
create or replace function public.save_expense_lines(
  p_business_id uuid,
  p_transaction_id uuid,
  p_kind public.transaction_kind,
  p_lines jsonb
) returns void
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_can_move boolean := p_kind = 'stock_purchase'
    and public.has_feature(p_business_id, 'stock')
    and not public.has_feature(p_business_id, 'pharmacy');
  v_line record;
begin
  if jsonb_array_length(p_lines) = 0
     or exists (select 1 from public.expense_lines where transaction_id = p_transaction_id) then
    return;
  end if;

  insert into public.expense_lines (business_id, transaction_id, position, name, quantity, unit_price_minor,
                                    line_minor, stock_item_id, previous_cost_minor)
  select p_business_id, p_transaction_id, l.n, btrim(public.clean_text(l.e ->> 'name')),
         (l.e ->> 'quantity')::numeric, (l.e ->> 'unit_price_minor')::bigint,
         round((l.e ->> 'quantity')::numeric * (l.e ->> 'unit_price_minor')::bigint)::bigint,
         case when v_can_move then si.id end,
         case when v_can_move then si.cost_minor end
  from jsonb_array_elements(p_lines) with ordinality as l(e, n)
  left join public.stock_items si
    on si.business_id = p_business_id
   and si.is_active
   and si.id::text = lower(nullif(l.e ->> 'stock_item_id', ''));

  if not v_can_move then
    return;
  end if;

  for v_line in
    select el.stock_item_id, el.quantity, el.unit_price_minor
    from public.expense_lines el
    where el.transaction_id = p_transaction_id and el.stock_item_id is not null
    order by el.position
  loop
    insert into public.stock_movements (business_id, item_id, kind, quantity, transaction_id, created_by)
    values (p_business_id, v_line.stock_item_id, 'in', v_line.quantity, p_transaction_id, auth.uid());
    update public.stock_items set cost_minor = v_line.unit_price_minor, updated_at = now()
    where id = v_line.stock_item_id;
  end loop;
end $$;
revoke all on function public.save_expense_lines(uuid, uuid, public.transaction_kind, jsonb) from public, anon, authenticated;

-- Checks the shape of p_lines and that they add up; returns the description to save.
create or replace function public.check_expense_lines(p_lines jsonb, p_amount_minor bigint, p_description text)
returns text
language plpgsql stable
set search_path = public, pg_temp
as $$
declare
  v_sum numeric;
  v_names text;
begin
  if jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) > 50 or exists (
    select 1 from jsonb_array_elements(p_lines) e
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
  if jsonb_array_length(p_lines) = 0 then
    return p_description;
  end if;
  select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_minor')::bigint)),
         string_agg(btrim(public.clean_text(e ->> 'name')), ', ' order by n)
  into v_sum, v_names
  from jsonb_array_elements(p_lines) with ordinality as l(e, n);
  if v_sum is distinct from p_amount_minor::numeric then
    raise exception 'AZ_LINES_TOTAL' using errcode = '22023';
  end if;
  if btrim(coalesce(p_description, '')) = '' then
    return left(v_names, 240);
  end if;
  return p_description;
end $$;
revoke all on function public.check_expense_lines(jsonb, bigint, text) from public, anon, authenticated;

-- One function each, with the optional lines. The 8-argument versions are dropped so PostgREST sees no
-- overload; spending queued by an older app without p_lines still matches through the default.
drop function if exists public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text);
drop function if exists public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text);

create or replace function public.rpc_record_expense(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_money_account_id uuid,
  p_category_id uuid,
  p_description text default null,
  p_note text default null,
  p_lines jsonb default '[]'::jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_lines jsonb := coalesce(p_lines, '[]'::jsonb);
  v_description text;
  v_result jsonb;
begin
  v_description := public.check_expense_lines(v_lines, p_amount_minor, p_description);
  v_result := public.post_money_event(
    p_client_operation_id, p_business_id, p_occurred_at, null,
    p_amount_minor, p_money_account_id, p_category_id, 'operating_expense',
    'expense', -1, v_description, p_note, 'expense', 'expense.created');
  perform public.save_expense_lines(p_business_id, (v_result ->> 'transaction_id')::uuid, 'expense', v_lines);
  return v_result;
end $$;
revoke all on function public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb) from public, anon;
grant execute on function public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb) to authenticated;

create or replace function public.rpc_record_stock_purchase(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_money_account_id uuid,
  p_category_id uuid,
  p_description text default null,
  p_note text default null,
  p_lines jsonb default '[]'::jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_lines jsonb := coalesce(p_lines, '[]'::jsonb);
  v_description text;
  v_result jsonb;
begin
  v_description := public.check_expense_lines(v_lines, p_amount_minor, p_description);
  v_result := public.post_money_event(
    p_client_operation_id, p_business_id, p_occurred_at, null,
    p_amount_minor, p_money_account_id, p_category_id, 'stock_purchase',
    'stock_purchase', -1, v_description, p_note, 'stock_purchase', 'stock_purchase.created');
  perform public.save_expense_lines(p_business_id, (v_result ->> 'transaction_id')::uuid, 'stock_purchase', v_lines);
  return v_result;
end $$;
revoke all on function public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb) from public, anon;
grant execute on function public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb) to authenticated;

-- The lines of one spending entry, for any member of the shop.
create or replace function public.rpc_expense_lines(p_business_id uuid, p_transaction_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'name', el.name, 'quantity', el.quantity, 'unit_price_minor', el.unit_price_minor,
             'line_minor', el.line_minor, 'stock_item_id', el.stock_item_id) order by el.position)
    from public.expense_lines el
    where el.business_id = p_business_id and el.transaction_id = p_transaction_id), '[]'::jsonb);
end $$;
revoke all on function public.rpc_expense_lines(uuid, uuid) from public, anon;
grant execute on function public.rpc_expense_lines(uuid, uuid) to authenticated;

-- Recent spending descriptions with what was chosen with them last time, newest first, at most 6.
create or replace function public.rpc_recent_expense_descriptions(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return coalesce((
    select jsonb_agg(to_jsonb(r) order by r.at desc)
    from (
      select d.* from (
      select distinct on (lower(btrim(t.description)))
             btrim(t.description) as description,
             t.kind, t.category_id,
             (select mm.money_account_id from public.money_movements mm
              where mm.transaction_id = t.id order by mm.created_at limit 1) as money_account_id,
             t.occurred_at as at
      from public.transactions t
      where t.business_id = p_business_id
        and t.kind in ('expense', 'stock_purchase')
        and t.status = 'posted'
        and t.occurred_at > now() - interval '90 days'
        and btrim(coalesce(t.description, '')) <> ''
      order by lower(btrim(t.description)), t.occurred_at desc
      ) d
      order by d.at desc
      limit 6
    ) r), '[]'::jsonb);
end $$;
revoke all on function public.rpc_recent_expense_descriptions(uuid) from public, anon;
grant execute on function public.rpc_recent_expense_descriptions(uuid) to authenticated;

-- A spending entry with the same amount and description saved in the last hour, if any.
create or replace function public.rpc_possible_double_expense(
  p_business_id uuid, p_amount_minor bigint, p_description text)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_at timestamptz;
begin
  perform public.assert_member(p_business_id);
  select t.created_at into v_at
  from public.transactions t
  where t.business_id = p_business_id
    and t.kind in ('expense', 'stock_purchase')
    and t.status = 'posted'
    and t.amount_minor = p_amount_minor
    and lower(btrim(coalesce(t.description, ''))) = lower(btrim(coalesce(p_description, '')))
    and btrim(coalesce(p_description, '')) <> ''
    and t.created_at > now() - interval '1 hour'
  order by t.created_at desc
  limit 1;
  return jsonb_build_object('found', v_at is not null, 'at', v_at);
end $$;
revoke all on function public.rpc_possible_double_expense(uuid, bigint, text) from public, anon;
grant execute on function public.rpc_possible_double_expense(uuid, bigint, text) to authenticated;

-- Undoing a sale puts its stock back; undoing a stock purchase takes its stock back off and puts the
-- previous buying price back unless a later purchase of the item has set it since.
create or replace function public.return_stock_on_reversal() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.status = 'reversed' and old.status = 'posted' and old.kind = 'sale' then
    insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, transaction_id, created_by)
    select m.business_id, m.item_id, m.batch_id, 'undone', -m.quantity, new.reversed_by_transaction_id, auth.uid()
    from public.stock_movements m
    where m.transaction_id = old.id and m.kind = 'sold';
  elsif new.status = 'reversed' and old.status = 'posted' and old.kind = 'stock_purchase' then
    insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, transaction_id, created_by)
    select m.business_id, m.item_id, m.batch_id, 'purchase_undone', -m.quantity, new.reversed_by_transaction_id, auth.uid()
    from public.stock_movements m
    where m.transaction_id = old.id and m.kind = 'in';

    update public.stock_items si
    set cost_minor = el.previous_cost_minor, updated_at = now()
    from public.expense_lines el
    where el.transaction_id = old.id
      and el.stock_item_id = si.id
      and si.cost_minor is not distinct from el.unit_price_minor
      and not exists (
        select 1 from public.expense_lines later
        join public.transactions lt on lt.id = later.transaction_id
        where later.stock_item_id = el.stock_item_id
          and later.transaction_id <> old.id
          and lt.status = 'posted'
          and later.created_at > el.created_at);
  end if;
  return null;
end $$;
revoke all on function public.return_stock_on_reversal() from public, anon, authenticated;

-- The stock list carries the buying price, for every member, like the selling price.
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
    select i.id, i.name, i.generic_name, i.unit_label, i.pack_size, i.low_at, i.price_minor, i.cost_minor,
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
