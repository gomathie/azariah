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
grant execute on all functions in schema tests to anon, authenticated;

select tests.create_user('zqi-super@example.test') as super \gset
select tests.create_user('zqi-staff@example.test') as staff_admin \gset
select tests.create_user('zqi-user@example.test') as plain_user \gset

insert into public.platform_admins (user_id, note, is_super, rights)
values
  (:'super', 'super', true, array['view_shops','edit_shops','suspend_shops','billing','plus']),
  (:'staff_admin', 'non-super', false, array['view_shops','billing']);

-- 1. Plain user and non-super admin are refused
select tests.authenticate(:'plain_user');
select throws_ok('select public.rpc_admin_list_integrations()', '42501', null, '1. ordinary user cannot list integrations');

select tests.authenticate(:'staff_admin');
select throws_ok('select public.rpc_admin_list_integrations()', '42501', null, '2. non-super admin cannot list integrations');

-- 3. Superadmin cannot enable without a key
select tests.authenticate(:'super');
select throws_ok(
  $q$select public.rpc_admin_set_integration('google_vision', true, null, false)$q$,
  '22023',
  null,
  '3. cannot toggle google_vision on with no saved API key'
);

-- 4. Superadmin saves a key + toggles on; response hides the secret behind key_hint
select public.rpc_admin_set_integration('google_vision', true, 'AIzaSyTest123456', false) as saved \gset
select is(:'saved'::jsonb ->> 'enabled', 'true', '4. superadmin can toggle google_vision on with key');
select is(:'saved'::jsonb ->> 'key_hint', '...3456', '5. saved integration masks key to last 4 chars');
select is((:'saved'::jsonb ? 'api_key'), false, '6. rpc never returns raw api_key');

-- 7. Toggling off keeps stored key intact unless cleared
select public.rpc_admin_set_integration('google_vision', false, null, false) as disabled \gset
select is(:'disabled'::jsonb ->> 'has_key', 'true', '7. toggling off keeps stored key');

-- 8. Clearing key turns enabled off and removes secret
select public.rpc_admin_set_integration('google_vision', false, null, true) as cleared \gset
select is(:'cleared'::jsonb ->> 'has_key', 'false', '8. clear removes stored key');

select * from finish();
rollback;
