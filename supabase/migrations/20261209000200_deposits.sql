-- Deposits: money a customer pays before they owe it (ADR-014).
--
-- A deposit is not a sale. It is money in the shop's account that still belongs to the customer
-- until they buy something. When that customer later owes the shop (a sale on credit), the debt is
-- paid from the deposit at once, oldest deposit first, with an entry "Paid from deposit" that moves
-- no money. What is left of a deposit is worked out from the rows (ADR-003); no balance is stored.
--
-- Also fixed here: undoing a customer's payment now puts back what they owe. Before, the money
-- left the account but the debt stayed "paid".

-- ---------------------------------------------------------------------------
-- tables
-- ---------------------------------------------------------------------------
create table public.customer_deposits (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  contact_id uuid not null references public.contacts (id),
  amount_minor bigint not null check (amount_minor > 0),
  currency_code char(3) not null,
  -- The "Deposit received" entry in the daybook. Undoing that entry removes the deposit.
  transaction_id uuid not null unique references public.transactions (id) on delete cascade,
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now()
);
create index customer_deposits_contact_idx on public.customer_deposits (business_id, contact_id, created_at);

create table public.deposit_uses (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  deposit_id uuid not null references public.customer_deposits (id) on delete cascade,
  -- The "Paid from deposit" entry. A use whose entry is undone no longer counts.
  transaction_id uuid not null references public.transactions (id) on delete cascade,
  amount_minor bigint not null check (amount_minor > 0),
  created_at timestamptz not null default now()
);
create index deposit_uses_deposit_idx on public.deposit_uses (deposit_id);
create index deposit_uses_transaction_idx on public.deposit_uses (transaction_id);
create index deposit_uses_business_idx on public.deposit_uses (business_id);

alter table public.customer_deposits enable row level security;
alter table public.deposit_uses enable row level security;
revoke all on public.customer_deposits, public.deposit_uses from anon, authenticated;
-- Read only. Every write goes through the functions below (ADR-002).
grant select on public.customer_deposits, public.deposit_uses to authenticated;
create policy customer_deposits_select_member on public.customer_deposits
  for select to authenticated using (public.is_member(business_id));
create policy deposit_uses_select_member on public.deposit_uses
  for select to authenticated using (public.is_member(business_id));

-- What each customer still has paid ahead. Only customers with something left appear.
create view public.v_customer_deposits with (security_invoker = true) as
select d.business_id, d.contact_id,
       (sum(d.amount_minor) - coalesce(sum(u.used_minor), 0))::bigint as deposit_minor
from public.customer_deposits d
join public.transactions dt on dt.id = d.transaction_id and dt.status = 'posted'
left join (
  select u.deposit_id, sum(u.amount_minor) as used_minor
  from public.deposit_uses u
  join public.transactions ut on ut.id = u.transaction_id and ut.status = 'posted'
  group by u.deposit_id
) u on u.deposit_id = d.id
group by d.business_id, d.contact_id
having sum(d.amount_minor) - coalesce(sum(u.used_minor), 0) > 0;
revoke all on public.v_customer_deposits from anon, authenticated;
grant select on public.v_customer_deposits to authenticated;

-- ---------------------------------------------------------------------------
-- apply_customer_deposit: pay what a customer owes from what they paid ahead.
-- Internal. Returns what was used (0 when there is no deposit or no debt, which is the usual case).
-- ---------------------------------------------------------------------------
create or replace function public.apply_customer_deposit(p_business_id uuid, p_contact_id uuid)
returns bigint
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_available bigint;
  v_owed bigint;
  v_use bigint;
  v_left bigint;
  v_take bigint;
  v_tx uuid;
  v_date date;
  v_currency char(3);
  v_dep record;
  v_rec record;
begin
  -- The cheap exit first: nearly every customer has no deposit.
  if not exists (select 1 from public.customer_deposits
                 where business_id = p_business_id and contact_id = p_contact_id) then
    return 0;
  end if;

  -- Lock the customer's deposits and open debts, so two uses cannot spend the same money.
  perform d.id from public.customer_deposits d
  where d.business_id = p_business_id and d.contact_id = p_contact_id
  order by d.created_at, d.id for update;
  perform r.id from public.receivables r
  where r.business_id = p_business_id and r.contact_id = p_contact_id and r.status = 'open'
  order by r.created_at, r.id for update;

  select coalesce(deposit_minor, 0) into v_available
  from public.v_customer_deposits where business_id = p_business_id and contact_id = p_contact_id;
  v_available := coalesce(v_available, 0);

  select coalesce(sum(r.amount_minor - coalesce(a.allocated_minor, 0)), 0) into v_owed
  from public.receivables r
  left join (
    select receivable_id, sum(amount_minor) as allocated_minor
    from public.credit_allocations group by receivable_id
  ) a on a.receivable_id = r.id
  where r.business_id = p_business_id and r.contact_id = p_contact_id and r.status = 'open';

  v_use := least(v_available, v_owed);
  if v_use <= 0 then
    return 0;
  end if;

  select currency_code into v_currency from public.businesses where id = p_business_id;
  v_date := public.business_local_date(p_business_id, now());
  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code,
    contact_id, client_operation_id, created_by
  ) values (
    p_business_id, 'deposit_used', now(), v_date, v_use, v_currency,
    p_contact_id, gen_random_uuid(), auth.uid()
  ) returning id into v_tx;

  -- Oldest deposit first.
  v_left := v_use;
  for v_dep in
    select d.id, d.amount_minor - coalesce((
             select sum(u.amount_minor) from public.deposit_uses u
             join public.transactions ut on ut.id = u.transaction_id and ut.status = 'posted'
             where u.deposit_id = d.id), 0) as remaining
    from public.customer_deposits d
    join public.transactions dt on dt.id = d.transaction_id and dt.status = 'posted'
    where d.business_id = p_business_id and d.contact_id = p_contact_id
    order by d.created_at, d.id
  loop
    exit when v_left = 0;
    continue when v_dep.remaining <= 0;
    v_take := least(v_left, v_dep.remaining);
    insert into public.deposit_uses (business_id, deposit_id, transaction_id, amount_minor)
    values (p_business_id, v_dep.id, v_tx, v_take);
    v_left := v_left - v_take;
  end loop;

  -- Oldest debt first, the same order a payment uses.
  v_left := v_use;
  for v_rec in
    select r.id, r.amount_minor - coalesce((
             select sum(ca.amount_minor) from public.credit_allocations ca where ca.receivable_id = r.id), 0) as remaining
    from public.receivables r
    where r.business_id = p_business_id and r.contact_id = p_contact_id and r.status = 'open'
    order by r.created_at, r.id
  loop
    exit when v_left = 0;
    continue when v_rec.remaining <= 0;
    v_take := least(v_left, v_rec.remaining);
    insert into public.credit_allocations (business_id, receivable_id, transaction_id, amount_minor)
    values (p_business_id, v_rec.id, v_tx, v_take);
    if v_take = v_rec.remaining then
      update public.receivables set status = 'settled' where id = v_rec.id;
    end if;
    v_left := v_left - v_take;
  end loop;

  perform public.audit(p_business_id, 'deposit.used', 'transaction', v_tx,
    jsonb_build_object('amount_minor', v_use, 'contact_id', p_contact_id));
  return v_use;
end $$;
revoke all on function public.apply_customer_deposit(uuid, uuid) from public, anon, authenticated;

-- A new debt for a customer who has paid ahead is paid from their deposit at once. This is a
-- trigger so it happens the same way for a sale saved online, a sale sent later from a phone,
-- and anything else that creates a debt.
create or replace function public.use_deposit_for_new_debt() returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.status = 'open' then
    perform public.apply_customer_deposit(new.business_id, new.contact_id);
  end if;
  return null;
end $$;
revoke all on function public.use_deposit_for_new_debt() from public, anon, authenticated;
create trigger receivables_use_deposit after insert on public.receivables
  for each row execute function public.use_deposit_for_new_debt();

-- ---------------------------------------------------------------------------
-- rpc_record_deposit: a customer pays ahead.
-- Refused while the customer owes: money pays the debt first (rpc_record_collection), and only
-- what is above the debt is a deposit.
-- ---------------------------------------------------------------------------
create or replace function public.rpc_record_deposit(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_occurred_at timestamptz,
  p_contact_id uuid,
  p_amount_minor bigint,
  p_money_account_id uuid,
  p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_business public.businesses%rowtype;
  v_contact_business uuid;
  v_account_business uuid;
  v_account_active boolean;
  v_owed bigint;
  v_occurred timestamptz;
  v_date date;
  v_tx uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if p_contact_id is null or p_money_account_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_business from public.businesses where id = p_business_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  select business_id into v_contact_business from public.contacts where id = p_contact_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_contact_business <> p_business_id then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;

  select business_id, is_active into v_account_business, v_account_active
  from public.money_accounts where id = p_money_account_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_account_business <> p_business_id then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
  if not v_account_active then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  select coalesce(outstanding_minor, 0) into v_owed
  from public.v_customer_balances where business_id = p_business_id and contact_id = p_contact_id;
  if coalesce(v_owed, 0) > 0 then
    raise exception 'AZ_PAY_DEBT_FIRST' using errcode = '22023';
  end if;

  v_occurred := coalesce(p_occurred_at, now());
  v_date := public.business_local_date(p_business_id, v_occurred);

  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code,
    contact_id, note, client_operation_id, created_by
  ) values (
    p_business_id, 'deposit_received', v_occurred, v_date, p_amount_minor, v_business.currency_code,
    p_contact_id, nullif(btrim(p_note), ''), p_client_operation_id, auth.uid()
  ) returning id into v_tx;

  insert into public.money_movements (
    business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date
  ) values (
    p_business_id, v_tx, p_money_account_id, p_amount_minor, v_occurred, v_date
  );

  insert into public.customer_deposits (business_id, contact_id, amount_minor, currency_code, transaction_id, created_by)
  values (p_business_id, p_contact_id, p_amount_minor, v_business.currency_code, v_tx, auth.uid());

  perform public.audit(p_business_id, 'deposit.received', 'transaction', v_tx,
    jsonb_build_object('amount_minor', p_amount_minor, 'contact_id', p_contact_id));

  v_result := jsonb_build_object(
    'transaction_id', v_tx,
    'business_date', v_date,
    'amount_minor', p_amount_minor,
    'contact_id', p_contact_id,
    'deposit_minor', coalesce((select deposit_minor from public.v_customer_deposits
                               where business_id = p_business_id and contact_id = p_contact_id), 0)
  );
  return public.sync_record(p_business_id, p_client_operation_id, 'deposit', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_record_deposit(uuid, uuid, timestamptz, uuid, bigint, uuid, text) from public, anon;
grant execute on function public.rpc_record_deposit(uuid, uuid, timestamptz, uuid, bigint, uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- rpc_use_deposit: pay what the customer owes from their deposit, by hand.
-- Needed only after a "Paid from deposit" entry was undone; a new debt uses the deposit by itself.
-- ---------------------------------------------------------------------------
create or replace function public.rpc_use_deposit(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_contact_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_contact_business uuid;
  v_used bigint;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null or p_contact_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select business_id into v_contact_business from public.contacts where id = p_contact_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_contact_business <> p_business_id then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;

  v_used := public.apply_customer_deposit(p_business_id, p_contact_id);
  if v_used = 0 then
    raise exception 'AZ_NOTHING_TO_USE' using errcode = '22023';
  end if;
  return public.sync_record(p_business_id, p_client_operation_id, 'deposit_use',
    jsonb_build_object('used_minor', v_used, 'contact_id', p_contact_id));
end $$;
revoke all on function public.rpc_use_deposit(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_use_deposit(uuid, uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Two entries cannot be undone while a deposit still leans on them:
--   a deposit that has been used, and a sale whose debt was paid from a deposit.
-- Undo the "Paid from deposit" entry first; then these can be undone.
-- ---------------------------------------------------------------------------
create or replace function public.guard_deposit_reversal() returns trigger
language plpgsql set search_path = public, pg_temp as $$
begin
  if new.status = 'reversed' and old.status = 'posted' then
    if old.kind = 'deposit_received' and exists (
      select 1 from public.customer_deposits d
      join public.deposit_uses u on u.deposit_id = d.id
      join public.transactions ut on ut.id = u.transaction_id and ut.status = 'posted'
      where d.transaction_id = old.id
    ) then
      raise exception 'AZ_DEPOSIT_USED' using errcode = '22023';
    end if;
    if old.kind = 'sale' and exists (
      select 1 from public.receivables r
      join public.credit_allocations ca on ca.receivable_id = r.id
      join public.transactions ut on ut.id = ca.transaction_id and ut.status = 'posted' and ut.kind = 'deposit_used'
      where r.transaction_id = old.id
    ) then
      raise exception 'AZ_DEPOSIT_USED' using errcode = '22023';
    end if;
  end if;
  return new;
end $$;
create trigger transactions_guard_deposit_reversal before update of status on public.transactions
  for each row execute function public.guard_deposit_reversal();

-- ---------------------------------------------------------------------------
-- Undoing a payment (or a "Paid from deposit" entry) puts the debt back.
-- The live function is extended in place, so whatever later migrations added to it stays.
-- ---------------------------------------------------------------------------
do $$
declare
  v_def text;
  v_old text := 'update public.transactions
  set status = ''reversed'', reversed_by_transaction_id = v_new
  where id = v_tx.id;';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_reverse_transaction';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'deposits: the reversal function has no status update to extend';
  end if;
  if position('reopen what this entry paid' in v_def) = 0 then
    execute replace(v_def, v_old, '-- reopen what this entry paid: the same amounts, taken back, against the same debts
  for v_rec in
    select ca.receivable_id, sum(ca.amount_minor) as paid
    from public.credit_allocations ca
    where ca.transaction_id = v_tx.id
    group by ca.receivable_id
    having sum(ca.amount_minor) > 0
  loop
    insert into public.credit_allocations (business_id, receivable_id, transaction_id, amount_minor)
    values (p_business_id, v_rec.receivable_id, v_new, -v_rec.paid);
    update public.receivables set status = ''open'' where id = v_rec.receivable_id and status = ''settled'';
  end loop;

  ' || v_old);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Money received counts a deposit (it is cash from a customer), on Home and in the report.
-- Home also learns what customers have paid ahead in total.
-- ---------------------------------------------------------------------------
do $$
declare
  v_fn record;
  v_old text := 't.kind in (''sale'', ''collection'')';
  v_new text := 't.kind in (''sale'', ''collection'', ''deposit_received'')';
  v_def text;
  v_count integer := 0;
begin
  for v_fn in
    select p.oid, p.proname from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.proname in ('rpc_get_dashboard_summary', 'rpc_report_money_received')
  loop
    v_def := replace(pg_get_functiondef(v_fn.oid), E'\r', '');
    if position(v_old in v_def) > 0 then
      execute replace(v_def, v_old, v_new);
      v_count := v_count + 1;
    elsif position(v_new in v_def) = 0 then
      raise exception 'deposits: % does not count money received the expected way', v_fn.proname;
    end if;
  end loop;
end $$;

do $$
declare
  v_def text;
  v_old text := '''accounts'', v_accounts';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_dashboard_summary';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'deposits: the dashboard summary has no accounts key to extend';
  end if;
  if position('customer_deposits_minor' in v_def) = 0 then
    execute replace(v_def, v_old, v_old || ',
    ''customer_deposits_minor'', (
      select coalesce(sum(deposit_minor), 0) from public.v_customer_deposits where business_id = p_business_id
    )');
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- The customer's statement shows a deposit as money paid. A balance below zero means the
-- customer has paid ahead by that much.
-- ---------------------------------------------------------------------------
do $$
declare
  v_def text;
  v_old text := 'and t.kind = ''collection'' and t.status = ''posted''';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_customer_statement';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'deposits: the customer statement has no payment lines to extend';
  end if;
  if position('deposit_received' in v_def) = 0 then
    execute replace(v_def, v_old, v_old || '
    union all
    select t.business_date, ''deposit'',
           coalesce(t.note, ''''),
           0::bigint, t.amount_minor,
           t.created_at, t.id
    from public.transactions t
    where t.business_id = p_business_id and t.contact_id = p_contact_id
      and t.kind = ''deposit_received'' and t.status = ''posted''');
  end if;
end $$;
