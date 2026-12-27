-- Five recent customer suggestions and optional supplier attribution for paid spending.

create or replace function public.rpc_recent_customers(p_business_id uuid)
returns jsonb language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('contact_id', r.contact_id) order by r.last_used desc)
    from (
      select t.contact_id, max(t.occurred_at) as last_used
      from public.transactions t
      join public.contacts c on c.id = t.contact_id and c.business_id = t.business_id
      where t.business_id = p_business_id and t.status = 'posted'
        and t.kind in ('sale', 'collection') and c.kind in ('customer', 'both') and c.is_active
      group by t.contact_id order by max(t.occurred_at) desc limit 5
    ) r), '[]'::jsonb);
end $$;
revoke all on function public.rpc_recent_customers(uuid) from public, anon;
grant execute on function public.rpc_recent_customers(uuid) to authenticated;

-- Existing RPC has no payee argument. The overload delegates using an inner operation id and stores
-- the outer answer, so retrying the same client operation cannot change its supplier attribution.
alter function public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)
  rename to rpc_record_expense_core;
revoke all on function public.rpc_record_expense_core(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)
  from public, anon, authenticated;
create function public.rpc_record_expense(
  p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamptz, p_amount_minor bigint,
  p_money_account_id uuid, p_category_id uuid, p_description text default null, p_note text default null,
  p_lines jsonb default '[]'::jsonb, p_supplier_id uuid default null
) returns jsonb language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_replay jsonb; v_result jsonb; v_inner uuid := md5(p_client_operation_id::text || ':expense-attribution')::uuid;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_replay := public.sync_replay(p_client_operation_id);
  if v_replay is not null then return v_replay; end if;
  if p_supplier_id is not null and not exists (select 1 from public.contacts c where c.id = p_supplier_id
      and c.business_id = p_business_id and c.kind in ('supplier', 'both') and c.is_active) then
    raise exception 'AZ_CONTACT_INVALID' using errcode = '22023';
  end if;
  v_result := public.rpc_record_expense_core(v_inner, p_business_id, p_occurred_at, p_amount_minor,
    p_money_account_id, p_category_id, p_description, p_note, p_lines);
  if p_supplier_id is not null then
    update public.transactions set contact_id = p_supplier_id
    where id = (v_result ->> 'transaction_id')::uuid and business_id = p_business_id;
  end if;
  v_result := v_result || jsonb_build_object('supplier_id', p_supplier_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'expense_with_supplier', v_result);
end $$;
revoke all on function public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb, uuid) from public, anon;
grant execute on function public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb, uuid) to authenticated;

alter function public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)
  rename to rpc_record_stock_purchase_core;
revoke all on function public.rpc_record_stock_purchase_core(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)
  from public, anon, authenticated;
create function public.rpc_record_stock_purchase(
  p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamptz, p_amount_minor bigint,
  p_money_account_id uuid, p_category_id uuid, p_description text default null, p_note text default null,
  p_lines jsonb default '[]'::jsonb, p_supplier_id uuid default null
) returns jsonb language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_replay jsonb; v_result jsonb; v_inner uuid := md5(p_client_operation_id::text || ':stock-attribution')::uuid;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_replay := public.sync_replay(p_client_operation_id);
  if v_replay is not null then return v_replay; end if;
  if p_supplier_id is not null and not exists (select 1 from public.contacts c where c.id = p_supplier_id
      and c.business_id = p_business_id and c.kind in ('supplier', 'both') and c.is_active) then
    raise exception 'AZ_CONTACT_INVALID' using errcode = '22023';
  end if;
  v_result := public.rpc_record_stock_purchase_core(v_inner, p_business_id, p_occurred_at, p_amount_minor,
    p_money_account_id, p_category_id, p_description, p_note, p_lines);
  if p_supplier_id is not null then
    update public.transactions set contact_id = p_supplier_id
    where id = (v_result ->> 'transaction_id')::uuid and business_id = p_business_id;
  end if;
  v_result := v_result || jsonb_build_object('supplier_id', p_supplier_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'stock_purchase_with_supplier', v_result);
end $$;
revoke all on function public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb, uuid) from public, anon;
grant execute on function public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb, uuid) to authenticated;

-- Keep the existing one-step charge path, and its replay id, while forwarding an optional supplier.
do $$
declare v_def text; v_old text; v_new text;
begin
  select pg_get_functiondef(p.oid) into v_def from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_record_with_charge';
  if v_def is null then raise exception 'entry attribution: charge function missing'; end if;
  v_old := 'p_entry ->> ''description'', p_entry ->> ''note'', coalesce(p_entry -> ''lines'', ''[]''::jsonb));';
  v_new := 'p_entry ->> ''description'', p_entry ->> ''note'', coalesce(p_entry -> ''lines'', ''[]''::jsonb), (p_entry ->> ''supplier_id'')::uuid);';
  if position('supplier_id' in v_def) = 0 then
    if position(v_old in v_def) = 0 then raise exception 'entry attribution: charge expense call changed'; end if;
    v_def := replace(v_def, v_old, v_new);
    execute v_def;
  end if;
end $$;

-- A corrected expense keeps its optional supplier, checked again by the database.
do $$
declare v_def text; v_old text; v_new text;
begin
  select pg_get_functiondef(p.oid) into v_def from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_correct_entry';
  if v_def is null then raise exception 'entry attribution: correction function missing'; end if;
  v_old := 'perform public.audit(p_business_id, ''transaction.corrected'', ''transaction'', v_tx.id,';
  v_new := 'if v_group = ''spending'' and nullif(p_entry ->> ''supplier_id'', '''') is not null then
    update public.transactions set contact_id = (p_entry ->> ''supplier_id'')::uuid
    where id = (v_saved ->> ''transaction_id'')::uuid and business_id = p_business_id
      and exists (select 1 from public.contacts c where c.id = (p_entry ->> ''supplier_id'')::uuid
        and c.business_id = p_business_id and c.kind in (''supplier'', ''both'') and c.is_active);
    if not found then raise exception ''AZ_CONTACT_INVALID'' using errcode = ''22023''; end if;
  elsif v_group = ''spending'' then
    update public.transactions set contact_id = null where id = (v_saved ->> ''transaction_id'')::uuid;
  end if;
  perform public.audit(p_business_id, ''transaction.corrected'', ''transaction'', v_tx.id,';
  if position('supplier_id' in v_def) = 0 then
    if position(v_old in v_def) = 0 then raise exception 'entry attribution: correction marker changed'; end if;
    execute replace(v_def, v_old, v_new);
  end if;
end $$;

-- Five distinct spending descriptions, newest first.
do $$
declare v_def text;
begin
  select pg_get_functiondef(p.oid) into v_def from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_recent_expense_descriptions';
  if v_def is null then raise exception 'entry attribution: recent expense function missing'; end if;
  if position('limit 6' in lower(v_def)) > 0 then execute regexp_replace(v_def, 'limit 6', 'limit 5', 'i'); end if;
end $$;
