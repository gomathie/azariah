begin;
create extension if not exists pgtap with schema extensions;
select plan(42);

create schema if not exists tests;
grant usage on schema tests to anon, authenticated;
create or replace function tests.create_user(p_email text) returns uuid language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values (v_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', p_email,
          crypt('password123', gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{}', now(), now());
  return v_id;
end $$;
create or replace function tests.authenticate(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_uid::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create or replace function tests.clear_auth() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
end $$;
grant execute on all functions in schema tests to anon, authenticated;

-- fixtures -------------------------------------------------------------------
select tests.create_user('loan-owner@example.test') as uid \gset
select tests.create_user('loan-staff@example.test') as uid_staff \gset
select tests.create_user('loan-other@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Loan Test Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select public.rpc_invite_member(gen_random_uuid(), :'biz', 'loan-staff@example.test', 'staff');
select tests.clear_auth();

select tests.authenticate(:'uid_other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Loan Other Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_other \gset
select id as cash_other from public.money_accounts where business_id = :'biz_other' and type = 'cash' \gset
select tests.clear_auth();

-- tables_are_closed ----------------------------------------------------------
select is((select relrowsecurity from pg_class where oid = 'public.loans'::regclass), true, 'loans has row security');
select is((select relrowsecurity from pg_class where oid = 'public.loan_repayments'::regclass), true, 'loan_repayments has row security');
select is(has_table_privilege('authenticated', 'public.loans', 'insert'), false, 'nobody inserts a loan directly');
select is(has_table_privilege('authenticated', 'public.loan_repayments', 'insert'), false, 'nobody inserts a payment directly');
select is(has_table_privilege('anon', 'public.loans', 'select'), false, 'a signed-out visitor cannot read loans');

select tests.authenticate(:'uid');

-- loan_moves_money_not_sales --------------------------------------------------
select public.rpc_record_loan('aaaaaaaa-1111-0000-0000-000000000001', :'biz', now(), 100000, :'cash', '  Kofi Boateng  ', 'For new stock') as loan_a \gset
select (:'loan_a'::jsonb ->> 'loan_id') as loan \gset
select (:'loan_a'::jsonb ->> 'transaction_id') as loan_tx \gset
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 100000::bigint, 'the borrowed money is in cash');
select is((select kind::text from public.transactions where id = :'loan_tx'), 'loan_received', 'the entry is a loan, not a sale');
select is((select lender_name from public.loans where id = :'loan'), 'Kofi Boateng', 'the lender''s name is trimmed');
select public.rpc_get_dashboard_summary(:'biz', null, null) as dash_1 \gset
select is((:'dash_1'::jsonb ->> 'sales_minor')::bigint, 0::bigint, 'a loan is not a sale');
select is((:'dash_1'::jsonb ->> 'operating_expenses_minor')::bigint, 0::bigint, 'a loan is not spending');
select is((:'dash_1'::jsonb ->> 'loans_owed_minor')::bigint, 100000::bigint, 'Home knows what is owed on loans');

-- replay: the same loan sent twice is one loan
select public.rpc_record_loan('aaaaaaaa-1111-0000-0000-000000000001', :'biz', now(), 100000, :'cash', 'Kofi Boateng', null) as loan_a_again \gset
select is((:'loan_a_again'::jsonb ->> 'loan_id'), :'loan', 'a loan sent twice is recorded once');
select is((select count(*) from public.loans where business_id = :'biz'), 1::bigint, 'one loan row after the replay');

-- old_loan_moves_no_money ------------------------------------------------------
select public.rpc_record_loan('aaaaaaaa-1111-0000-0000-000000000002', :'biz', now(), 40000, null, 'Susu group', null) as loan_b \gset
select (:'loan_b'::jsonb ->> 'loan_id') as loan_old \gset
select is((select count(*) from public.money_movements where transaction_id = (:'loan_b'::jsonb ->> 'transaction_id')::uuid), 0::bigint, 'a loan received earlier moves no money');
select is((select outstanding_minor from public.v_loan_balances where loan_id = :'loan_old'), 40000::bigint, 'the earlier loan is still owed in full');
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 100000::bigint, 'cash did not change for the earlier loan');

-- repay_reduces_loan -----------------------------------------------------------
select public.rpc_record_loan_repayment('aaaaaaaa-2222-0000-0000-000000000001', :'biz', :'loan', now(), 30000, 5000, :'cash', null) as pay_1 \gset
select (:'pay_1'::jsonb ->> 'transaction_id') as pay_tx \gset
select is((:'pay_1'::jsonb ->> 'principal_minor')::bigint, 25000::bigint, '25,000 comes off the loan');
select is((:'pay_1'::jsonb ->> 'outstanding_minor')::bigint, 75000::bigint, '75,000 is still to pay');
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 70000::bigint, 'all 30,000 left cash');
select is((select count(*) from public.transactions t join public.categories c on c.id = t.category_id
           where t.business_id = :'biz' and t.kind = 'expense' and c.name = 'Loan interest' and t.amount_minor = 5000),
          1::bigint, 'the interest is one expense under Loan interest');
select public.rpc_get_dashboard_summary(:'biz', null, null) as dash_2 \gset
select is((:'dash_2'::jsonb ->> 'operating_expenses_minor')::bigint, 5000::bigint, 'only the interest counts as spending');
select is((:'dash_2'::jsonb ->> 'sales_minor')::bigint, 0::bigint, 'sales still unchanged');

-- repay_replays_once -----------------------------------------------------------
select public.rpc_record_loan_repayment('aaaaaaaa-2222-0000-0000-000000000001', :'biz', :'loan', now(), 30000, 5000, :'cash', null) as pay_1_again \gset
select is((:'pay_1_again'::jsonb ->> 'transaction_id'), :'pay_tx', 'a payment sent twice returns the first result');
select is((select count(*) from public.loan_repayments where loan_id = :'loan'), 1::bigint, 'one payment after the replay');
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'expense'), 1::bigint, 'one interest expense after the replay');

-- interest_only_payment --------------------------------------------------------
select public.rpc_record_loan_repayment('aaaaaaaa-2222-0000-0000-000000000002', :'biz', :'loan', now(), 2000, 2000, :'cash', null) as pay_2 \gset
select is((:'pay_2'::jsonb -> 'transaction_id'), 'null'::jsonb, 'a payment of only interest makes no loan payment entry');
select is((select outstanding_minor from public.v_loan_balances where loan_id = :'loan'), 75000::bigint, 'interest alone leaves the loan unchanged');

-- interest_cannot_exceed_payment, cannot_overpay --------------------------------
select throws_like(format($$select public.rpc_record_loan_repayment(gen_random_uuid(), %L, %L, now(), 2000, 3000, %L, null)$$, :'biz', :'loan', :'cash'),
  '%AZ_INVALID_AMOUNT%', 'interest cannot be more than the payment');
select throws_like(format($$select public.rpc_record_loan_repayment(gen_random_uuid(), %L, %L, now(), 75001, 0, %L, null)$$, :'biz', :'loan', :'cash'),
  '%AZ_EXCEEDS_LOAN%', 'cannot pay back more than is owed');
select throws_like(format($$select public.rpc_record_loan(gen_random_uuid(), %L, now(), 0, %L, 'Kofi', null)$$, :'biz', :'cash'),
  '%AZ_INVALID_AMOUNT%', 'a loan of nothing is refused');
select throws_like(format($$select public.rpc_record_loan(gen_random_uuid(), %L, now(), 500, %L, '   ', null)$$, :'biz', :'cash'),
  '%AZ_INVALID_INPUT%', 'a loan needs the lender''s name');

-- loan_with_payments_cannot_be_undone, undo_payment_restores_loan ---------------
select throws_like(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'mistake')$$, :'biz', :'loan_tx'),
  '%AZ_LOAN_HAS_REPAYMENTS%', 'a loan with payments cannot be undone');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'pay_tx', 'wrong amount');
select is((select outstanding_minor from public.v_loan_balances where loan_id = :'loan'), 100000::bigint, 'undoing a payment puts it back on the loan');
select is((public.rpc_get_loan(:'biz', :'loan') -> 'payments' -> 0 ->> 'status'), 'reversed', 'the undone payment is still listed, marked');
select lives_ok(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'never borrowed')$$, :'biz', :'loan_tx'),
  'with no payments left the loan can be undone');
select is((select count(*) from public.v_loan_balances where loan_id = :'loan'), 0::bigint, 'an undone loan leaves the list');
select is((public.rpc_list_loans(:'biz') ->> 'total_outstanding_minor')::bigint, 40000::bigint, 'the total counts only loans that stand');
select tests.clear_auth();

-- staff_cannot_record ----------------------------------------------------------
select tests.authenticate(:'uid_staff');
select throws_like(format($$select public.rpc_record_loan(gen_random_uuid(), %L, now(), 500, %L, 'Kofi', null)$$, :'biz', :'cash'),
  '%AZ_FORBIDDEN%', 'staff cannot record a loan');
select throws_like(format($$select public.rpc_record_loan_repayment(gen_random_uuid(), %L, %L, now(), 500, 0, %L, null)$$, :'biz', :'loan_old', :'cash'),
  '%AZ_FORBIDDEN%', 'staff cannot record a payment back');
select tests.clear_auth();

-- other_shop_loan_refused -------------------------------------------------------
select tests.authenticate(:'uid_other');
select throws_like(format($$select public.rpc_record_loan_repayment(gen_random_uuid(), %L, %L, now(), 500, 0, %L, null)$$, :'biz_other', :'loan_old', :'cash_other'),
  '%AZ_FORBIDDEN%', 'another shop cannot pay into this shop''s loan');
select throws_like(format($$select public.rpc_get_loan(%L, %L)$$, :'biz', :'loan_old'),
  '%AZ_FORBIDDEN%', 'another shop cannot read this shop''s loan');
select is((select count(*) from public.loans where business_id = :'biz'), 0::bigint, 'row security hides this shop''s loans from another shop');
select tests.clear_auth();

select * from finish();
rollback;
