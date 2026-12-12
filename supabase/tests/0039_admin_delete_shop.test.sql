begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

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


select tests.create_user('zqy-super@example.test') as super \gset
select tests.create_user('zqy-admin@example.test') as admin \gset
select tests.create_user('zqy-owner@example.test') as owner \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, rights) values (:'admin', 'test admin', array['view_shops','edit_shops','suspend_shops','billing','plus']);

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqy Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2500, 2500, :'cash', null, null, 'Soap', null);
select tests.clear_auth();
select is((select count(*) from public.transactions where business_id = :'biz'), 1::bigint, 'the shop has a sale before it is deleted');

-- Who may ------------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_admin_delete_shop(%L, 'Zqy Shop', 'Test shop', gen_random_uuid())$$, :'biz'), '%AZ_FORBIDDEN%', 'a shop owner cannot delete a shop from the console');
select tests.authenticate(:'admin');
select throws_like(format($$select public.rpc_admin_delete_shop(%L, 'Zqy Shop', 'Test shop', gen_random_uuid())$$, :'biz'), '%AZ_FORBIDDEN%', 'an admin with every right but not super cannot delete a shop');
select tests.clear_auth();
select ok(not has_function_privilege('anon', 'public.rpc_admin_delete_shop(uuid, text, text, uuid)', 'execute'), 'a visitor cannot call it');

-- What is asked ------------------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select throws_like(format($$select public.rpc_admin_delete_shop(%L, 'Other Shop', 'Test shop', gen_random_uuid())$$, :'biz'), '%AZ_INVALID_INPUT%', 'the name typed again must match');
select throws_like(format($$select public.rpc_admin_delete_shop(%L, 'Zqy Shop', ' ', gen_random_uuid())$$, :'biz'), '%AZ_INVALID_INPUT%', 'a reason is needed');
select throws_like(format($$select public.rpc_admin_delete_shop(%L, 'Zqy Shop', 'Test shop', null)$$, :'biz'), '%AZ_INVALID_INPUT%', 'an operation id is needed');
select throws_like($$select public.rpc_admin_delete_shop(gen_random_uuid(), 'Nobody', 'Test shop', gen_random_uuid())$$, '%AZ_NOT_FOUND%', 'a shop that does not exist');
select tests.clear_auth();
select is((select count(*) from public.businesses where id = :'biz'), 1::bigint, 'a refusal leaves the shop');
select is((select count(*) from public.transactions where business_id = :'biz'), 1::bigint, 'a refusal leaves the books');

-- What is deleted ----------------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select is(public.rpc_admin_delete_shop(:'biz', ' Zqy Shop ', 'Test shop', 'dddd0000-0000-0000-0000-000000000001') ->> 'deleted', 'true', 'the superadmin deletes the shop');
select is(public.rpc_admin_delete_shop(:'biz', 'Zqy Shop', 'Test shop', 'dddd0000-0000-0000-0000-000000000001') ->> 'deleted', 'true', 'the same request again returns the first answer');
select tests.clear_auth();
select is((select count(*) from public.businesses where id = :'biz'), 0::bigint, 'the shop is gone');
select is((select count(*) from public.transactions where business_id = :'biz'), 0::bigint, 'the books are gone');
select is((select count(*) from public.money_accounts where business_id = :'biz'), 0::bigint, 'the money accounts are gone');
select is((select count(*) from public.business_memberships where business_id = :'biz'), 0::bigint, 'memberships are gone');
select is((select count(*) from auth.users where id = :'owner'), 1::bigint, 'the owner account stays');
select is((select count(*) from public.audit_events where action = 'shop.deleted' and entity_id = :'biz'
           and actor_id = :'super' and data ->> 'reason' = 'Test shop' and data ->> 'name' = 'Zqy Shop'), 1::bigint,
         'the deletion is in the audit trail once, with its reason');

select * from finish();
rollback;
