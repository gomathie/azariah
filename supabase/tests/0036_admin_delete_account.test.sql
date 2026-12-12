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
  -- RESET ROLE is always permitted; it returns to the session (superuser) role.
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
end $$;
grant execute on all functions in schema tests to anon, authenticated;


select tests.create_user('zqx-super@example.test') as super \gset
select tests.create_user('zqx-admin@example.test') as admin \gset
select tests.create_user('zqx-noshop@example.test') as noshop \gset
select tests.create_user('zqx-noshop2@example.test') as noshop2 \gset
select tests.create_user('zqx-owner@example.test') as owner \gset
select tests.create_user('zqx-idle@example.test') as idle \gset
select tests.create_user('zqx-busy@example.test') as busy \gset
select tests.create_user('zqx-manager@example.test') as manager \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, rights) values (:'admin', 'test admin', array['view_shops','edit_shops','suspend_shops','billing','plus']);
insert into public.account_managers (user_id, code) values (:'manager', 'ZQXMGR');

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqx Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'idle', 'staff', 'active'), (:'biz', :'busy', 'staff', 'active');
select tests.authenticate(:'busy');
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 1000, 1000, :'cash', null, null, 'Soap', null);

-- Who may ------------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-noshop@example.test', 'Test account')$$, :'noshop'), '%AZ_FORBIDDEN%', 'a shop owner cannot delete an account');
select tests.authenticate(:'admin');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-noshop@example.test', 'Test account')$$, :'noshop'), '%AZ_FORBIDDEN%', 'an admin with every right but not super cannot delete an account');
select tests.clear_auth();
select ok(not has_function_privilege('anon', 'public.rpc_admin_delete_account(uuid, text, text, uuid)', 'execute'), 'a visitor cannot call it');

-- What is asked ------------------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'someone-else@example.test', 'Test account')$$, :'noshop'), '%AZ_INVALID_INPUT%', 'the email typed again must match');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-noshop@example.test', ' ')$$, :'noshop'), '%AZ_INVALID_INPUT%', 'a reason is needed');
select throws_like($$select public.rpc_admin_delete_account(gen_random_uuid(), 'nobody@example.test', 'Test account')$$, '%AZ_NOT_FOUND%', 'an account that does not exist');

-- What is refused ----------------------------------------------------------------------------------------------
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-super@example.test', 'Test account')$$, :'super'), '%AZ_ACCOUNT_ON_TEAM%', 'nobody deletes their own account here');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-admin@example.test', 'Test account')$$, :'admin'), '%AZ_ACCOUNT_ON_TEAM%', 'a team account is taken off the team first');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-owner@example.test', 'Test account')$$, :'owner'), '%AZ_ACCOUNT_HAS_RECORDS%', 'the owner of a shop is refused');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-busy@example.test', 'Test account')$$, :'busy'), '%AZ_ACCOUNT_HAS_RECORDS%', 'staff who entered a sale are refused');
select throws_like(format($$select public.rpc_admin_delete_account(%L, 'zqx-manager@example.test', 'Test account')$$, :'manager'), '%AZ_ACCOUNT_HAS_RECORDS%', 'an account manager is refused');
select tests.clear_auth();
select is((select count(*) from auth.users where id in (:'owner', :'busy', :'manager', :'admin', :'super')), 5::bigint, 'every refused account is still there');
select is((select count(*) from public.business_memberships where business_id = :'biz'), 3::bigint, 'a refusal leaves the shop''s people as they were');

-- What is deleted ----------------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select is(public.rpc_admin_delete_account(:'noshop', ' ZQX-NoShop@example.test ', 'Test account', 'ffff0000-0000-0000-0000-000000000001') ->> 'deleted', 'true', 'an account with no shop is deleted');
select is(public.rpc_admin_delete_account(:'noshop', 'zqx-noshop@example.test', 'Test account', 'ffff0000-0000-0000-0000-000000000001') ->> 'deleted', 'true', 'the same request again returns the first answer');
select is(public.rpc_admin_delete_account(:'idle', 'zqx-idle@example.test', 'Left the shop') ->> 'deleted', 'true', 'staff who never entered anything are deleted');
select tests.clear_auth();
select is((select count(*) from auth.users where id in (:'noshop', :'idle')), 0::bigint, 'both accounts are gone');
select is((select count(*) from public.audit_events where action = 'account.deleted' and entity_id in (:'noshop', :'idle')
           and actor_id = :'super' and data ->> 'reason' in ('Test account', 'Left the shop')), 2::bigint, 'each deletion is in the audit trail once, with its reason');

select * from finish();
rollback;
