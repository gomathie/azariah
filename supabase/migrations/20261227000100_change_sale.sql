-- Changing a saved sale (design docs/superpowers/specs/2026-12-14-change-sale-design.md; owner: "any change,
-- total too"). The owner or a manager opens the sale filled in, fixes it and saves. In one database
-- transaction the old sale is undone exactly as rpc_reverse_transaction does (mirror entry, debt closed, stock
-- put back, its invoices and receipts cancelled) and the corrected sale is recorded through
-- rpc_create_sale_with_items (lines, discount, stock). Nothing is deleted (ADR-003).
--
-- Refused when a later payment or a deposit was applied to the sale's debt (AZ_SALE_HAS_PAYMENTS): undoing the
-- sale would strand that money. The person undoes the payment first.
--
-- Rule 10: the two inner calls get operation ids derived from the one the screen sends, and the whole answer is
-- recorded under it, so a retry returns the first answer and changes nothing.

-- What a sale's debt received from other entries (payments, deposits), net of any that were undone.
create or replace function public.sale_paid_later(p_transaction_id uuid)
returns bigint
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(sum(ca.amount_minor), 0)::bigint
  from public.credit_allocations ca
  join public.receivables r on r.id = ca.receivable_id
  where r.transaction_id = p_transaction_id
    and ca.transaction_id <> p_transaction_id
    and not exists (select 1 from public.transactions u where u.reverses_transaction_id = p_transaction_id and u.id = ca.transaction_id);
$$;
revoke all on function public.sale_paid_later(uuid) from public, anon, authenticated;

-- The sale as the change form needs it, and whether it may be changed.
create or replace function public.rpc_get_sale_for_change(p_business_id uuid, p_transaction_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_tx public.transactions%rowtype;
  v_received bigint;
  v_account uuid;
  v_lines jsonb;
  v_names text;
  v_discount jsonb;
  v_blocked text;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');

  select * into v_tx from public.transactions where id = p_transaction_id and business_id = p_business_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  select coalesce(sum(amount_minor), 0), (array_agg(money_account_id order by amount_minor desc))[1]
  into v_received, v_account
  from public.money_movements where transaction_id = v_tx.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', name, 'quantity', quantity, 'unit_price_minor', unit_price_minor, 'stock_item_id', stock_item_id)
           order by position), '[]'::jsonb),
         string_agg(name, ', ' order by position)
  into v_lines, v_names
  from public.sale_lines where transaction_id = v_tx.id;

  select jsonb_build_object('subtotal_minor', subtotal_minor, 'discount_minor', discount_minor, 'percent', percent)
  into v_discount
  from public.sale_discounts where transaction_id = v_tx.id;

  v_blocked := case
    when v_tx.kind <> 'sale' then 'not_sale'
    when v_tx.status = 'reversed' then 'reversed'
    when public.sale_paid_later(v_tx.id) > 0 then 'has_payments'
  end;

  return jsonb_build_object(
    'transaction_id', v_tx.id,
    'occurred_at', v_tx.occurred_at,
    'amount_minor', v_tx.amount_minor,
    'received_minor', v_received,
    'money_account_id', case when v_received > 0 then v_account end,
    'contact_id', v_tx.contact_id,
    'category_id', v_tx.category_id,
    -- The item names the database wrote as the description are not offered back as typed text.
    'description', case when v_names is not null and v_tx.description = left(v_names, 240) then null else v_tx.description end,
    'note', v_tx.note,
    'prescription_ref', v_tx.prescription_ref,
    'lines', v_lines,
    'discount', v_discount,
    'blocked', v_blocked
  );
end $$;
revoke all on function public.rpc_get_sale_for_change(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_sale_for_change(uuid, uuid) to authenticated;

create or replace function public.rpc_correct_sale(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_transaction_id uuid,
  p_reason text,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_received_minor bigint,
  p_money_account_id uuid default null,
  p_contact_id uuid default null,
  p_category_id uuid default null,
  p_description text default null,
  p_note text default null,
  p_lines jsonb default '[]'::jsonb,
  p_prescription_ref text default null,
  p_discount_minor bigint default null,
  p_discount_percent numeric default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_tx public.transactions%rowtype;
  v_reversal jsonb;
  v_sale jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_transaction_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_tx from public.transactions where id = p_transaction_id and business_id = p_business_id for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_tx.kind <> 'sale' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_tx.status = 'reversed' then
    raise exception 'AZ_ALREADY_REVERSED' using errcode = '22023';
  end if;
  if public.sale_paid_later(v_tx.id) > 0 then
    raise exception 'AZ_SALE_HAS_PAYMENTS' using errcode = '22023';
  end if;

  v_reversal := public.rpc_reverse_transaction(
    md5(p_client_operation_id::text || ':undo')::uuid, p_business_id, v_tx.id,
    coalesce(nullif(btrim(public.clean_text(coalesce(p_reason, ''))), ''), 'Changed'));

  v_sale := public.rpc_create_sale_with_items(
    md5(p_client_operation_id::text || ':sale')::uuid, p_business_id, p_occurred_at, p_amount_minor, p_received_minor,
    p_money_account_id, p_contact_id, p_category_id, p_description, p_note, '[]'::jsonb, p_prescription_ref,
    coalesce(p_lines, '[]'::jsonb), p_discount_minor, p_discount_percent);

  perform public.audit(p_business_id, 'sale.corrected', 'transaction', v_tx.id,
    jsonb_build_object('reversal_id', v_reversal ->> 'transaction_id', 'new_id', v_sale ->> 'transaction_id'));

  v_result := v_sale || jsonb_build_object(
    'replaces_transaction_id', v_tx.id,
    'reversal_transaction_id', v_reversal ->> 'transaction_id');
  return public.sync_record(p_business_id, p_client_operation_id, 'sale_correction', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_correct_sale(uuid, uuid, uuid, text, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, bigint, numeric) from public, anon;
grant execute on function public.rpc_correct_sale(uuid, uuid, uuid, text, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, bigint, numeric) to authenticated;
