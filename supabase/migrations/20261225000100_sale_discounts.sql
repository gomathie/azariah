-- Discounts on a sale (owner, 2026-12-14; Azaria Premium only).
-- Design: docs/superpowers/specs/2026-12-14-discounts-design.md
--
-- 1. sale_discounts: one row per sale with the subtotal, the money off and the percent when typed as one.
--    RLS on, no API grants. The sale's amount stays the amount to pay (ADR-001, ADR-003).
-- 2. rpc_create_sale_with_items takes p_discount_minor and p_discount_percent (the 13-argument version is
--    dropped so there is one function). Premium only (AZ_PLUS_REQUIRED); a discount that does not fit the
--    amount, the items or the percent is AZ_DISCOUNT. Stored once (rule 10).
-- 3. document_payload gains 'discount'; rpc_report_sales gains 'discount_minor' for posted sales.

create table public.sale_discounts (
  transaction_id uuid primary key references public.transactions (id) on delete cascade,
  business_id uuid not null references public.businesses (id) on delete cascade,
  subtotal_minor bigint not null check (subtotal_minor > 0),
  discount_minor bigint not null check (discount_minor > 0),
  percent numeric(5,2) check (percent is null or (percent > 0 and percent < 100)),
  created_at timestamptz not null default now(),
  constraint sale_discounts_below_subtotal check (discount_minor < subtotal_minor)
);
create index sale_discounts_business_idx on public.sale_discounts (business_id);
alter table public.sale_discounts enable row level security;
revoke all on public.sale_discounts from public, anon, authenticated;

drop function if exists public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, jsonb);

CREATE OR REPLACE FUNCTION public.rpc_create_sale_with_items(p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamp with time zone, p_amount_minor bigint, p_received_minor bigint, p_money_account_id uuid DEFAULT NULL::uuid, p_contact_id uuid DEFAULT NULL::uuid, p_category_id uuid DEFAULT NULL::uuid, p_description text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_prescription_ref text DEFAULT NULL::text, p_lines jsonb DEFAULT '[]'::jsonb, p_discount_minor bigint DEFAULT NULL::bigint, p_discount_percent numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  v_subtotal bigint;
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

  -- One discount on the whole sale (Azaria Premium). The books keep the amount to pay; the discount sits beside it.
  if p_discount_minor is not null or p_discount_percent is not null then
    if not public.has_plus(p_business_id) then
      raise exception 'AZ_PLUS_REQUIRED' using errcode = '42501';
    end if;
    if p_discount_minor is null or p_discount_minor <= 0 or p_amount_minor is null or p_amount_minor <= 0 then
      raise exception 'AZ_DISCOUNT' using errcode = '22023';
    end if;
    v_subtotal := p_amount_minor + p_discount_minor;
    if p_discount_percent is not null and (
         p_discount_percent <= 0 or p_discount_percent >= 100
         or p_discount_percent <> round(p_discount_percent, 2)
         or round(v_subtotal * p_discount_percent / 100) <> p_discount_minor) then
      raise exception 'AZ_DISCOUNT' using errcode = '22023';
    end if;
  end if;

  if jsonb_array_length(v_lines) > 0 then
    select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_minor')::bigint)),
           string_agg(btrim(public.clean_text(e ->> 'name')), ', ' order by n)
    into v_sum, v_names
    from jsonb_array_elements(v_lines) with ordinality as l(e, n);
    if v_sum is distinct from p_amount_minor::numeric + coalesce(p_discount_minor, 0) then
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

  -- The discount is stored once per sale; a replay finds it already there.
  if v_subtotal is not null then
    insert into public.sale_discounts (transaction_id, business_id, subtotal_minor, discount_minor, percent)
    values (v_tx, p_business_id, v_subtotal, p_discount_minor, p_discount_percent)
    on conflict (transaction_id) do nothing;
  end if;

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
end $function$;

revoke all on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, jsonb, bigint, numeric) from public, anon;
grant execute on function public.rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, jsonb, bigint, numeric) to authenticated;

-- The discount of one sale for an invoice or receipt, or null.
create or replace function public.document_discount(p_transaction_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object('subtotal_minor', sd.subtotal_minor, 'discount_minor', sd.discount_minor, 'percent', sd.percent)
  from public.sale_discounts sd where sd.transaction_id = p_transaction_id;
$$;
revoke all on function public.document_discount(uuid) from public, anon, authenticated;

do $$
declare
  v_def text;
  v_old text := '''paid_into'', (';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'document_payload';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'discounts: the document payload has changed shape';
  end if;
  if position('document_discount' in v_def) = 0 then
    execute replace(v_def, v_old, '''discount'', public.document_discount(d.transaction_id),' || E'\n    ' || v_old);
  end if;
end $$;

-- Sales for a period, now with the discounts given on those sales.
create or replace function public.rpc_report_sales(p_business_id uuid, p_from date, p_to date, p_filters jsonb default '{}'::jsonb)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  with picked as (
    select id, business_date, amount_minor
    from public.transactions
    where business_id = p_business_id and kind = 'sale' and status = 'posted'
      and business_date between p_from and p_to
      and public.is_member(p_business_id)
  ), days as (
    select business_date, count(*) as n, sum(amount_minor) as s from picked group by business_date
  )
  select jsonb_build_object(
    'total_minor', coalesce((select sum(amount_minor) from picked), 0),
    'discount_minor', coalesce((select sum(sd.discount_minor) from picked p join public.sale_discounts sd on sd.transaction_id = p.id), 0),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('date', business_date, 'count', n, 'total_minor', s)
                                        order by business_date) from days), '[]'::jsonb));
$$;
