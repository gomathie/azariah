begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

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

-- An undone or edited entry must not move money on a day it did not happen (design 2026-12-24, step 1).
select tests.create_user('zrd-owner@example.test') as uid \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zrd Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select (now() at time zone 'Africa/Accra')::date as today \gset
select ((now() - interval '40 days') at time zone 'Africa/Accra')::date as old_day \gset

-- Undo an old sale.
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '40 days', 10000, 10000, :'cash', null, null, 'Old', null) ->> 'transaction_id') as sale \gset
select (public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'sale', 'Mistake') ->> 'transaction_id') as rev \gset
select is((select business_date from public.transactions where id = :'rev'), :'old_day'::date, 'a reversal takes the date of the entry it undoes');
select public.rpc_report_cash_movement(:'biz', :'old_day', :'today', '{}'::jsonb) as cm \gset
select is(((:'cm')::jsonb ->> 'net_minor'), '0', 'cash movement nets to zero after an undo');
select is(jsonb_array_length((:'cm')::jsonb -> 'lines'), 0, 'an undone pair is not listed');
select public.rpc_day_summary(:'biz') as day \gset
select is(jsonb_array_length((:'day')::jsonb -> 'undone'), 1, 'today still shows what was undone today');

-- Edit an old sale: 100 becomes 120 on its own day.
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '40 days', 10000, 10000, :'cash', null, null, 'Edit me', null) ->> 'transaction_id') as sale2 \gset
select public.rpc_correct_sale(gen_random_uuid(), :'biz', :'sale2', 'Changed', now() - interval '40 days', 12000, 12000, :'cash', null, null, 'Edited', null) as fixed \gset
select public.rpc_report_account_statement(:'biz', :'old_day', :'old_day', jsonb_build_object('money_account_id', :'cash')) as st \gset
select is(((:'st')::jsonb ->> 'closing_minor'), '12000', 'the old day closes on the corrected amount');
select is(jsonb_array_length((:'st')::jsonb -> 'lines'), 1, 'only the corrected line is listed');
select public.rpc_report_cash_movement(:'biz', :'old_day', :'old_day', '{}'::jsonb) as cm2 \gset
select is(((:'cm2')::jsonb ->> 'net_minor'), '12000', 'cash movement of the old day is the corrected amount');
select public.rpc_report_account_statement(:'biz', :'today', :'today', jsonb_build_object('money_account_id', :'cash')) as st_today \gset
select is(((:'st_today')::jsonb ->> 'opening_minor'), '12000', 'today opens on the corrected balance');
select is(jsonb_array_length((:'st_today')::jsonb -> 'lines'), 0, 'today has no leftover line');

-- A pair recorded before this change carries two dates: both lines stay, so balances stay right.
select tests.clear_auth();
update public.transactions set business_date = :'today' where id = :'rev';
update public.money_movements set business_date = :'today' where transaction_id = :'rev';
select tests.authenticate(:'uid');
select public.rpc_report_cash_movement(:'biz', :'today', :'today', '{}'::jsonb) as cm3 \gset
select is(((:'cm3')::jsonb ->> 'net_minor'), '-10000', 'an old reversal dated later still counts on its date');

select * from finish();
rollback;
