begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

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



select tests.create_user('zqbd-super@example.test') as super \gset
select tests.create_user('zqbd-admin@example.test') as admin \gset
select tests.create_user('zqbd-owner@example.test') as owner \gset
select tests.create_user('zqbd-other@example.test') as other \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, rights) values (:'admin', 'test admin', array['view_shops','edit_shops']);

-- The owner made the same shop three times (before the one-shop rule); another person has a shop with that name too.
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqbd Mama Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as keep \gset
select public.rpc_create_sale(gen_random_uuid(), :'keep', now(), 5000, 5000, (select id from public.money_accounts where business_id = :'keep' and type = 'cash'), null, null, 'Rice', null);
select tests.clear_auth();
insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)
values ('zqbd  mama shop ', 'retail', 'GH', 'Africa/Accra', 'GHS', 2, :'owner') returning id as copy1 \gset
insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)
values ('ZQBD Mama Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 2, :'owner') returning id as copy2 \gset
insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)
values ('Zqbd Mama Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 2, :'other') returning id as notdup \gset

-- Duplicates ---------------------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select is((select count(*) from jsonb_array_elements(public.rpc_admin_duplicate_shops()) g
            where g ->> 'owner_email' = 'zqbd-owner@example.test'), 1::bigint, 'duplicates: one group for the owner');
select is((select jsonb_array_length(g -> 'shops') from jsonb_array_elements(public.rpc_admin_duplicate_shops()) g
            where g ->> 'owner_email' = 'zqbd-owner@example.test'), 3, 'duplicates: case and spaces are ignored');
select is((select (s ->> 'entries')::int from jsonb_array_elements(public.rpc_admin_duplicate_shops()) g, jsonb_array_elements(g -> 'shops') s
            where s ->> 'id' = :'keep'), 1, 'duplicates: the shop in use shows its entries');
select is((select count(*) from jsonb_array_elements(public.rpc_admin_duplicate_shops()) g
            where g ->> 'owner_email' = 'zqbd-other@example.test'), 0::bigint, 'duplicates: the same name for another person is not a duplicate');
select tests.authenticate(:'admin');
select lives_ok($$select public.rpc_admin_duplicate_shops()$$, 'duplicates: any admin may look');
select tests.authenticate(:'owner');
select throws_like($$select public.rpc_admin_duplicate_shops()$$, '%AZ_FORBIDDEN%', 'duplicates: a shop owner may not');

-- Delete several -----------------------------------------------------------------------------------------------
select tests.authenticate(:'admin');
select throws_like(format($$select public.rpc_admin_delete_shops(array[%L, %L]::uuid[], 2, 'duplicates', gen_random_uuid())$$, :'copy1', :'copy2'),
  '%AZ_FORBIDDEN%', 'bulk: only a superadmin may delete');
select tests.authenticate(:'super');
select throws_like(format($$select public.rpc_admin_delete_shops(array[%L, %L]::uuid[], 3, 'duplicates', gen_random_uuid())$$, :'copy1', :'copy2'),
  '%AZ_INVALID_INPUT%', 'bulk: the typed count must match');
select throws_like(format($$select public.rpc_admin_delete_shops(array[%L]::uuid[], 1, 'x', gen_random_uuid())$$, :'copy1'),
  '%AZ_INVALID_INPUT%', 'bulk: a reason is needed');
select gen_random_uuid() as op \gset
select is(public.rpc_admin_delete_shops(array[:'copy1', :'copy2']::uuid[], 2, 'duplicate copies', :'op'),
  '{"deleted": 2, "missing": 0}'::jsonb, 'bulk: both copies deleted');
select is(public.rpc_admin_delete_shops(array[:'copy1', :'copy2']::uuid[], 2, 'duplicate copies', :'op'),
  '{"deleted": 2, "missing": 0}'::jsonb, 'bulk: a repeat with the same id returns the first answer');
select tests.clear_auth();
select is((select count(*) from public.businesses where id in (:'copy1', :'copy2')), 0::bigint, 'bulk: the copies are gone');
select is((select count(*) from public.businesses where id in (:'keep', :'notdup')), 2::bigint, 'bulk: the shop in use and the other person''s shop stay');
select is((select count(*) from public.audit_events where action = 'shop.deleted' and entity_id in (:'copy1', :'copy2')), 2::bigint, 'bulk: each shop has its own audit row');

select * from finish();
rollback;
