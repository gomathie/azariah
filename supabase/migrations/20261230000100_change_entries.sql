-- Changing other saved entries, and staff fixing their own (design docs/superpowers/specs/2026-12-18-change-entries-design.md;
-- owner 2026-12-18: "mostly staff, yes build it as you proposed").
--
-- Spending, money received, moving money and owner's money can now be changed the way a sale can (ADR-018): in one
-- database step the old entry is undone exactly as rpc_reverse_transaction does and the corrected one is recorded
-- through the kind's own function. Nothing is deleted (ADR-003).
--
-- Who: the owner and a manager, any posted entry of these kinds; staff, only an entry they saved on the shop's today
-- (sales included). Staff still cannot Undo on its own.
--
-- The reversal allows only owner and manager. A change function that has checked may_change_entry sets a
-- transaction-local marker naming that one entry; the reversal accepts any member only for the entry the marker
-- names. The app cannot set the marker: PostgREST sets only request.* settings and set_config is not exposed.

-- 1. The reversal accepts the marker. Extended in place, as 20261209000200 did, so later additions stay.
do $$
declare
  v_def text;
  v_old text := 'perform public.assert_member(p_business_id, ''{owner,manager}'');';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_reverse_transaction';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'change entries: the reversal function has no role check to extend';
  end if;
  if position('azaria.changing' in v_def) = 0 then
    execute replace(v_def, v_old, 'if coalesce(current_setting(''azaria.changing'', true), '''') = p_transaction_id::text then
    -- A change function already checked may_change_entry for this one entry.
    perform public.assert_member(p_business_id, ''{owner,manager,staff}'');
  else
    perform public.assert_member(p_business_id, ''{owner,manager}'');
  end if;');
  end if;
end $$;

-- 2. Who may change this entry.
create or replace function public.may_change_entry(p_business_id uuid, p_created_by uuid, p_business_date date)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.business_memberships m
    where m.business_id = p_business_id and m.user_id = auth.uid() and m.status = 'active'
      and (m.role in ('owner', 'manager')
           or (m.role = 'staff' and p_created_by = auth.uid() and p_business_date = public.shop_today(p_business_id)))
  );
$$;
revoke all on function public.may_change_entry(uuid, uuid, date) from public, anon, authenticated;

create or replace function public.change_kind_group(p_kind public.transaction_kind)
returns text
language sql immutable
set search_path = public, pg_temp
as $$
  select case
    when p_kind in ('expense', 'stock_purchase') then 'spending'
    when p_kind = 'collection' then 'collection'
    when p_kind = 'transfer' then 'transfer'
    when p_kind in ('owner_contribution', 'owner_withdrawal') then 'owner'
    when p_kind = 'sale' then 'sale'
  end;
$$;
revoke all on function public.change_kind_group(public.transaction_kind) from public, anon, authenticated;

-- 3. The entry as the change form needs it, and whether it may be changed.
create or replace function public.rpc_get_entry_for_change(p_business_id uuid, p_transaction_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_tx public.transactions%rowtype;
  v_group text;
  v_account uuid;
  v_from uuid;
  v_to uuid;
  v_lines jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  select * into v_tx from public.transactions where id = p_transaction_id and business_id = p_business_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  v_group := public.change_kind_group(v_tx.kind);

  select (array_agg(money_account_id order by abs(amount_minor) desc))[1],
         (array_agg(money_account_id) filter (where amount_minor < 0))[1],
         (array_agg(money_account_id) filter (where amount_minor > 0))[1]
  into v_account, v_from, v_to
  from public.money_movements where transaction_id = v_tx.id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', name, 'quantity', quantity, 'unit_price_minor', unit_price_minor, 'stock_item_id', stock_item_id)
           order by position), '[]'::jsonb)
  into v_lines
  from public.expense_lines where transaction_id = v_tx.id;

  return jsonb_build_object(
    'transaction_id', v_tx.id,
    'kind', v_tx.kind,
    'occurred_at', v_tx.occurred_at,
    'amount_minor', v_tx.amount_minor,
    'money_account_id', v_account,
    'from_account_id', v_from,
    'to_account_id', v_to,
    'contact_id', v_tx.contact_id,
    'category_id', v_tx.category_id,
    'description', v_tx.description,
    'note', v_tx.note,
    'lines', coalesce(v_lines, '[]'::jsonb),
    'blocked', case
      when v_group is null or v_group = 'sale' then 'not_changeable'
      when v_tx.status = 'reversed' then 'reversed'
      when not public.may_change_entry(p_business_id, v_tx.created_by, v_tx.business_date) then 'not_allowed'
    end);
end $$;
revoke all on function public.rpc_get_entry_for_change(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_entry_for_change(uuid, uuid) to authenticated;

-- 4. Replace a saved entry with a corrected one, in one step. p_entry carries the new figures:
--    spending:   kind ('expense' | 'stock_purchase'), occurred_at, amount_minor, money_account_id, category_id,
--                description, note, lines
--    collection: occurred_at, amount_minor, money_account_id, contact_id, note
--    transfer:   occurred_at, amount_minor, from_account_id, to_account_id, note
--    owner:      direction ('contribution' | 'withdrawal'), occurred_at, amount_minor, money_account_id, note
create or replace function public.rpc_correct_entry(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_transaction_id uuid,
  p_reason text,
  p_entry jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_tx public.transactions%rowtype;
  v_group text;
  v_new_op uuid := md5(p_client_operation_id::text || ':new')::uuid;
  v_reversal jsonb;
  v_saved jsonb;
  v_kind text;
  v_at timestamptz;
  v_amount bigint;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_transaction_id is null or p_entry is null or jsonb_typeof(p_entry) <> 'object' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_tx from public.transactions where id = p_transaction_id and business_id = p_business_id for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  v_group := public.change_kind_group(v_tx.kind);
  if v_group is null or v_group = 'sale' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_tx.status = 'reversed' then
    raise exception 'AZ_ALREADY_REVERSED' using errcode = '22023';
  end if;
  if not public.may_change_entry(p_business_id, v_tx.created_by, v_tx.business_date) then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;

  begin
    v_at := (p_entry ->> 'occurred_at')::timestamptz;
    v_amount := (p_entry ->> 'amount_minor')::bigint;
  exception when others then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end;

  perform set_config('azaria.changing', v_tx.id::text, true);
  v_reversal := public.rpc_reverse_transaction(
    md5(p_client_operation_id::text || ':undo')::uuid, p_business_id, v_tx.id,
    coalesce(nullif(btrim(public.clean_text(coalesce(p_reason, ''))), ''), 'Changed'));
  perform set_config('azaria.changing', '', true);

  if v_group = 'spending' then
    v_kind := coalesce(p_entry ->> 'kind', v_tx.kind::text);
    if v_kind = 'expense' then
      v_saved := public.rpc_record_expense(v_new_op, p_business_id, v_at, v_amount,
        (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
        p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
    elsif v_kind = 'stock_purchase' then
      v_saved := public.rpc_record_stock_purchase(v_new_op, p_business_id, v_at, v_amount,
        (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
        p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
    else
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
  elsif v_group = 'collection' then
    v_saved := public.rpc_record_collection(v_new_op, p_business_id, v_at,
      (p_entry ->> 'contact_id')::uuid, v_amount, (p_entry ->> 'money_account_id')::uuid, p_entry ->> 'note');
  elsif v_group = 'transfer' then
    v_saved := public.rpc_transfer_between_accounts(v_new_op, p_business_id, v_at,
      (p_entry ->> 'from_account_id')::uuid, (p_entry ->> 'to_account_id')::uuid, v_amount, p_entry ->> 'note');
  else
    v_saved := public.rpc_record_owner_movement(v_new_op, p_business_id, v_at, v_amount,
      (p_entry ->> 'money_account_id')::uuid, coalesce(p_entry ->> 'direction',
        case v_tx.kind when 'owner_contribution' then 'contribution' else 'withdrawal' end), p_entry ->> 'note');
  end if;

  perform public.audit(p_business_id, 'transaction.corrected', 'transaction', v_tx.id,
    jsonb_build_object('reversal_id', v_reversal ->> 'transaction_id', 'new_id', v_saved ->> 'transaction_id'));

  v_result := v_saved || jsonb_build_object(
    'replaces_transaction_id', v_tx.id,
    'reversal_transaction_id', v_reversal ->> 'transaction_id');
  return public.sync_record(p_business_id, p_client_operation_id, 'entry_correction', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_correct_entry(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.rpc_correct_entry(uuid, uuid, uuid, text, jsonb) to authenticated;

-- 5. Sales: staff may change their own sale of today. Same function, the role check widened to may_change_entry.
do $$
declare
  v_def text;
  v_old text := 'perform public.assert_member(p_business_id, ''{owner,manager}'');';
  v_undo text := 'v_reversal := public.rpc_reverse_transaction(';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_correct_sale';
  if v_def is null or position(v_old in v_def) = 0 or position(v_undo in v_def) = 0 then
    raise exception 'change entries: rpc_correct_sale is not as expected';
  end if;
  if position('may_change_entry' in v_def) = 0 then
    v_def := replace(v_def, v_old, 'perform public.assert_member(p_business_id, ''{owner,manager,staff}'');');
    v_def := replace(v_def, v_undo, 'if not public.may_change_entry(p_business_id, v_tx.created_by, v_tx.business_date) then
    raise exception ''AZ_FORBIDDEN'' using errcode = ''42501'';
  end if;
  perform set_config(''azaria.changing'', v_tx.id::text, true);
  ' || v_undo);
    v_def := replace(v_def, 'v_sale := public.rpc_create_sale_with_items(',
      'perform set_config(''azaria.changing'', '''', true);
  v_sale := public.rpc_create_sale_with_items(');
    execute v_def;
  end if;
end $$;

-- The sale change form learns when staff may not change it.
do $$
declare
  v_def text;
  v_old text := 'when public.sale_paid_later(v_tx.id) > 0 then ''has_payments''';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_sale_for_change';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'change entries: rpc_get_sale_for_change is not as expected';
  end if;
  if position('not_allowed' in v_def) = 0 then
    execute replace(v_def, v_old, v_old || '
    when not public.may_change_entry(p_business_id, v_tx.created_by, v_tx.business_date) then ''not_allowed''');
  end if;
end $$;
