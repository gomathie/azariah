begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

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
  -- RESET ROLE is always permitted; it returns to the session (superuser) role.
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
end $$;
grant execute on all functions in schema tests to anon, authenticated;

-- 20261229000100: SMS reminders for Premium. One tap, one row, one count; 50 a month.
select tests.create_user('zsms-owner@example.test') as owner \gset
select tests.create_user('zsms-staff@example.test') as staff \gset
select tests.create_user('zsms-free@example.test') as freeowner \gset
select tests.create_user('zsms-stranger@example.test') as stranger \gset
select tests.create_user('zsms-admin@example.test') as admin \gset
select tests.create_user('zsms-noright@example.test') as noright \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsms Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
select tests.authenticate(:'freeowner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsms Free', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as free \gset
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
insert into public.platform_admins (user_id, note, rights) values (:'admin', 'test viewer', array['view_shops']);
insert into public.platform_admins (user_id, note, rights) values (:'noright', 'test plus only', array['plus']);
insert into public.contacts (business_id, name, phone) values (:'biz', 'Kofi', '024 111 2222') returning id as kofi \gset
insert into public.contacts (business_id, name, phone) values (:'biz', 'Ama', '233201112222') returning id as ama \gset
insert into public.contacts (business_id, name, phone) values (:'biz', 'Abroad', '+44 7700 900123') returning id as abroad \gset
insert into public.contacts (business_id, name) values (:'biz', 'Nophone') returning id as nophone \gset
insert into public.contacts (business_id, name, phone) values (:'biz', 'Paid', '0245556666') returning id as paid \gset
insert into public.contacts (business_id, name, phone) values (:'free', 'Freecust', '0247778888') returning id as freecust \gset
select tests.authenticate(:'owner');
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 0, null, :'kofi', null, 'Rice', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 0, null, :'ama', null, 'Oil', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 0, null, :'abroad', null, 'Oil', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 0, null, :'nophone', null, 'Oil', null);
select public.rpc_save_collect_settings(gen_random_uuid(), :'biz', '0241234567', 'Zsms', 7);
select tests.clear_auth();

-- Number rules ---------------------------------------------------------------------------------------------------
select is(public.sms_ghana_number('024 111 2222'), '233241112222', 'number: 0XXXXXXXXX becomes 233XXXXXXXXX');
select is(public.sms_ghana_number('+233 20 111 2222'), '233201112222', 'number: 233 form is kept');
select is(public.sms_ghana_number('+44 7700 900123'), null, 'number: a foreign number is refused');

-- Reserve, repeat, finish ------------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select public.rpc_sms_reserve('55555555-0000-0000-0000-000000000001', :'biz', :'kofi') as r1 \gset
select is((:'r1'::jsonb) ->> 'state', 'reserved', 'reserve: staff may send');
select is((:'r1'::jsonb) ->> 'phone', '233241112222', 'reserve: number in 233 form');
select is(((:'r1'::jsonb) ->> 'amount_minor')::bigint, 5000::bigint, 'reserve: what the customer owes');
select is((:'r1'::jsonb) ->> 'momo_number', '0241234567', 'reserve: the shop''s Mobile Money number');
select is(((:'r1'::jsonb) ->> 'used')::int, 1, 'reserve: counts one');
select ok(length((:'r1'::jsonb) ->> 'token') = 22, 'reserve: carries the customer''s link');
select is(public.rpc_sms_reserve('55555555-0000-0000-0000-000000000001', :'biz', :'kofi') ->> 'state', 'maybe_sent',
  'repeat while sending: maybe_sent, nothing new');
select tests.clear_auth();
select is((select count(*) from public.sms_messages where business_id = :'biz'), 1::bigint, 'repeat while sending: still one row');

select is(public.sms_finish(((:'r1'::jsonb) ->> 'id')::uuid, 'sent', 'mnotify', 'ref-1', 'Hello Kofi') ->> 'state', 'sent', 'finish: sent');
select is((select count(*) from public.debt_reminders where contact_id = :'kofi'), 1::bigint, 'finish: the reminder is noted');
select is(public.sms_finish(((:'r1'::jsonb) ->> 'id')::uuid, 'failed', null, null, null) ->> 'state', 'sent', 'finish again: a sent row stays sent');
select is((select count(*) from public.debt_reminders where contact_id = :'kofi'), 1::bigint, 'finish again: no second reminder');

select tests.authenticate(:'staff');
select is(public.rpc_sms_reserve('55555555-0000-0000-0000-000000000001', :'biz', :'kofi') ->> 'state', 'sent', 'repeat after sent: sent');
select is((public.rpc_sms_allowance(:'biz') ->> 'used')::int, 1, 'repeat after sent: still one used');

-- A clear failure does not count, and the same tap may try again -------------------------------------------------------
select public.rpc_sms_reserve('55555555-0000-0000-0000-000000000002', :'biz', :'ama') as r2 \gset
select tests.clear_auth();
select public.sms_finish(((:'r2'::jsonb) ->> 'id')::uuid, 'failed', null, null, null);
select tests.authenticate(:'staff');
select is((public.rpc_sms_allowance(:'biz') ->> 'used')::int, 1, 'failed: not counted');
select is(public.rpc_sms_reserve('55555555-0000-0000-0000-000000000002', :'biz', :'ama') ->> 'id', (:'r2'::jsonb) ->> 'id',
  'failed then repeat: the same row tries again');

-- Refusals ------------------------------------------------------------------------------------------------------------
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'biz', :'abroad'), '22023', 'AZ_SMS_BAD_NUMBER', 'foreign number refused');
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'biz', :'nophone'), '22023', 'AZ_SMS_BAD_NUMBER', 'no number refused');
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'biz', :'paid'), '22023', 'AZ_NOTHING_OWED', 'nothing owed refused');
select tests.clear_auth();

insert into public.sms_messages (business_id, contact_id, client_operation_id, phone, status, month)
select :'biz', :'kofi', gen_random_uuid(), '233241112222', 'sent', date_trunc('month', public.shop_today(:'biz'))::date
from generate_series(1, 48);
select tests.authenticate(:'owner');
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'biz', :'kofi'), '22023', 'AZ_SMS_USED_UP', 'the 51st is refused');
select tests.clear_auth();
update public.sms_messages set month = (date_trunc('month', public.shop_today(:'biz')) - interval '1 month')::date
where business_id = :'biz' and client_operation_id not in ('55555555-0000-0000-0000-000000000001', '55555555-0000-0000-0000-000000000002');
select tests.authenticate(:'owner');
select is(public.rpc_sms_reserve(gen_random_uuid(), :'biz', :'kofi') ->> 'state', 'reserved', 'last month''s SMS do not count');
select tests.clear_auth();

select tests.authenticate(:'freeowner');
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'free', :'freecust'), null, null, 'free plan refused');
select tests.clear_auth();
select tests.authenticate(:'stranger');
select throws_ok(format('select public.rpc_sms_reserve(gen_random_uuid(), %L, %L)', :'biz', :'kofi'), '42501', null, 'non-member refused');
select tests.clear_auth();

-- Admin console ---------------------------------------------------------------------------------------------------------
select tests.authenticate(:'admin');
select is((public.rpc_admin_shop_sms(:'biz') ->> 'used')::int, 3, 'admin: SMS this month');
select tests.clear_auth();
select tests.authenticate(:'noright');
select throws_ok(format('select public.rpc_admin_shop_sms(%L)', :'biz'), '42501', null, 'admin without view_shops refused');
select tests.clear_auth();

-- Grants -------------------------------------------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'public.sms_finish(uuid, text, text, text, text)', 'execute'), 'grants: sms_finish closed to signed-in people');
select ok(not has_function_privilege('anon', 'public.rpc_sms_reserve(uuid, uuid, uuid)', 'execute'), 'grants: reserve closed to visitors');

select * from finish();
rollback;
