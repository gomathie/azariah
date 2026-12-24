-- Supplier debts (design docs/superpowers/specs/2026-12-24-account-book-design.md, step 5). Goods or services
-- bought on credit count as spending on the day bought; money moves only when it is paid. What is owed is worked
-- out from the rows (ADR-003); no balance is stored.

create table public.payables (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  contact_id uuid not null references public.contacts (id) on delete cascade,
  -- The spending entry. Undoing it removes the debt from every list.
  transaction_id uuid not null unique references public.transactions (id) on delete cascade,
  amount_minor bigint not null check (amount_minor > 0),
  created_at timestamptz not null default now()
);
create index payables_contact_idx on public.payables (business_id, contact_id, created_at);

create table public.payable_allocations (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  payable_id uuid not null references public.payables (id) on delete cascade,
  -- The "Paid a supplier" entry. A payment whose entry is undone no longer counts.
  transaction_id uuid not null references public.transactions (id) on delete cascade,
  amount_minor bigint not null check (amount_minor > 0),
  created_at timestamptz not null default now()
);
create index payable_allocations_payable_idx on public.payable_allocations (payable_id);
create index payable_allocations_transaction_idx on public.payable_allocations (transaction_id);
create index payable_allocations_business_idx on public.payable_allocations (business_id);

alter table public.payables enable row level security;
alter table public.payable_allocations enable row level security;
revoke all on public.payables, public.payable_allocations from anon, authenticated;
-- Read only. Every write goes through the functions below (ADR-002).
grant select on public.payables, public.payable_allocations to authenticated;
create policy payables_select_member on public.payables
  for select to authenticated using (public.is_member(business_id));
create policy payable_allocations_select_member on public.payable_allocations
  for select to authenticated using (public.is_member(business_id));

-- One row per debt that still stands, with what is left of it.
create view public.v_payables with (security_invoker = true) as
select p.business_id, p.id as payable_id, p.contact_id, p.transaction_id, p.amount_minor, p.created_at,
       (p.amount_minor - coalesce(a.paid_minor, 0))::bigint as outstanding_minor
from public.payables p
join public.transactions pt on pt.id = p.transaction_id and pt.status = 'posted'
left join (
  select al.payable_id, sum(al.amount_minor) as paid_minor
  from public.payable_allocations al
  join public.transactions t on t.id = al.transaction_id and t.status = 'posted'
  group by al.payable_id
) a on a.payable_id = p.id;
revoke all on public.v_payables from anon, authenticated;
grant select on public.v_payables to authenticated;

-- A purchase with payments against it cannot be undone until the payments are.
create or replace function public.guard_payable_reversal() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status = 'reversed' and old.status = 'posted' and exists (
    select 1 from public.payables p
    join public.payable_allocations a on a.payable_id = p.id
    join public.transactions t on t.id = a.transaction_id and t.status = 'posted'
    where p.transaction_id = old.id
  ) then
    raise exception 'AZ_PURCHASE_HAS_PAYMENTS' using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.guard_payable_reversal() from public, anon, authenticated;
create trigger transactions_guard_payable_reversal before update of status on public.transactions
  for each row execute function public.guard_payable_reversal();

-- Spending bought on credit, fully or partly. p_entry is the spending entry plus paid_minor and either
-- supplier_id or supplier_name. money_account_id is where any part paid now comes from.
create or replace function public.rpc_record_spend_on_credit(
  p_client_operation_id uuid, p_business_id uuid, p_kind text, p_entry jsonb
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_saved jsonb;
  v_tx uuid;
  v_supplier uuid;
  v_name text := btrim(coalesce(public.clean_text(p_entry ->> 'supplier_name'), ''));
  v_at timestamptz;
  v_amount bigint;
  v_paid bigint;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  begin
    v_at := (p_entry ->> 'occurred_at')::timestamptz;
    v_amount := (p_entry ->> 'amount_minor')::bigint;
    v_paid := coalesce((p_entry ->> 'paid_minor')::bigint, 0);
    v_supplier := (p_entry ->> 'supplier_id')::uuid;
  exception when others then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end;
  if p_client_operation_id is null or p_kind not in ('expense', 'stock_purchase') then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_amount is null or v_paid < 0 or v_paid >= v_amount then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if v_supplier is not null then
    perform 1 from public.contacts
    where id = v_supplier and business_id = p_business_id and kind in ('supplier', 'both');
    if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  elsif length(v_name) between 1 and 120 then
    select id into v_supplier from public.contacts
    where business_id = p_business_id and kind in ('supplier', 'both') and is_active and lower(name) = lower(v_name)
    limit 1;
    if v_supplier is null then
      insert into public.contacts (business_id, name, kind) values (p_business_id, v_name, 'supplier')
      returning id into v_supplier;
    end if;
  else
    raise exception 'AZ_CONTACT_REQUIRED' using errcode = '22023';
  end if;

  -- The spending itself is recorded by its own function, so lines, stock and checks stay in one place.
  if p_kind = 'expense' then
    v_saved := public.rpc_record_expense(p_client_operation_id, p_business_id, v_at, v_amount,
      (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
      p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
  else
    v_saved := public.rpc_record_stock_purchase(p_client_operation_id, p_business_id, v_at, v_amount,
      (p_entry ->> 'money_account_id')::uuid, (p_entry ->> 'category_id')::uuid,
      p_entry ->> 'description', p_entry ->> 'note', coalesce(p_entry -> 'lines', '[]'::jsonb));
  end if;
  v_tx := (v_saved ->> 'transaction_id')::uuid;

  -- Only the part paid now leaves the account.
  if v_paid = 0 then
    delete from public.money_movements where transaction_id = v_tx;
  else
    update public.money_movements set amount_minor = -v_paid where transaction_id = v_tx;
  end if;
  update public.transactions set contact_id = v_supplier where id = v_tx;
  insert into public.payables (business_id, contact_id, transaction_id, amount_minor)
  values (p_business_id, v_supplier, v_tx, v_amount - v_paid);
  return v_saved;
end $$;
revoke all on function public.rpc_record_spend_on_credit(uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.rpc_record_spend_on_credit(uuid, uuid, text, jsonb) to authenticated;

create or replace function public.rpc_pay_supplier(
  p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamptz, p_contact_id uuid,
  p_amount_minor bigint, p_money_account_id uuid, p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_business public.businesses%rowtype;
  v_name text;
  v_owed bigint;
  v_left bigint;
  v_take bigint;
  v_occurred timestamptz := coalesce(p_occurred_at, now());
  v_date date;
  v_tx uuid;
  v_rec record;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if length(coalesce(p_note, '')) > 1000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  -- Lock the supplier so two payments sent together cannot both fit under what is owed.
  select name into v_name from public.contacts where id = p_contact_id and business_id = p_business_id for update;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  perform 1 from public.money_accounts where id = p_money_account_id and business_id = p_business_id and is_active;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  select coalesce(sum(outstanding_minor), 0) into v_owed
  from public.v_payables where business_id = p_business_id and contact_id = p_contact_id;
  if p_amount_minor > v_owed then raise exception 'AZ_EXCEEDS_DEBT' using errcode = '22023'; end if;

  select * into v_business from public.businesses where id = p_business_id;
  v_date := public.business_local_date(p_business_id, v_occurred);
  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code, contact_id,
    description, note, client_operation_id, created_by
  ) values (
    p_business_id, 'supplier_payment', v_occurred, v_date, p_amount_minor, v_business.currency_code, p_contact_id,
    v_name, nullif(btrim(public.clean_text(coalesce(p_note, ''))), ''), p_client_operation_id, auth.uid()
  ) returning id into v_tx;
  insert into public.money_movements (business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date)
  values (p_business_id, v_tx, p_money_account_id, -p_amount_minor, v_occurred, v_date);

  -- Oldest debt first.
  v_left := p_amount_minor;
  for v_rec in
    select payable_id, outstanding_minor from public.v_payables
    where business_id = p_business_id and contact_id = p_contact_id and outstanding_minor > 0
    order by created_at, payable_id
  loop
    exit when v_left = 0;
    v_take := least(v_left, v_rec.outstanding_minor);
    insert into public.payable_allocations (business_id, payable_id, transaction_id, amount_minor)
    values (p_business_id, v_rec.payable_id, v_tx, v_take);
    v_left := v_left - v_take;
  end loop;

  perform public.audit(p_business_id, 'supplier.paid', 'transaction', v_tx,
    jsonb_build_object('amount_minor', p_amount_minor, 'contact_id', p_contact_id));
  v_result := jsonb_build_object('transaction_id', v_tx, 'business_date', v_date, 'amount_minor', p_amount_minor,
    'outstanding_minor', v_owed - p_amount_minor);
  return public.sync_record(p_business_id, p_client_operation_id, 'supplier_payment', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then return v_existing; end if;
    raise;
end $$;
revoke all on function public.rpc_pay_supplier(uuid, uuid, timestamptz, uuid, bigint, uuid, text) from public, anon;
grant execute on function public.rpc_pay_supplier(uuid, uuid, timestamptz, uuid, bigint, uuid, text) to authenticated;

create or replace function public.rpc_list_suppliers(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return jsonb_build_object(
    'total_minor', (select coalesce(sum(outstanding_minor), 0) from public.v_payables where business_id = p_business_id),
    'suppliers', (
      select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'owed_minor', x.owed)
                                order by (x.owed = 0), x.owed desc, x.name), '[]'::jsonb)
      from (
        select c.id, c.name, coalesce(sum(v.outstanding_minor), 0) as owed
        from public.contacts c
        left join public.v_payables v on v.contact_id = c.id and v.business_id = c.business_id
        where c.business_id = p_business_id and c.kind in ('supplier', 'both') and c.is_active
        group by c.id, c.name
        order by 3 desc, c.name
        limit 500
      ) x));
end $$;
revoke all on function public.rpc_list_suppliers(uuid) from public, anon;
grant execute on function public.rpc_list_suppliers(uuid) to authenticated;

-- One supplier: what is owed and the history, newest first.
create or replace function public.rpc_get_supplier(p_business_id uuid, p_contact_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_name text;
begin
  perform public.assert_member(p_business_id);
  select name into v_name from public.contacts where id = p_contact_id and business_id = p_business_id;
  if not found then raise exception 'AZ_NOT_FOUND' using errcode = '22023'; end if;
  return jsonb_build_object(
    'name', v_name,
    'owed_minor', (select coalesce(sum(outstanding_minor), 0) from public.v_payables
                   where business_id = p_business_id and contact_id = p_contact_id),
    'lines', (
      with lines as (
        select t.business_date, t.created_at, t.id, t.kind::text as kind, coalesce(t.description, t.note) as description,
               p.amount_minor as added_minor, 0::bigint as paid_minor
        from public.payables p join public.transactions t on t.id = p.transaction_id and t.status = 'posted'
        where p.business_id = p_business_id and p.contact_id = p_contact_id
        union all
        select t.business_date, t.created_at, t.id, t.kind::text, t.note, 0, t.amount_minor
        from public.transactions t
        where t.business_id = p_business_id and t.contact_id = p_contact_id
          and t.kind = 'supplier_payment' and t.status = 'posted'
      ), running as (
        select *, sum(added_minor - paid_minor) over (order by business_date, created_at, id) as balance_minor from lines
      )
      select coalesce(jsonb_agg(jsonb_build_object(
        'date', business_date, 'kind', kind, 'description', description, 'added_minor', added_minor,
        'paid_minor', paid_minor, 'balance_minor', balance_minor, 'transaction_id', id
      ) order by business_date desc, created_at desc, id desc), '[]'::jsonb)
      from (select * from running order by business_date desc, created_at desc, id desc limit 500) newest));
end $$;
revoke all on function public.rpc_get_supplier(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_supplier(uuid, uuid) to authenticated;

-- Changing a credit purchase would record it again as paid. It is undone and entered again instead.
do $$
declare
  v_def text;
  v_old text := 'if not public.may_change_entry(p_business_id, v_tx.created_by, v_tx.business_date) then';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_correct_entry';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'supplier debts: the change function has no permission step to extend';
  end if;
  if position('AZ_CREDIT_PURCHASE' in v_def) = 0 then
    execute replace(v_def, v_old, 'if exists (select 1 from public.payables where transaction_id = v_tx.id) then
    raise exception ''AZ_CREDIT_PURCHASE'' using errcode = ''22023'';
  end if;
  ' || v_old);
  end if;
end $$;

-- Home: what the shop owes its suppliers.
do $$
declare
  v_def text;
  v_old text := '''accounts'', v_accounts';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_dashboard_summary';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'supplier debts: the dashboard summary has no accounts key to extend';
  end if;
  if position('suppliers_owed_minor' in v_def) = 0 then
    execute replace(v_def, v_old, v_old || ',
    ''suppliers_owed_minor'', (
      select coalesce(sum(outstanding_minor), 0) from public.v_payables where business_id = p_business_id
    )');
  end if;
end $$;
