begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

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

-- The daybook's day totals.
select tests.create_user('zdd-owner@example.test') as uid \gset
select tests.create_user('zdd-other@example.test') as other \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zdd Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select id as momo from public.money_accounts where business_id = :'biz' and type = 'mobile_money' \gset
select (now() at time zone 'Africa/Accra')::date as today \gset
select ((now() - interval '2 days') at time zone 'Africa/Accra')::date as before \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '2 days', 5000, 5000, :'cash', null, null, 'A', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 10000, 10000, :'cash', null, null, 'B', null);
select public.rpc_transfer_between_accounts(gen_random_uuid(), :'biz', now(), :'cash', :'momo', 3000, null);
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 700, 700, :'cash', null, null, 'Undone', null) ->> 'transaction_id') as bad \gset
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'bad', 'Mistake');
select public.rpc_daybook_days(:'biz', :'today', :'today') as d \gset
select is((:'d')::jsonb -> 0 ->> 'in_minor', '10000', 'money in leaves out moved money and undone entries');
select is((:'d')::jsonb -> 0 ->> 'out_minor', '0', 'moving money is not money out');
select is((:'d')::jsonb -> 0 ->> 'close_minor', '15000', 'close counts every account and every earlier day');
select public.rpc_daybook_days(:'biz', :'before', :'today') as both \gset
select is((:'both')::jsonb -> 1 ->> 'close_minor', '5000', 'an earlier day closes on its own figure');
select tests.authenticate(:'other');
select throws_like(format($$select public.rpc_daybook_days(%L, %L, %L)$$, :'biz', :'today', :'today'), '%AZ_FORBIDDEN%', 'another person cannot read the totals');

select * from finish();
rollback;
