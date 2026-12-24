begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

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

-- Supplier debts.
select tests.create_user('zsd-owner@example.test') as uid \gset
select tests.create_user('zsd-other@example.test') as other \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsd Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select id as rent from public.categories where business_id = :'biz' and name = 'Rent' \gset
select jsonb_build_object('occurred_at', now(), 'amount_minor', 10000, 'paid_minor', 3000, 'money_account_id', :'cash',
  'category_id', :'rent', 'supplier_name', 'Mensah Traders', 'description', 'Rent') as buy \gset
select public.rpc_record_spend_on_credit('77777777-0000-0000-0000-000000000001', :'biz', 'expense', :'buy'::jsonb) ->> 'transaction_id' as bought \gset
select public.rpc_record_spend_on_credit('77777777-0000-0000-0000-000000000001', :'biz', 'expense', :'buy'::jsonb);
select id as mensah from public.contacts where business_id = :'biz' and name = 'Mensah Traders' \gset
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), (-3000)::bigint, 'only the part paid leaves the account');
select is((select sum(outstanding_minor)::bigint from public.v_payables where business_id = :'biz'), 7000::bigint, 'the rest is owed, once');
select is(public.rpc_report_expenses(:'biz', '2020-01-01', '2030-01-01', '{}'::jsonb) ->> 'total_minor', '10000', 'the whole purchase is spending on the day bought');
select is(public.rpc_get_dashboard_summary(:'biz') ->> 'suppliers_owed_minor', '7000', 'Home knows what is owed');
select public.rpc_pay_supplier('77777777-0000-0000-0000-000000000002', :'biz', now(), :'mensah', 2000, :'cash') ->> 'transaction_id' as pay \gset
select public.rpc_pay_supplier('77777777-0000-0000-0000-000000000002', :'biz', now(), :'mensah', 2000, :'cash');
select is((select sum(outstanding_minor)::bigint from public.v_payables where business_id = :'biz'), 5000::bigint, 'a payment lowers the debt, once');
select is(public.rpc_report_expenses(:'biz', '2020-01-01', '2030-01-01', '{}'::jsonb) ->> 'total_minor', '10000', 'paying is not spending again');
select throws_like(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', '{}'::jsonb)$$, :'biz', :'bought'), '%AZ_CREDIT_PURCHASE%', 'a credit purchase is not edited');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'pay', 'Mistake');
select is((select sum(outstanding_minor)::bigint from public.v_payables where business_id = :'biz'), 7000::bigint, 'undoing a payment puts the debt back');
select is(jsonb_array_length(public.rpc_get_supplier(:'biz', :'mensah') -> 'lines'), 1, 'the history shows what still stands');
-- Paying ahead: owed 7000, paid 9000, so 2000 is held.
select public.rpc_pay_supplier(gen_random_uuid(), :'biz', now(), :'mensah', 9000, :'cash') ->> 'transaction_id' as big \gset
select is(public.rpc_get_supplier(:'biz', :'mensah') ->> 'ahead_minor', '2000', 'what is paid over the debt is held');
select public.rpc_record_spend_on_credit(gen_random_uuid(), :'biz', 'expense', jsonb_build_object('occurred_at', now(),
  'amount_minor', 5000, 'money_account_id', :'cash', 'category_id', :'rent', 'supplier_id', :'mensah', 'description', 'Rent 2')) ->> 'transaction_id' as next \gset
select is((select sum(outstanding_minor)::bigint from public.v_payables where business_id = :'biz'), 3000::bigint, 'held money pays the next purchase');
select is(public.rpc_get_supplier(:'biz', :'mensah') ->> 'ahead_minor', '0', 'and is used up');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'bought', 'Wrong');
select is((select sum(outstanding_minor)::bigint from public.v_payables where business_id = :'biz'), 0::bigint, 'an undone purchase frees its payments for the other debt');
select is(public.rpc_get_supplier(:'biz', :'mensah') ->> 'ahead_minor', '4000', 'and the rest is held');
select public.rpc_pay_supplier('77777777-0000-0000-0000-000000000009', :'biz', now(), null, 1500, :'cash', null, 'New Supplier');
select public.rpc_pay_supplier('77777777-0000-0000-0000-000000000009', :'biz', now(), null, 1500, :'cash', null, 'New Supplier');
select is(public.rpc_list_suppliers(:'biz') ->> 'ahead_minor', '5500', 'a new supplier can be paid ahead, once');
select tests.authenticate(:'other');
select is((select count(*) from public.payables), 0::bigint, 'another shop sees no debts');
select throws_like(format($$select public.rpc_list_suppliers(%L)$$, :'biz'), '%AZ_FORBIDDEN%', 'or suppliers');

select * from finish();
rollback;
