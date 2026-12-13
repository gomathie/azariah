begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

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

-- New shops start on the free plan (20261220000100, owner's word 2026-12-14).
select tests.create_user('zqb-owner@example.test') as owner \gset
select tests.create_user('zqb-admin@example.test') as admin \gset
insert into public.platform_admins (user_id, note, is_super) values (:'admin', 'test super', true);
update public.billing_settings set payments_on = false;

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqb Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select is(public.has_plus(:'biz'), false, 'new_shop_basic: a new shop has no Plus while payments are off');
select is(public.rpc_billing_status(:'biz') ->> 'has_plus', 'false', 'its status agrees, so the app shows no Plus');
select is(public.has_feature(:'biz', 'stock'), false, 'and no Plus tool');
select throws_ok('select count(*) from public.business_free_plus', '42501', null, 'the kept-Plus list is closed to the API');
select throws_ok(format('select public.free_plus(%L)', :'biz'), '42501', null, 'the kept-Plus check is closed to the API');

-- The team sets this one shop not to pay: the team chose that, so it has Plus.
select tests.authenticate(:'admin');
select public.rpc_admin_set_business_payments(:'biz', 'off');
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), true, 'a shop the team set not to pay has Plus');

-- A shop that existed on 2026-12-14 keeps free Plus; payments on for everyone ends it unless paid.
select tests.clear_auth();
delete from public.business_payment_switches where business_id = :'biz';
insert into public.business_free_plus (business_id) values (:'biz');
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), true, 'kept_plus: a listed shop has Plus while payments are off');
select tests.clear_auth();
update public.billing_settings set payments_on = true;
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), false, 'once payments are on, a listed shop needs to pay like any other');

select * from finish();
rollback;
