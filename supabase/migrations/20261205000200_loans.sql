-- Loans: money the shop borrowed and is paying back (ADR-012).
-- A loan is not a sale and paying it back is not spending. Only the interest or charges paid
-- on it are spending, and those are saved as an ordinary expense so every report counts them.
-- What is still owed is worked out from the rows (ADR-003); no balance is stored.

-- ---------------------------------------------------------------------------
-- tables
-- ---------------------------------------------------------------------------
create table public.loans (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  lender_name text not null check (length(btrim(lender_name)) between 1 and 120),
  principal_minor bigint not null check (principal_minor > 0),
  currency_code char(3) not null,
  taken_on date not null,
  note text check (note is null or length(note) <= 1000),
  -- The "Loan received" entry in the daybook. Undoing that entry removes the loan from every list.
  transaction_id uuid not null unique references public.transactions (id) on delete cascade,
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now()
);
create index loans_business_idx on public.loans (business_id, taken_on desc, created_at desc);

create table public.loan_repayments (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  loan_id uuid not null references public.loans (id) on delete cascade,
  -- The "Loan paid back" entry. A payment whose entry is undone no longer counts.
  transaction_id uuid not null unique references public.transactions (id) on delete cascade,
  principal_minor bigint not null check (principal_minor > 0),
  created_at timestamptz not null default now()
);
create index loan_repayments_loan_idx on public.loan_repayments (loan_id);
create index loan_repayments_business_idx on public.loan_repayments (business_id);

alter table public.loans enable row level security;
alter table public.loan_repayments enable row level security;
revoke all on public.loans, public.loan_repayments from anon, authenticated;
-- Read only. Every write goes through the functions below (ADR-002).
grant select on public.loans, public.loan_repayments to authenticated;
create policy loans_select_member on public.loans
  for select to authenticated using (public.is_member(business_id));
create policy loan_repayments_select_member on public.loan_repayments
  for select to authenticated using (public.is_member(business_id));

create or replace function public.clean_loans() returns trigger
language plpgsql set search_path = public, pg_temp as $$
begin
  new.lender_name := public.clean_text(new.lender_name);
  new.note := public.clean_text(new.note);
  return new;
end $$;
create trigger loans_clean_text before insert or update of lender_name, note on public.loans
  for each row execute function public.clean_loans();

-- One row per loan that still stands, with what was paid back and what is left.
create view public.v_loan_balances with (security_invoker = true) as
select
  l.business_id,
  l.id as loan_id,
  l.lender_name,
  l.principal_minor,
  l.currency_code,
  l.taken_on,
  l.note,
  l.transaction_id,
  l.created_at,
  coalesce(p.repaid_minor, 0)::bigint as repaid_minor,
  (l.principal_minor - coalesce(p.repaid_minor, 0))::bigint as outstanding_minor
from public.loans l
join public.transactions lt on lt.id = l.transaction_id and lt.status = 'posted'
left join (
  select r.loan_id, sum(r.principal_minor) as repaid_minor
  from public.loan_repayments r
  join public.transactions rt on rt.id = r.transaction_id and rt.status = 'posted'
  group by r.loan_id
) p on p.loan_id = l.id;
revoke all on public.v_loan_balances from anon, authenticated;
grant select on public.v_loan_balances to authenticated;

-- ---------------------------------------------------------------------------
-- A loan that has payments against it cannot be undone until the payments are.
-- Otherwise the payments would point at a loan that no longer exists in any list.
-- ---------------------------------------------------------------------------
create or replace function public.guard_loan_reversal() returns trigger
language plpgsql set search_path = public, pg_temp as $$
begin
  if new.status = 'reversed' and old.status = 'posted' and old.kind = 'loan_received' then
    if exists (
      select 1
      from public.loans l
      join public.loan_repayments r on r.loan_id = l.id
      join public.transactions rt on rt.id = r.transaction_id and rt.status = 'posted'
      where l.transaction_id = old.id
    ) then
      raise exception 'AZ_LOAN_HAS_REPAYMENTS' using errcode = '22023';
    end if;
  end if;
  return new;
end $$;
create trigger transactions_guard_loan_reversal before update of status on public.transactions
  for each row execute function public.guard_loan_reversal();

-- ---------------------------------------------------------------------------
-- rpc_record_loan: the shop borrowed money
-- p_money_account_id null means the money was received before the shop used Azaria:
-- the loan is recorded, no account balance changes.
-- ---------------------------------------------------------------------------
create or replace function public.rpc_record_loan(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_money_account_id uuid,
  p_lender_name text,
  p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_business public.businesses%rowtype;
  v_account_business uuid;
  v_account_active boolean;
  v_lender text := btrim(coalesce(public.clean_text(p_lender_name), ''));
  v_occurred timestamptz;
  v_date date;
  v_tx uuid;
  v_loan uuid;
  v_result jsonb;
begin
  -- Borrowing is a decision about the shop's money: owner and manager only.
  perform public.assert_member(p_business_id, '{owner,manager}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if length(v_lender) < 1 or length(v_lender) > 120 or length(coalesce(p_note, '')) > 1000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_business from public.businesses where id = p_business_id;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  if p_money_account_id is not null then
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
  end if;

  v_occurred := coalesce(p_occurred_at, now());
  v_date := public.business_local_date(p_business_id, v_occurred);

  insert into public.transactions (
    business_id, kind, occurred_at, business_date, amount_minor, currency_code,
    description, note, client_operation_id, created_by
  ) values (
    p_business_id, 'loan_received', v_occurred, v_date, p_amount_minor, v_business.currency_code,
    v_lender, nullif(btrim(p_note), ''), p_client_operation_id, auth.uid()
  ) returning id into v_tx;

  if p_money_account_id is not null then
    insert into public.money_movements (
      business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date
    ) values (p_business_id, v_tx, p_money_account_id, p_amount_minor, v_occurred, v_date);
  end if;

  insert into public.loans (
    business_id, lender_name, principal_minor, currency_code, taken_on, note, transaction_id, created_by
  ) values (
    p_business_id, v_lender, p_amount_minor, v_business.currency_code, v_date,
    nullif(btrim(p_note), ''), v_tx, auth.uid()
  ) returning id into v_loan;

  perform public.audit(p_business_id, 'loan.recorded', 'loan', v_loan,
    jsonb_build_object('amount_minor', p_amount_minor, 'money_account_id', p_money_account_id));

  v_result := jsonb_build_object(
    'loan_id', v_loan,
    'transaction_id', v_tx,
    'business_date', v_date,
    'amount_minor', p_amount_minor
  );
  return public.sync_record(p_business_id, p_client_operation_id, 'loan', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_record_loan(uuid, uuid, timestamptz, bigint, uuid, text, text) from public, anon;
grant execute on function public.rpc_record_loan(uuid, uuid, timestamptz, bigint, uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- rpc_record_loan_repayment: the shop paid money back
-- p_amount_minor is all the money that left the account. p_interest_minor is the part of it
-- that was interest or charges. The rest comes off the loan.
-- ---------------------------------------------------------------------------
create or replace function public.rpc_record_loan_repayment(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_loan_id uuid,
  p_occurred_at timestamptz,
  p_amount_minor bigint,
  p_interest_minor bigint,
  p_money_account_id uuid,
  p_note text default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_loan public.loans%rowtype;
  v_account_business uuid;
  v_account_active boolean;
  v_interest bigint := coalesce(p_interest_minor, 0);
  v_principal bigint;
  v_outstanding bigint;
  v_occurred timestamptz;
  v_date date;
  v_tx uuid;
  v_interest_tx uuid;
  v_interest_op uuid;
  v_category uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_amount_minor is null or p_amount_minor <= 0
     or v_interest < 0 or v_interest > p_amount_minor then
    raise exception 'AZ_INVALID_AMOUNT' using errcode = '22023';
  end if;
  if p_loan_id is null or p_money_account_id is null or length(coalesce(p_note, '')) > 1000 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  -- Lock the loan so two payments sent together cannot both fit under what is owed.
  select * into v_loan from public.loans where id = p_loan_id for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_loan.business_id <> p_business_id then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;

  select outstanding_minor into v_outstanding from public.v_loan_balances where loan_id = p_loan_id;
  if not found then
    -- The loan's own entry was undone.
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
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

  v_principal := p_amount_minor - v_interest;
  if v_principal > v_outstanding then
    raise exception 'AZ_EXCEEDS_LOAN' using errcode = '22023';
  end if;

  v_occurred := coalesce(p_occurred_at, now());
  v_date := public.business_local_date(p_business_id, v_occurred);

  if v_principal > 0 then
    insert into public.transactions (
      business_id, kind, occurred_at, business_date, amount_minor, currency_code,
      description, note, client_operation_id, created_by
    ) values (
      p_business_id, 'loan_repayment', v_occurred, v_date, v_principal, v_loan.currency_code,
      v_loan.lender_name, nullif(btrim(p_note), ''), p_client_operation_id, auth.uid()
    ) returning id into v_tx;

    insert into public.money_movements (
      business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date
    ) values (p_business_id, v_tx, p_money_account_id, -v_principal, v_occurred, v_date);

    insert into public.loan_repayments (business_id, loan_id, transaction_id, principal_minor)
    values (p_business_id, p_loan_id, v_tx, v_principal);
  end if;

  if v_interest > 0 then
    -- Interest is a real cost, so it is an ordinary expense. The category is made the first time.
    insert into public.categories (business_id, kind, name)
    values (p_business_id, 'operating_expense', 'Loan interest')
    on conflict (business_id, kind, name) do update set is_active = true
    returning id into v_category;

    -- Each entry needs its own operation id. When a payment entry took the caller's id,
    -- the interest entry gets one derived from it, so a replay finds the same pair.
    v_interest_op := case
      when v_tx is null then p_client_operation_id
      else md5(p_client_operation_id::text || ':interest')::uuid
    end;

    insert into public.transactions (
      business_id, kind, occurred_at, business_date, amount_minor, currency_code,
      category_id, description, note, client_operation_id, created_by
    ) values (
      p_business_id, 'expense', v_occurred, v_date, v_interest, v_loan.currency_code,
      v_category, left('Interest: ' || v_loan.lender_name, 240), nullif(btrim(p_note), ''),
      v_interest_op, auth.uid()
    ) returning id into v_interest_tx;

    insert into public.money_movements (
      business_id, transaction_id, money_account_id, amount_minor, occurred_at, business_date
    ) values (p_business_id, v_interest_tx, p_money_account_id, -v_interest, v_occurred, v_date);
  end if;

  perform public.audit(p_business_id, 'loan.repaid', 'loan', p_loan_id,
    jsonb_build_object('principal_minor', v_principal, 'interest_minor', v_interest,
                       'money_account_id', p_money_account_id));

  v_result := jsonb_build_object(
    'loan_id', p_loan_id,
    'transaction_id', v_tx,
    'interest_transaction_id', v_interest_tx,
    'principal_minor', v_principal,
    'interest_minor', v_interest,
    'outstanding_minor', v_outstanding - v_principal,
    'business_date', v_date
  );
  return public.sync_record(p_business_id, p_client_operation_id, 'loan_repayment', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_record_loan_repayment(uuid, uuid, uuid, timestamptz, bigint, bigint, uuid, text) from public, anon;
grant execute on function public.rpc_record_loan_repayment(uuid, uuid, uuid, timestamptz, bigint, bigint, uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- reads
-- ---------------------------------------------------------------------------
create or replace function public.rpc_list_loans(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return jsonb_build_object(
    'total_outstanding_minor', (
      select coalesce(sum(outstanding_minor), 0) from public.v_loan_balances where business_id = p_business_id
    ),
    'loans', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', loan_id,
        'lender_name', lender_name,
        'principal_minor', principal_minor,
        'repaid_minor', repaid_minor,
        'outstanding_minor', outstanding_minor,
        'taken_on', taken_on,
        'note', note
      ) order by (outstanding_minor = 0), taken_on desc, created_at desc), '[]'::jsonb)
      from public.v_loan_balances where business_id = p_business_id
    )
  );
end $$;
revoke all on function public.rpc_list_loans(uuid) from public, anon;
grant execute on function public.rpc_list_loans(uuid) to authenticated;

create or replace function public.rpc_get_loan(p_business_id uuid, p_loan_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_loan jsonb;
begin
  perform public.assert_member(p_business_id);
  select jsonb_build_object(
    'id', loan_id,
    'lender_name', lender_name,
    'principal_minor', principal_minor,
    'repaid_minor', repaid_minor,
    'outstanding_minor', outstanding_minor,
    'taken_on', taken_on,
    'note', note,
    'transaction_id', transaction_id
  ) into v_loan
  from public.v_loan_balances
  where business_id = p_business_id and loan_id = p_loan_id;
  if v_loan is null then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  return v_loan || jsonb_build_object('payments', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'transaction_id', t.id,
      'business_date', t.business_date,
      'principal_minor', r.principal_minor,
      'status', t.status
    ) order by t.business_date desc, t.created_at desc), '[]'::jsonb)
    from public.loan_repayments r
    join public.transactions t on t.id = r.transaction_id
    where r.loan_id = p_loan_id and r.business_id = p_business_id
  ));
end $$;
revoke all on function public.rpc_get_loan(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_loan(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Home: what the shop still owes on loans, next to what customers owe the shop.
-- The live function is extended in place, so whatever later migrations added to it stays.
-- ---------------------------------------------------------------------------
do $$
declare
  v_def text;
  v_old text := '''accounts'', v_accounts';
begin
  select pg_get_functiondef(p.oid) into v_def
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_get_dashboard_summary';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'loans: the dashboard summary has no accounts key to extend';
  end if;
  if position('loans_owed_minor' in v_def) = 0 then
    execute replace(v_def, v_old, v_old || ',
    ''loans_owed_minor'', (
      select coalesce(sum(outstanding_minor), 0) from public.v_loan_balances where business_id = p_business_id
    )');
  end if;
end $$;
