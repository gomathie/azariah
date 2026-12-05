begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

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

select tests.create_user('zqs-super@example.test') as super \gset
select tests.create_user('zqs-am@example.test') as am \gset
select tests.create_user('zqs-helper@example.test') as helper \gset
select tests.create_user('zqs-owner1@example.test') as owner1 \gset
select tests.create_user('zqs-owner2@example.test') as owner2 \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);

select tests.authenticate(:'owner1');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqs Mine', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as mine \gset
select tests.authenticate(:'owner2');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqs Other', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as other \gset

select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqs-am@example.test', null, 'ZQSAAA1');
select public.rpc_admin_save_admin('zqs-am@example.test', array['edit_shops', 'suspend_shops', 'billing', 'plus']);
select public.rpc_admin_save_admin('zqs-helper@example.test', array['view_shops', 'plus']);
select public.rpc_admin_assign_shop(:'mine', :'am', 'Brought by this manager');

select is((public.rpc_admin_whoami() ->> 'own_shops_only')::boolean, false, 'a superadmin is not limited');
select is(
  (select (x ->> 'own_shops_only')::boolean from jsonb_array_elements(public.rpc_admin_list_admins()) x where x ->> 'email' = 'zqs-am@example.test'),
  true, 'the team list marks the manager as limited to their own shops');
select is(
  (select (x ->> 'own_shops_only')::boolean from jsonb_array_elements(public.rpc_admin_list_admins()) x where x ->> 'email' = 'zqs-helper@example.test'),
  false, 'the team list does not mark an ordinary admin');

-- An ordinary admin: unchanged ------------------------------------------------------------------------------
select tests.authenticate(:'helper');
select is((public.rpc_admin_whoami() ->> 'own_shops_only')::boolean, false, 'an admin who is no account manager is not limited');
select is((public.rpc_admin_search_businesses('Zqs') ->> 'total')::int, 2, 'an ordinary admin still finds every shop');
select lives_ok(format($$select public.rpc_admin_open_business(%L)$$, :'other'), 'an ordinary admin still opens any shop');
select lives_ok($$select public.rpc_admin_dashboard()$$, 'an ordinary admin still sees the dashboard');

-- The manager with admin rights: own shops only -------------------------------------------------------------
select tests.authenticate(:'am');
select is((public.rpc_admin_whoami() ->> 'own_shops_only')::boolean, true, 'own_shops_only: the manager is told they are limited');
select is((public.rpc_admin_search_businesses(null) ->> 'total')::int, 1, 'the search holds only their shop');
select is(public.rpc_admin_search_businesses(null) -> 'rows' -> 0 ->> 'id', :'mine', 'and it is the shop tagged to them');
select is(jsonb_array_length(public.rpc_admin_list_businesses(null)), 1, 'the older list holds only their shop too');
select is((public.rpc_admin_search_businesses('Zqs Other') ->> 'total')::int, 0, 'searching by name does not reveal another shop');

select lives_ok(format($$select public.rpc_admin_open_business(%L, true)$$, :'mine'), 'they open their own shop');
select is((select count(*)::int from public.businesses where id = :'mine'), 1, 'and read it while it is open');
select throws_like(format($$select public.rpc_admin_open_business(%L)$$, :'other'), '%AZ_FORBIDDEN%', 'they cannot open a shop that is not theirs');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'on', 'Gift')$$, :'other'), '%AZ_FORBIDDEN%', 'nor switch its Plus');
select throws_like(format($$select public.rpc_admin_set_business_status(%L, 'suspended', 'Reason here')$$, :'other'), '%AZ_FORBIDDEN%', 'nor suspend it');
select throws_like(format($$select public.rpc_admin_set_business_payments(%L, 'on')$$, :'other'), '%AZ_FORBIDDEN%', 'nor switch its payments');
select is(public.rpc_admin_set_business_plus(:'mine', 'on', 'Demo for my shop') ->> 'plus_mode', 'on', 'they switch Plus for their own shop');

select throws_like($$select public.rpc_admin_dashboard()$$, '%AZ_FORBIDDEN%', 'the whole-platform dashboard is refused');
select throws_like($$select public.rpc_admin_overview()$$, '%AZ_FORBIDDEN%', 'and the older overview');
select throws_like($$select public.rpc_admin_search_accounts(null)$$, '%AZ_FORBIDDEN%', 'and the accounts list');
select throws_like($$select public.rpc_admin_list_accounts(null)$$, '%AZ_FORBIDDEN%', 'and the older accounts list');

-- A shop moved away closes at once, though the session is still open ----------------------------------------
select tests.authenticate(:'super');
select public.rpc_admin_assign_shop(:'mine', null, 'Moved away from this manager');
select tests.authenticate(:'am');
select is((select count(*)::int from public.businesses where id = :'mine'), 0, 'moved_shop_closes: an open session no longer reads a shop that was moved away');

select * from finish();
rollback;
