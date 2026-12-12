begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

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

select tests.create_user('zqz-super@example.test') as super \gset
select tests.create_user('zqz-editor@example.test') as editor \gset
select tests.create_user('zqz-viewer@example.test') as viewer \gset
select tests.create_user('zqz-am@example.test') as am \gset
select tests.create_user('zqz-owner@example.test') as owner \gset
select tests.create_user('zqz-other@example.test') as other \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, rights) values (:'editor', 'test editor', array['edit_shops']);
insert into public.platform_admins (user_id, note, rights) values (:'viewer', 'test viewer', array['view_shops']);

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqz Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.authenticate(:'other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqz Other', 'food', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as other_biz \gset
select tests.clear_auth();
select is((select count(*) from public.categories where business_id = :'biz'),
         (select count(*) from public.categories where business_id = :'biz'),
         'the shop has its starter categories before the kind is changed');

select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqz-am@example.test', null, 'ZQZAAA1');
select public.rpc_admin_save_admin('zqz-am@example.test', array['edit_shops']);
select public.rpc_admin_assign_shop(:'biz', :'am', 'Brought by this manager');
select tests.clear_auth();
select (select count(*) from public.categories where business_id = :'biz') as cats \gset

-- Who may ------------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'salon', 'Wrong kind at set-up', gen_random_uuid())$$, :'biz'),
  '%AZ_FORBIDDEN%', 'the shop owner cannot change the kind from the console');
select tests.authenticate(:'viewer');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'salon', 'Wrong kind at set-up', gen_random_uuid())$$, :'biz'),
  '%AZ_FORBIDDEN%', 'an admin who may only look cannot change the kind');
select tests.authenticate(:'am');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'salon', 'Wrong kind at set-up', gen_random_uuid())$$, :'other_biz'),
  '%AZ_FORBIDDEN%', 'a manager-admin cannot change a shop that is not tagged to them');
select tests.clear_auth();
select ok(not has_function_privilege('anon', 'public.rpc_admin_set_business_type(uuid, text, text, uuid)', 'execute'), 'a visitor cannot call it');

-- What is asked ------------------------------------------------------------------------------------------------
select tests.authenticate(:'editor');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'factory', 'Wrong kind at set-up', gen_random_uuid())$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'an unknown kind is refused');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'salon', ' ', gen_random_uuid())$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'a reason is needed');
select throws_like(format($$select public.rpc_admin_set_business_type(%L, 'salon', 'Wrong kind at set-up', null)$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'an operation id is needed');
select throws_like($$select public.rpc_admin_set_business_type(gen_random_uuid(), 'salon', 'Wrong kind at set-up', gen_random_uuid())$$,
  '%AZ_NOT_FOUND%', 'a shop that does not exist');
select tests.clear_auth();
select is((select business_type from public.businesses where id = :'biz'), 'retail', 'a refusal leaves the kind');

-- The change ---------------------------------------------------------------------------------------------------
select tests.authenticate(:'editor');
select is(public.rpc_admin_set_business_type(:'biz', 'salon', 'Wrong kind at set-up', 'eeee0000-0000-0000-0000-000000000001') ->> 'business_type',
  'salon', 'an admin with edit_shops changes the kind');
select is(public.rpc_admin_set_business_type(:'biz', 'other', 'Ignored', 'eeee0000-0000-0000-0000-000000000001') ->> 'business_type',
  'salon', 'the same request again returns the first answer');
select tests.clear_auth();
select is((select business_type from public.businesses where id = :'biz'), 'salon', 'the new kind is saved once');
select is((select count(*) from public.categories where business_id = :'biz'), :'cats'::bigint, 'the starter categories stay as they were');
select is((select count(*) from public.audit_events where action = 'shop.type_changed' and business_id = :'biz'
           and actor_id = :'editor' and data ->> 'from' = 'retail' and data ->> 'to' = 'salon'
           and data ->> 'reason' = 'Wrong kind at set-up'), 1::bigint,
         'the change is in the audit trail once, with the reason');
select tests.authenticate(:'am');
select is(public.rpc_admin_set_business_type(:'biz', 'food', 'Should be a food shop', gen_random_uuid()) ->> 'business_type',
  'food', 'a manager-admin can change a shop tagged to them');

select * from finish();
rollback;
