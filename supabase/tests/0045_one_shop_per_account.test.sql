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

-- One shop per account (20261218000500).
select tests.create_user('zq1-owner@example.test') as owner \gset
select tests.create_user('zq1-staff@example.test') as staff \gset

select tests.authenticate(:'owner');
select is((public.rpc_shop_allowance() ->> 'may_add')::boolean, true, 'a new account may make its first shop');
select (public.rpc_create_business_and_owner('11111111-1111-4111-8111-111111111111', 'Zq1 First', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as first \gset
select is((public.rpc_shop_allowance() ->> 'owned')::int, 1, 'the owner now owns one shop');
select is((public.rpc_shop_allowance() ->> 'may_add')::boolean, false, 'a second shop is not offered');
select throws_like($$ select public.rpc_create_business_and_owner(gen_random_uuid(), 'Zq1 Second', 'retail', 'GH', 'Africa/Accra', 'GHS') $$,
  '%AZ_SHOP_LIMIT%', 'a second shop is refused');
select is((public.rpc_create_business_and_owner('11111111-1111-4111-8111-111111111111', 'Zq1 First', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id'),
  :'first', 'a repeat of the first call still returns the first shop');

-- A shop that kept free Plus (made before 2026-12-14) still cannot open a second shop.
reset role; insert into public.business_free_plus (business_id) values (:'first'); set role authenticated;
select is(public.has_plus(:'first'), true, 'the shop counts as Plus while payments are off');
select tests.clear_auth();

-- The team switches "All your shops" on for the shop.
insert into public.business_features (business_id, feature) values (:'first', 'branches');
select tests.authenticate(:'owner');
select ok((public.rpc_create_business_and_owner(gen_random_uuid(), 'Zq1 Branch', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') is not null,
  'with All your shops switched on, a second shop is allowed');
select tests.clear_auth();

-- A paid Plus period also allows it; Plus switched on by the team too.
delete from public.business_features where business_id = :'first';
select tests.authenticate(:'staff');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zq1 Staff Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as staffshop \gset
select tests.clear_auth();
insert into public.business_entitlements (business_id, plus_until) values (:'staffshop', now() + interval '20 days');
select tests.authenticate(:'staff');
select is((public.rpc_shop_allowance() ->> 'may_add')::boolean, true, 'a paid Plus period allows another shop');
select tests.clear_auth();
delete from public.business_entitlements where business_id = :'staffshop';
insert into public.business_plus_switches (business_id, plus_on, reason, updated_by) values (:'staffshop', true, 'test', :'owner');
select tests.authenticate(:'staff');
select is((public.rpc_shop_allowance() ->> 'may_add')::boolean, true, 'Plus switched on by the team allows another shop');
select tests.clear_auth();

select ok(not has_function_privilege('authenticated', 'public.may_add_shop(uuid)', 'execute'), 'the check itself is closed to the app');

select * from finish();
rollback;
