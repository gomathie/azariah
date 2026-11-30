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

-- fixtures -------------------------------------------------------------------
select tests.create_user('paymethods-owner@example.test') as uid \gset
select tests.create_user('paymethods-stranger@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Adom Mini Mart', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset

-- A new shop has only Cash and Mobile Money.
select is((select count(*)::int from public.money_accounts where business_id = :'biz' and is_active), 2, 'new shop: two money accounts');
select is((select count(*)::int from public.money_accounts where business_id = :'biz' and type in ('bank', 'cheque')), 0, 'new shop: no bank or cheque');

-- Turning Bank on adds a Bank account; the same request again changes nothing.
select public.rpc_set_payment_method('aaaa0000-0000-0000-0000-000000000001', :'biz', 'bank', true);
select is((select count(*)::int from public.money_accounts where business_id = :'biz' and type = 'bank' and is_active), 1, 'bank on: one active bank account');
select is((select name from public.money_accounts where business_id = :'biz' and type = 'bank'), 'Bank', 'bank on: named Bank');
select is((select currency_code from public.money_accounts where business_id = :'biz' and type = 'bank'), 'GHS'::char(3), 'bank on: shop currency');
select public.rpc_set_payment_method('aaaa0000-0000-0000-0000-000000000001', :'biz', 'bank', true);
select public.rpc_set_payment_method(gen_random_uuid(), :'biz', 'bank', true);
select is((select count(*)::int from public.money_accounts where business_id = :'biz' and type = 'bank'), 1, 'bank on twice: still one bank account');
select id as bank from public.money_accounts where business_id = :'biz' and type = 'bank' \gset

-- Cheque works the same way.
select public.rpc_set_payment_method(gen_random_uuid(), :'biz', 'cheque', true);
select is((select name from public.money_accounts where business_id = :'biz' and type = 'cheque' and is_active), 'Cheque', 'cheque on: named Cheque');

-- A sale can be paid into Bank.
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 5000, :'bank', null, null, 'Rice', null);
select is((select balance_minor from public.v_account_balances where money_account_id = :'bank'), 5000::bigint, 'sale into bank: bank = 50');

-- Bank cannot be turned off while it holds money: the money would drop out of the totals.
select throws_like(
  format($$select public.rpc_set_payment_method(gen_random_uuid(), %L, 'bank', false)$$, :'biz'),
  '%AZ_ACCOUNT_HAS_MONEY%', 'bank off refused while it holds money'
);
select is((select is_active from public.money_accounts where id = :'bank'), true, 'bank still on after refusal');

-- After the money is moved out, Bank turns off and disappears from the choices.
select public.rpc_transfer_between_accounts(gen_random_uuid(), :'biz', now(), :'bank', :'cash', 5000, null);
select public.rpc_set_payment_method(gen_random_uuid(), :'biz', 'bank', false);
select is((select is_active from public.money_accounts where id = :'bank'), false, 'bank off once empty');

-- Turning it on again brings back the same account and its history, not a new one.
select public.rpc_set_payment_method(gen_random_uuid(), :'biz', 'bank', true);
select is((select count(*)::int from public.money_accounts where business_id = :'biz' and type = 'bank'), 1, 'bank on again: no second account');
select is((select is_active from public.money_accounts where id = :'bank'), true, 'bank on again: same account active');

-- Every change is audited (read as the database owner: shop people cannot read the audit table).
select tests.clear_auth();
select ok((select count(*) from public.audit_events where business_id = :'biz' and action = 'payment_method.changed') >= 4, 'changes are audited');
select tests.authenticate(:'uid');

-- Only bank and cheque can be switched; Cash and Mobile Money stay on.
select throws_like(
  format($$select public.rpc_set_payment_method(gen_random_uuid(), %L, 'cash', false)$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'cash cannot be switched'
);
select tests.clear_auth();

-- Someone from another shop cannot switch this shop's payment methods.
select tests.authenticate(:'uid_other');
select throws_like(
  format($$select public.rpc_set_payment_method(gen_random_uuid(), %L, 'cheque', false)$$, :'biz'),
  '%AZ_FORBIDDEN%', 'stranger cannot switch'
);
select tests.clear_auth();

-- Anonymous callers cannot reach it at all.
select ok(not has_function_privilege('anon', 'public.rpc_set_payment_method(uuid, uuid, text, boolean)', 'execute'), 'anon cannot execute');

select * from finish();
rollback;
