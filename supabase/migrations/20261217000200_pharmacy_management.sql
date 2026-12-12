-- Early feature `pharmacy` (ADR-015 / ADR-016): batch and expiry tracking (FEFO), pack-to-unit conversion,
-- generic name lookup, and optional prescription reference tags on sales. Stays hidden until the team
-- switches `pharmacy` on for a shop and the shop has Azaria Plus.

create or replace function public.early_features() returns text[]
language sql immutable
set search_path = public, pg_temp
as $$
  select array[
    'collect', 'branding', 'oversight', 'weekly_summary', 'stock', 'loan_record', 'branches', 'tax', 'paper', 'pharmacy'
  ]::text[];
$$;
revoke all on function public.early_features() from public, anon, authenticated;

alter table public.stock_items
  add column generic_name text check (generic_name is null or char_length(generic_name) between 1 and 80),
  add column unit_label text not null default 'unit' check (char_length(unit_label) between 1 and 24),
  add column pack_size numeric(12, 2) not null default 1 check (pack_size >= 1 and pack_size <= 10000);

drop trigger if exists stock_items_clean on public.stock_items;
create trigger stock_items_clean before insert or update on public.stock_items
  for each row execute function public.clean_text_columns('name', 'generic_name', 'unit_label');

create table public.stock_batches (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  item_id uuid not null references public.stock_items (id) on delete cascade,
  batch_no text not null check (char_length(batch_no) between 1 and 40),
  expiry_date date,
  is_active boolean not null default true,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index stock_batches_unique_idx
  on public.stock_batches (business_id, item_id, lower(batch_no)) where is_active;
create index stock_batches_expiry_idx
  on public.stock_batches (business_id, expiry_date) where is_active;
alter table public.stock_batches enable row level security;
revoke all on public.stock_batches from public, anon, authenticated;
create trigger stock_batches_clean before insert or update on public.stock_batches
  for each row execute function public.clean_text_columns('batch_no');

alter table public.stock_movements
  add column batch_id uuid references public.stock_batches (id) on delete set null;
create index stock_movements_batch_idx
  on public.stock_movements (business_id, batch_id, created_at desc) where batch_id is not null;

alter table public.stock_movements drop constraint stock_movements_kind_check;
alter table public.stock_movements
  add constraint stock_movements_kind_check check (kind in ('in', 'sold', 'count', 'undone', 'expired'));

alter table public.transactions
  add column prescription_ref text check (prescription_ref is null or char_length(prescription_ref) <= 60);
create trigger transactions_clean_rx before insert or update on public.transactions
  for each row execute function public.clean_text_columns('prescription_ref');

-- Extend stock list with optional pharmacy metadata while keeping existing keys unchanged.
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
    select i.id, i.name, i.generic_name, i.unit_label, i.pack_size, i.low_at,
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

-- Pharmacy dashboard: shelf items, active positive batches ordered by expiry urgency, and expiry counts.
create or replace function public.rpc_pharmacy_dashboard(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_today date := public.shop_today(p_business_id);
  v_items jsonb;
  v_batches jsonb;
  v_expired bigint := 0;
  v_30d bigint := 0;
  v_90d bigint := 0;
begin
  perform public.assert_member(p_business_id);
  perform public.assert_feature(p_business_id, 'pharmacy');

  select coalesce(jsonb_agg(to_jsonb(x) order by x.low desc, x.name), '[]'::jsonb) into v_items
  from (
    select i.id, i.name, i.generic_name, i.unit_label, i.pack_size, i.low_at,
           coalesce(m.quantity, 0) as quantity,
           coalesce(m.sold_30d, 0) as sold_30d,
           (coalesce(m.quantity, 0) <= i.low_at) as low
    from public.stock_items i
    left join lateral (
      select sum(sm.quantity) as quantity,
             -sum(sm.quantity) filter (where sm.kind in ('sold', 'undone') and sm.created_at > now() - interval '30 days') as sold_30d
      from public.stock_movements sm where sm.item_id = i.id
    ) m on true
    where i.business_id = p_business_id and i.is_active
  ) x;

  select coalesce(jsonb_agg(to_jsonb(b_row) order by b_row.expiry_date asc nulls last, b_row.created_at asc), '[]'::jsonb)
  into v_batches
  from (
    select b.id, b.item_id, i.name as item_name, i.generic_name, i.unit_label,
           b.batch_no, b.expiry_date, b.created_at,
           coalesce(bm.quantity, 0) as quantity,
           case
             when b.expiry_date is null then 'ok'
             when b.expiry_date < v_today then 'expired'
             when b.expiry_date <= v_today + 30 then 'soon_30'
             when b.expiry_date <= v_today + 90 then 'soon_90'
             else 'ok'
           end as expiry_state
    from public.stock_batches b
    join public.stock_items i on i.id = b.item_id and i.is_active
    left join lateral (
      select sum(sm.quantity) as quantity from public.stock_movements sm where sm.batch_id = b.id
    ) bm on true
    where b.business_id = p_business_id and b.is_active and coalesce(bm.quantity, 0) > 0
  ) b_row;

  select
    count(*) filter (where r ->> 'expiry_state' = 'expired'),
    count(*) filter (where r ->> 'expiry_state' = 'soon_30'),
    count(*) filter (where r ->> 'expiry_state' = 'soon_90')
  into v_expired, v_30d, v_90d
  from jsonb_array_elements(v_batches) r;

  return jsonb_build_object(
    'as_of', v_today,
    'items', v_items,
    'batches', v_batches,
    'expired_count', v_expired,
    'expiring_30d_count', v_30d,
    'expiring_90d_count', v_90d
  );
end $$;
revoke all on function public.rpc_pharmacy_dashboard(uuid) from public, anon;
grant execute on function public.rpc_pharmacy_dashboard(uuid) to authenticated;

create or replace function public.rpc_save_pharmacy_item(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_item_id uuid,
  p_name text,
  p_generic_name text,
  p_unit_label text,
  p_pack_size numeric,
  p_low_at numeric
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_name text := btrim(public.clean_text(coalesce(p_name, '')));
  v_generic text := nullif(btrim(public.clean_text(coalesce(p_generic_name, ''))), '');
  v_unit text := coalesce(nullif(btrim(public.clean_text(coalesce(p_unit_label, ''))), ''), 'unit');
  v_pack numeric := coalesce(p_pack_size, 1);
  v_low numeric := coalesce(p_low_at, 0);
  v_id uuid := p_item_id;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'pharmacy');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;

  if p_client_operation_id is null
     or char_length(v_name) not between 1 and 80
     or (v_generic is not null and char_length(v_generic) > 80)
     or char_length(v_unit) not between 1 and 24
     or v_pack < 1 or v_pack > 10000
     or v_low < 0 or v_low > 1000000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  if exists (select 1 from public.stock_items where business_id = p_business_id and is_active
             and lower(name) = lower(v_name) and id is distinct from p_item_id) then
    raise exception 'AZ_NAME_TAKEN' using errcode = '23505';
  end if;

  if v_id is null then
    insert into public.stock_items (business_id, name, generic_name, unit_label, pack_size, low_at, created_by)
    values (p_business_id, v_name, v_generic, v_unit, v_pack, v_low, auth.uid())
    returning id into v_id;
  else
    update public.stock_items
    set name = v_name, generic_name = v_generic, unit_label = v_unit, pack_size = v_pack, low_at = v_low, updated_at = now()
    where id = v_id and business_id = p_business_id and is_active;
    if not found then
      raise exception 'AZ_NOT_FOUND' using errcode = '22023';
    end if;
  end if;

  v_result := jsonb_build_object('id', v_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'save_pharmacy_item', v_result);
end $$;
revoke all on function public.rpc_save_pharmacy_item(uuid, uuid, uuid, text, text, text, numeric, numeric) from public, anon;
grant execute on function public.rpc_save_pharmacy_item(uuid, uuid, uuid, text, text, text, numeric, numeric) to authenticated;

-- Receive stock into a batch, converting packs * pack_size + extra units into base units.
create or replace function public.rpc_receive_pharmacy_batch(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_item_id uuid,
  p_batch_no text,
  p_expiry_date date,
  p_packs numeric,
  p_extra_units numeric default 0
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_batch text := btrim(public.clean_text(coalesce(p_batch_no, '')));
  v_packs numeric := coalesce(p_packs, 0);
  v_extra numeric := coalesce(p_extra_units, 0);
  v_pack_size numeric;
  v_added numeric;
  v_batch_id uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'pharmacy');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;

  if p_client_operation_id is null or char_length(v_batch) not between 1 and 40
     or v_packs < 0 or v_extra < 0 or v_packs > 100000 or v_extra > 1000000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select pack_size into v_pack_size from public.stock_items
  where id = p_item_id and business_id = p_business_id and is_active for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  v_added := (v_packs * v_pack_size) + v_extra;
  if v_added <= 0 or v_added > 1000000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select id into v_batch_id from public.stock_batches
  where business_id = p_business_id and item_id = p_item_id and lower(batch_no) = lower(v_batch) and is_active
  for update;

  if v_batch_id is null then
    insert into public.stock_batches (business_id, item_id, batch_no, expiry_date, created_by)
    values (p_business_id, p_item_id, v_batch, p_expiry_date, auth.uid())
    returning id into v_batch_id;
  elsif p_expiry_date is not null then
    update public.stock_batches set expiry_date = p_expiry_date where id = v_batch_id;
  end if;

  insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, created_by)
  values (p_business_id, p_item_id, v_batch_id, 'in', v_added, auth.uid());

  v_result := jsonb_build_object('batch_id', v_batch_id, 'added', v_added);
  return public.sync_record(p_business_id, p_client_operation_id, 'receive_pharmacy_batch', v_result);
end $$;
revoke all on function public.rpc_receive_pharmacy_batch(uuid, uuid, uuid, text, date, numeric, numeric) from public, anon;
grant execute on function public.rpc_receive_pharmacy_batch(uuid, uuid, uuid, text, date, numeric, numeric) to authenticated;

-- Write off remaining stock in an expired or damaged batch separately from sales.
create or replace function public.rpc_write_off_expired(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_batch_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_item_id uuid;
  v_qty numeric;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  perform public.assert_feature(p_business_id, 'pharmacy');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;

  select item_id into v_item_id from public.stock_batches
  where id = p_batch_id and business_id = p_business_id and is_active for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  select coalesce(sum(quantity), 0) into v_qty from public.stock_movements where batch_id = p_batch_id;
  if v_qty <= 0 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  insert into public.stock_movements (business_id, item_id, batch_id, kind, quantity, created_by)
  values (p_business_id, v_item_id, p_batch_id, 'expired', -v_qty, auth.uid());

  update public.stock_batches set is_active = false where id = p_batch_id;

  v_result := jsonb_build_object('batch_id', p_batch_id, 'written_off', v_qty);
  return public.sync_record(p_business_id, p_client_operation_id, 'write_off_expired', v_result);
end $$;
revoke all on function public.rpc_write_off_expired(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_write_off_expired(uuid, uuid, uuid) to authenticated;

-- Drop 11-arg version so adding optional p_prescription_ref causes no PostgREST overload ambiguity.
drop function if exists public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb);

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
  p_prescription_ref text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_items jsonb := coalesce(p_items, '[]'::jsonb);
  v_rx text := left(btrim(public.clean_text(coalesce(p_prescription_ref, ''))), 60);
  v_today date := public.shop_today(p_business_id);
  v_result jsonb;
  v_tx uuid;
  v_item record;
  v_batch record;
  v_need numeric;
  v_take numeric;
  v_unbatched numeric;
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

  v_result := public.rpc_create_sale(
    p_client_operation_id, p_business_id, p_occurred_at, p_amount_minor, p_received_minor,
    p_money_account_id, p_contact_id, p_category_id, p_description, p_note);
  v_tx := (v_result ->> 'transaction_id')::uuid;

  if v_rx <> '' and public.has_feature(p_business_id, 'pharmacy') then
    update public.transactions
    set prescription_ref = v_rx
    where id = v_tx and prescription_ref is null;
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
revoke all on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text) from public, anon;
grant execute on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text) to authenticated;

-- Reversing a sale restores exact batches (or un-batched rows when batch_id is null).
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
  end if;
  return null;
end $$;
