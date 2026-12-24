-- Paying a supplier ahead (owner, 2026-12-24). What a payment does not use against a debt is held for that
-- supplier and pays the next credit purchase. The held amount is worked out, never stored (ADR-003).

create view public.v_supplier_advances with (security_invoker = true) as
select t.business_id, t.contact_id, t.id as transaction_id, t.created_at,
       (t.amount_minor - coalesce(sum(a.amount_minor), 0))::bigint as free_minor
from public.transactions t
left join public.payable_allocations a on a.transaction_id = t.id
where t.kind = 'supplier_payment' and t.status = 'posted'
group by t.id;
-- Read only by the functions below.
revoke all on public.v_supplier_advances from anon, authenticated;

-- Puts held money against open debts, oldest first.
create or replace function public.apply_supplier_advances(p_business_id uuid, p_contact_id uuid)
returns void
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_debt record;
  v_paid record;
  v_left bigint;
  v_take bigint;
begin
  perform 1 from public.contacts where id = p_contact_id and business_id = p_business_id for update;
  for v_debt in
    select payable_id, outstanding_minor from public.v_payables
    where business_id = p_business_id and contact_id = p_contact_id and outstanding_minor > 0
    order by created_at, payable_id
  loop
    v_left := v_debt.outstanding_minor;
    for v_paid in
      select transaction_id, free_minor from public.v_supplier_advances
      where business_id = p_business_id and contact_id = p_contact_id and free_minor > 0
      order by created_at, transaction_id
    loop
      exit when v_left = 0;
      v_take := least(v_left, v_paid.free_minor);
      insert into public.payable_allocations (business_id, payable_id, transaction_id, amount_minor)
      values (p_business_id, v_debt.payable_id, v_paid.transaction_id, v_take);
      v_left := v_left - v_take;
    end loop;
  end loop;
end $$;
revoke all on function public.apply_supplier_advances(uuid, uuid) from public, anon, authenticated;

create or replace function public.payable_takes_advance() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform public.apply_supplier_advances(new.business_id, new.contact_id);
  return new;
end $$;
revoke all on function public.payable_takes_advance() from public, anon, authenticated;
create trigger payables_take_advance after insert on public.payables
  for each row execute function public.payable_takes_advance();

-- Undoing a purchase no longer waits for its payments to be undone: the money stays paid and is held ahead.
drop trigger transactions_guard_payable_reversal on public.transactions;
drop function public.guard_payable_reversal();

create or replace function public.settle_supplier_after_undo() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status = 'reversed' and old.status = 'posted' then
    delete from public.payable_allocations a using public.payables p
    where a.payable_id = p.id and p.transaction_id = new.id;
    if new.kind = 'supplier_payment' or exists (select 1 from public.payables where transaction_id = new.id) then
      perform public.apply_supplier_advances(new.business_id, new.contact_id);
    end if;
  end if;
  return new;
end $$;
revoke all on function public.settle_supplier_after_undo() from public, anon, authenticated;
create trigger transactions_settle_supplier after update of status on public.transactions
  for each row execute function public.settle_supplier_after_undo();

-- Pays a supplier by id, or by name for one not yet on the list. Any amount; the rest is held ahead.
drop function public.rpc_pay_supplier(uuid, uuid, timestamptz, uuid, bigint, uuid, text);
create function public.rpc_pay_supplier(
  p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamptz, p_contact_id uuid,
  p_amount_minor bigint, p_money_account_id uuid, p_note text default null, p_supplier_name text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_business public.businesses%rowtype;
  v_supplier uuid := p_contact_id;
  v_name text := btrim(coalesce(public.clean_text(coalesce(p_supplier_name, '')), ''));
  v_occurred timestamptz := coalesce(p_occurred_at, now());
  v_date date;
  v_tx uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_amount_minor is null or p_amount_minor <= 0
     or p_amount_minor > 900000000000000 then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if length(coalesce(p_note, '')) > 1000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_supplier is null then
    if length(v_name) not between 1 and 120 then
      raise exception 'AZ_CONTACT_REQUIRED' using errcode = '22023';
    end if;
    select id into v_supplier from public.contacts
    where business_id = p_business_id and kind in ('supplier', 'both') and is_active and lower(name) = lower(v_name)
    limit 1;
    if v_supplier is null then
      insert into public.contacts (business_id, name, kind) values (p_business_id, v_name, 'supplier')
      returning id into v_supplier;
    end if;
  end if;
  select name into v_name from public.contacts
  where id = v_supplier and business_id = p_business_id and kind in ('supplier', 'both') for update;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  perform 1 from public.money_accounts where id = p_money_account_id and business_id = p_business_id and is_active;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;

  select * into v_business from public.businesses where id = p_business_id;
  v_date := public.business_local_date(p_business_id, v_occurred);
  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code, contact_id,
    description, note, client_operation_id, created_by
  ) values (
    p_business_id, 'supplier_payment', v_occurred, v_date, p_amount_minor, v_business.currency_code, v_supplier,
    v_name, nullif(btrim(public.clean_text(coalesce(p_note, ''))), ''), p_client_operation_id, auth.uid()
  ) returning id into v_tx;
  insert into public.money_movements (business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date)
  values (p_business_id, v_tx, p_money_account_id, -p_amount_minor, v_occurred, v_date);
  perform public.apply_supplier_advances(p_business_id, v_supplier);

  perform public.audit(p_business_id, 'supplier.paid', 'transaction', v_tx,
    jsonb_build_object('amount_minor', p_amount_minor, 'contact_id', v_supplier));
  v_result := jsonb_build_object('transaction_id', v_tx, 'business_date', v_date, 'amount_minor', p_amount_minor,
    'supplier_id', v_supplier);
  return public.sync_record(p_business_id, p_client_operation_id, 'supplier_payment', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then return v_existing; end if;
    raise;
end $$;
revoke all on function public.rpc_pay_supplier(uuid, uuid, timestamptz, uuid, bigint, uuid, text, text) from public, anon;
grant execute on function public.rpc_pay_supplier(uuid, uuid, timestamptz, uuid, bigint, uuid, text, text) to authenticated;

create or replace function public.rpc_list_suppliers(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return jsonb_build_object(
    'total_minor', (select coalesce(sum(outstanding_minor), 0) from public.v_payables where business_id = p_business_id),
    'ahead_minor', (select coalesce(sum(free_minor), 0) from public.v_supplier_advances where business_id = p_business_id),
    'suppliers', (
      select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'owed_minor', x.owed, 'ahead_minor', x.ahead)
                                order by (x.owed = 0), x.owed desc, x.name), '[]'::jsonb)
      from (
        select c.id, c.name,
          (select coalesce(sum(v.outstanding_minor), 0) from public.v_payables v
           where v.business_id = c.business_id and v.contact_id = c.id) as owed,
          (select coalesce(sum(a.free_minor), 0) from public.v_supplier_advances a
           where a.business_id = c.business_id and a.contact_id = c.id) as ahead
        from public.contacts c
        where c.business_id = p_business_id and c.kind in ('supplier', 'both') and c.is_active
        order by 3 desc, c.name
        limit 500
      ) x));
end $$;

-- The history's running figure is below zero when the shop has paid ahead.
do $$
declare
  v_def text;
  v_old text := '''lines'', (';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_supplier';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'supplier advances: rpc_get_supplier is not as expected';
  end if;
  execute replace(v_def, v_old, '''ahead_minor'', (select coalesce(sum(free_minor), 0) from public.v_supplier_advances
                    where business_id = p_business_id and contact_id = p_contact_id),
    ' || v_old);
end $$;
