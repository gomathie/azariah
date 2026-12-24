begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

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

-- Charges on a payment, a move and spending.
select tests.create_user('zch-owner@example.test') as uid \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zch Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select id as momo from public.money_accounts where business_id = :'biz' and type = 'mobile_money' \gset
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 10000, 0, null, :'kofi', null, 'Credit', null);
select jsonb_build_object('occurred_at', now(), 'amount_minor', 10000, 'contact_id', :'kofi', 'money_account_id', :'momo') as pay \gset
select public.rpc_record_with_charge('66666666-0000-0000-0000-000000000001', :'biz', 'collection', :'pay'::jsonb, 100) ->> 'transaction_id' as paid \gset
select public.rpc_record_with_charge('66666666-0000-0000-0000-000000000001', :'biz', 'collection', :'pay'::jsonb, 100);
select is((select balance_minor from public.v_account_balances where money_account_id = :'momo'), 9900::bigint, 'the charge leaves the receiving account, once');
select is((select count(*) from public.transactions where charge_for_id = :'paid'), 1::bigint, 'a repeat adds no second charge');
select is((select coalesce(sum(outstanding_minor), 0)::bigint from public.v_customer_balances where business_id = :'biz'), 0::bigint, 'the customer is cleared by the full amount');

select jsonb_build_object('occurred_at', now(), 'amount_minor', 5000, 'from_account_id', :'momo', 'to_account_id', :'cash') as move \gset
select public.rpc_record_with_charge(gen_random_uuid(), :'biz', 'transfer', :'move'::jsonb, 50) ->> 'transaction_id' as moved \gset
select is((select balance_minor from public.v_account_balances where money_account_id = :'momo'), 4850::bigint, 'a move charges the account it left');
select public.rpc_correct_entry(gen_random_uuid(), :'biz', :'moved', 'Changed', jsonb_build_object('occurred_at', now(), 'amount_minor', 4000, 'from_account_id', :'momo', 'to_account_id', :'cash')) ->> 'transaction_id' as moved2 \gset
select is((select balance_minor from public.v_account_balances where money_account_id = :'momo'), 5850::bigint, 'an edit keeps the charge');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'moved2', 'Mistake');
select is((select balance_minor from public.v_account_balances where money_account_id = :'momo'), 9900::bigint, 'undoing the move undoes its charge');
select public.rpc_report_expenses(:'biz', '2020-01-01', '2030-01-01', '{}'::jsonb) ->> 'total_minor' as spent \gset
select is(:'spent'::text, '100'::text, 'charges show as spending, undone ones do not');
select jsonb_build_object('occurred_at', now(), 'amount_minor', 2000, 'from_account_id', :'momo', 'to_account_id', :'cash') as again \gset
select throws_like(format($$select public.rpc_record_with_charge(gen_random_uuid(), %L, 'transfer', %L::jsonb, -1)$$, :'biz', :'again'), '%AZ_INVALID_INPUT%', 'a charge is never negative');
select throws_like(format($$select public.record_charge(gen_random_uuid(), %L, %L, 1)$$, :'biz', :'paid'), '%permission denied%', 'the helper is not open to the app');

select * from finish();
rollback;
