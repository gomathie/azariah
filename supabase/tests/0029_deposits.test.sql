begin;
create extension if not exists pgtap with schema extensions;
select plan(41);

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

select tests.create_user('zqd-owner@example.test') as uid \gset
select tests.create_user('zqd-other@example.test') as uid_other \gset

select tests.authenticate(:'uid_other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqd Other Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_other \gset
insert into public.contacts (business_id, name) values (:'biz_other', 'Stranger') returning id as stranger \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqd Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset
insert into public.contacts (business_id, name) values (:'biz', 'Abena') returning id as abena \gset
insert into public.contacts (business_id, name) values (:'biz', 'Esi') returning id as esi \gset

-- 1. A deposit: money in, nothing owed, kept for the customer ------------------------------------------
select public.rpc_record_deposit('55555555-0000-0000-0000-000000000001', :'biz', now(), :'kofi', 5000, :'cash', 'For next week') as dep1 \gset
select is(((:'dep1')::jsonb ->> 'deposit_minor')::bigint, 5000::bigint, 'deposit_kept: the answer says what the customer has paid ahead');
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 5000::bigint, 'deposit_kept: cash +50');
select is((select deposit_minor from public.v_customer_deposits where contact_id = :'kofi'), 5000::bigint, 'deposit_kept: Kofi has 50 paid ahead');
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'sale'), 0::bigint, 'deposit_kept: a deposit is not a sale');
select is(public.rpc_record_deposit('55555555-0000-0000-0000-000000000001', :'biz', now(), :'kofi', 1, :'cash', 'again'), (:'dep1')::jsonb, 'deposit_replay: the same answer');
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'deposit_received'), 1::bigint, 'deposit_replay: saved once');
select is((public.rpc_get_dashboard_summary(:'biz', current_date - 1, current_date + 1) ->> 'customer_deposits_minor')::bigint, 5000::bigint, 'Home knows what customers have paid ahead');
select is((public.rpc_get_dashboard_summary(:'biz', current_date - 1, current_date + 1) ->> 'sales_minor')::bigint, 0::bigint, 'Home counts no sale for a deposit');
select is((public.rpc_get_customer_statement(:'biz', :'kofi') -> -1 ->> 'balance_minor')::bigint, -5000::bigint, 'statement: a balance below zero is money paid ahead');
select is(public.rpc_get_customer_statement(:'biz', :'kofi') -> -1 ->> 'kind', 'deposit', 'statement: the deposit is a line');

select throws_like(format($$select public.rpc_record_deposit(gen_random_uuid(), %L, now(), %L, 0, %L, null)$$, :'biz', :'kofi', :'cash'), '%AZ_INVALID_AMOUNT%', 'a deposit of nothing is refused');
select throws_like(format($$select public.rpc_record_deposit(gen_random_uuid(), %L, now(), %L, 100, %L, null)$$, :'biz', :'stranger', :'cash'), '%AZ_%', 'another shop''s customer is refused');

-- 2. A new debt is paid from the deposit at once ----------------------------------------------------------
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 3000, 0, null, :'kofi', null, 'Rice', null) ->> 'transaction_id') as sale1 \gset
select is((select count(*) from public.v_customer_balances where contact_id = :'kofi' and outstanding_minor > 0), 0::bigint, 'auto_use: Kofi owes nothing for a 30 sale');
select is((select deposit_minor from public.v_customer_deposits where contact_id = :'kofi'), 2000::bigint, 'auto_use: 20 of the deposit is left');
select is((select amount_minor from public.transactions where business_id = :'biz' and kind = 'deposit_used'), 3000::bigint, 'auto_use: one "paid from deposit" entry of 30');
select is((select count(*) from public.money_movements m join public.transactions t on t.id = m.transaction_id where t.business_id = :'biz' and t.kind = 'deposit_used'), 0::bigint, 'auto_use: no money moves a second time');
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 5000::bigint, 'auto_use: cash is still 50');

select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 0, null, :'kofi', null, 'Oil', null) ->> 'transaction_id') as sale2 \gset
select is((select outstanding_minor from public.v_customer_balances where contact_id = :'kofi'), 3000::bigint, 'part_use: a 50 sale with 20 paid ahead leaves 30 owed');
select is((select count(*) from public.v_customer_deposits where contact_id = :'kofi'), 0::bigint, 'part_use: the deposit is finished');
select is((public.rpc_get_customer_statement(:'biz', :'kofi') -> -1 ->> 'balance_minor')::bigint, 3000::bigint, 'statement: ends at what Kofi owes');

select throws_like(format($$select public.rpc_record_deposit(gen_random_uuid(), %L, now(), %L, 100, %L, null)$$, :'biz', :'kofi', :'cash'), '%AZ_PAY_DEBT_FIRST%', 'no deposit while the customer owes');
select throws_like(format($$select public.rpc_use_deposit(gen_random_uuid(), %L, %L)$$, :'biz', :'kofi'), '%AZ_NOTHING_TO_USE%', 'nothing to use when the deposit is finished');

-- 3. Undo, in the right order ------------------------------------------------------------------------------
select id as dep_tx from public.transactions where business_id = :'biz' and kind = 'deposit_received' \gset
select id as use2 from public.transactions where business_id = :'biz' and kind = 'deposit_used' and amount_minor = 2000 \gset
select throws_like(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'mistake')$$, :'biz', :'dep_tx'), '%AZ_DEPOSIT_USED%', 'a deposit that was used cannot be undone');
select throws_like(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'mistake')$$, :'biz', :'sale2'), '%AZ_DEPOSIT_USED%', 'a sale paid from a deposit cannot be undone first');
select lives_ok(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'mistake')$$, :'biz', :'use2'), 'the "paid from deposit" entry can be undone');
select is((select outstanding_minor from public.v_customer_balances where contact_id = :'kofi'), 5000::bigint, 'undo_use: the 50 is owed again');
select is((select deposit_minor from public.v_customer_deposits where contact_id = :'kofi'), 2000::bigint, 'undo_use: the 20 is paid ahead again');
select is((public.rpc_use_deposit('55555555-0000-0000-0000-000000000002', :'biz', :'kofi') ->> 'used_minor')::bigint, 2000::bigint, 'use_deposit: uses the 20');
select is((public.rpc_use_deposit('55555555-0000-0000-0000-000000000002', :'biz', :'kofi') ->> 'used_minor')::bigint, 2000::bigint, 'use_deposit: asking again is the same answer');
select is((select outstanding_minor from public.v_customer_balances where contact_id = :'kofi'), 3000::bigint, 'use_deposit: 30 owed');

-- 4. Undoing a payment puts the debt back ------------------------------------------------------------------
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 4000, 0, null, :'abena', null, 'Soap', null);
select (public.rpc_record_collection(gen_random_uuid(), :'biz', now(), :'abena', 4000, :'cash', null) ->> 'transaction_id') as coll \gset
select is((select count(*) from public.v_customer_balances where contact_id = :'abena' and outstanding_minor > 0), 0::bigint, 'Abena paid her 40');
select public.rpc_record_deposit(gen_random_uuid(), :'biz', now(), :'abena', 1000, :'cash', null);
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'coll', 'Wrong customer');
select is((select outstanding_minor from public.v_customer_balances where contact_id = :'abena'), 4000::bigint, 'undo_payment: Abena owes 40 again');
select is((select deposit_minor from public.v_customer_deposits where contact_id = :'abena'), 1000::bigint, 'undo_payment: her deposit is untouched');
select is((select status from public.receivables where contact_id = :'abena'), 'open', 'undo_payment: the debt is open');

-- 5. A deposit nobody used can be undone ---------------------------------------------------------------------
select (public.rpc_record_deposit(gen_random_uuid(), :'biz', now(), :'esi', 1500, :'cash', null) ->> 'transaction_id') as dep_esi \gset
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'dep_esi', 'Typed twice');
select is((select count(*) from public.v_customer_deposits where contact_id = :'esi'), 0::bigint, 'undo_deposit: nothing paid ahead');
select is((public.rpc_get_dashboard_summary(:'biz', current_date - 1, current_date + 1) ->> 'customer_deposits_minor')::bigint, 1000::bigint, 'Home: only Abena''s 10 is paid ahead');

-- 6. Who may ------------------------------------------------------------------------------------------------
select tests.authenticate(:'uid_other');
select throws_like(format($$select public.rpc_record_deposit(gen_random_uuid(), %L, now(), %L, 100, %L, null)$$, :'biz', :'esi', :'cash'), '%AZ_FORBIDDEN%', 'a stranger records no deposit');
select throws_like(format($$select public.rpc_use_deposit(gen_random_uuid(), %L, %L)$$, :'biz', :'abena'), '%AZ_FORBIDDEN%', 'a stranger uses no deposit');
select is((select count(*) from public.customer_deposits), 0::bigint, 'a stranger reads no deposits');
select is((select count(*) from public.v_customer_deposits), 0::bigint, 'nor the totals');
select throws_ok(format($$insert into public.customer_deposits (business_id, contact_id, amount_minor, currency_code, transaction_id) values (%L, %L, 1, 'GHS', gen_random_uuid())$$, :'biz_other', :'stranger'), '42501', null, 'nobody writes a deposit directly');
select tests.clear_auth();

select * from finish();
rollback;
