-- Charges (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 4): a Mobile Money fee or bank
-- charge is saved in the same step as the payment, move or spending it belongs to, as an ordinary expense in the
-- category "Charges", so every report already counts it. Undoing or editing the entry undoes the charge.

alter table public.transactions add column charge_for_id uuid references public.transactions (id) on delete cascade;
create index transactions_charge_for_idx on public.transactions (charge_for_id) where charge_for_id is not null;

-- Saves the charge for one entry. Its operation id is derived from the entry's, so a repeat saves it once.
create or replace function public.record_charge(
  p_client_operation_id uuid, p_business_id uuid, p_parent_id uuid, p_charge_minor bigint
) returns void
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_parent public.transactions%rowtype;
  v_account uuid;
  v_category uuid;
  v_saved jsonb;
begin
  if coalesce(p_charge_minor, 0) = 0 then
    return;
  end if;
  if p_charge_minor < 0 then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  select * into v_parent from public.transactions where id = p_parent_id and business_id = p_business_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  -- The account the charge leaves: where money moved from when moving, otherwise the entry's own account.
  select money_account_id into v_account from public.money_movements
  where transaction_id = p_parent_id
  order by amount_minor limit 1;
  if v_account is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  insert into public.categories (business_id, kind, name)
  values (p_business_id, 'operating_expense', 'Charges')
  on conflict (business_id, kind, name) do update set is_active = true
  returning id into v_category;
  v_saved := public.rpc_record_expense(
    md5(p_client_operation_id::text || ':charge')::uuid, p_business_id, v_parent.occurred_at, p_charge_minor,
    v_account, v_category, 'Charges', null);
  update public.transactions set charge_for_id = p_parent_id where id = (v_saved ->> 'transaction_id')::uuid;
end $$;
revoke all on function public.record_charge(uuid, uuid, uuid, bigint) from public, anon, authenticated;

-- A payment received, money moved or spending, with its charge, in one step.
create or replace function public.rpc_record_with_charge(
  p_client_operation_id uuid, p_business_id uuid, p_kind text, p_entry jsonb, p_charge_minor bigint
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_saved jsonb;
  v_at timestamptz;
  v_amount bigint;
  v_charge bigint := coalesce(p_charge_minor, 0);
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  if p_client_operation_id is null or p_entry is null or jsonb_typeof(p_entry) <> 'object' or v_charge < 0 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  begin
    v_at := (p_entry ->> 'occurred_at')::timestamptz;
    v_amount := (p_entry ->> 'amount_minor')::bigint;
  exception when others then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end;

  -- Each function below replays on a repeated id, so the whole step is safe to send twice.
  if p_kind = 'collection' then
    v_saved := public.rpc_record_collection(p_client_operation_id, p_business_id, v_at,
      (p_entry ->> 'contact_id')::uuid, v_amount, (p_entry ->> 'money_account_id')::uuid, p_entry ->> 'note');
  elsif p_kind = 'transfer' then
    v_saved := public.rpc_transfer_between_accounts(p_client_operation_id, p_business_id, v_at,
      (p_entry ->> 'from_account_id')::uuid, (p_entry ->> 'to_account_id')::uuid, v_amount, p_entry ->> 'note');
  elsif p_kind = 'expense' then
    v_saved := public.rpc_record_expense(p_client_operation_id, p_business_id, v_at, v_amount,
      (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
      p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
  elsif p_kind = 'stock_purchase' then
    v_saved := public.rpc_record_stock_purchase(p_client_operation_id, p_business_id, v_at, v_amount,
      (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
      p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
  else
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  perform public.record_charge(p_client_operation_id, p_business_id, (v_saved ->> 'transaction_id')::uuid, v_charge);
  return v_saved;
end $$;
revoke all on function public.rpc_record_with_charge(uuid, uuid, text, jsonb, bigint) from public, anon;
grant execute on function public.rpc_record_with_charge(uuid, uuid, text, jsonb, bigint) to authenticated;

-- Undoing an entry undoes its charge.
create or replace function public.reverse_charges() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_charge record;
  v_before text := coalesce(current_setting('azaria.changing', true), '');
begin
  if new.status = 'reversed' and old.status = 'posted' then
    for v_charge in
      select id from public.transactions where charge_for_id = new.id and status = 'posted'
    loop
      -- Whoever may undo the entry may undo its charge with it.
      perform set_config('azaria.changing', v_charge.id::text, true);
      perform public.rpc_reverse_transaction(
        md5(new.id::text || ':uncharge')::uuid, new.business_id, v_charge.id, 'Entry undone');
    end loop;
    perform set_config('azaria.changing', v_before, true);
  end if;
  return new;
end $$;
revoke all on function public.reverse_charges() from public, anon, authenticated;
create trigger transactions_reverse_charges after update of status on public.transactions
  for each row execute function public.reverse_charges();

-- Editing keeps the charge: the corrected entry gets the charge sent with it, or else the one it had.
do $$
declare
  v_def text;
  v_old_reverse text := 'perform set_config(''azaria.changing'', v_tx.id::text, true);';
  v_old_audit text := 'perform public.audit(p_business_id, ''transaction.corrected''';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_correct_entry';
  if v_def is null or position(v_old_reverse in v_def) = 0 or position(v_old_audit in v_def) = 0 then
    raise exception 'charges: the change function no longer has the expected steps';
  end if;
  if position('record_charge' in v_def) = 0 then
    v_def := replace(v_def, v_old_reverse, 'if not (p_entry ? ''charge_minor'') then
    p_entry := p_entry || jsonb_build_object(''charge_minor'', (
      select coalesce(sum(amount_minor), 0) from public.transactions where charge_for_id = v_tx.id and status = ''posted''));
  end if;
  ' || v_old_reverse);
    execute replace(v_def, v_old_audit, 'perform public.record_charge(v_new_op, p_business_id,
    (v_saved ->> ''transaction_id'')::uuid, (p_entry ->> ''charge_minor'')::bigint);

  ' || v_old_audit);
  end if;
end $$;
