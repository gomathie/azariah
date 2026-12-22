begin;
create extension if not exists pgtap with schema extensions;
select plan(59);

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

-- 20270101000200: usernames for sign-in (ADR-019).
select tests.create_user('zusr-one@example.test') as user1 \gset
select tests.create_user('zusr-two@example.test') as user2 \gset
select tests.create_user('zusr-three@example.test') as user3 \gset
select tests.create_user('zusr-four@example.test') as user4 \gset

-- Tables are closed to the API ---------------------------------------------------------------------------------
select ok((select relrowsecurity from pg_class where oid = 'public.usernames'::regclass), 'usernames: row level security is on');
select ok((select relrowsecurity from pg_class where oid = 'public.reserved_usernames'::regclass), 'reserved_usernames: row level security is on');
select ok((select relrowsecurity from pg_class where oid = 'public.username_sign_in_failures'::regclass), 'username_sign_in_failures: row level security is on');
select ok(
  not has_table_privilege('anon', 'public.usernames', 'select')
  and not has_table_privilege('authenticated', 'public.usernames', 'select')
  and not has_table_privilege('anon', 'public.reserved_usernames', 'select')
  and not has_table_privilege('authenticated', 'public.reserved_usernames', 'select')
  and not has_table_privilege('anon', 'public.username_sign_in_failures', 'select')
  and not has_table_privilege('authenticated', 'public.username_sign_in_failures', 'select'),
  'no API role can read the username tables');
select ok(has_function_privilege('authenticated', 'public.rpc_set_username(text, uuid)', 'execute'), 'grants: rpc_set_username is open to signed-in people');
select ok(not has_function_privilege('anon', 'public.rpc_set_username(text, uuid)', 'execute'), 'grants: rpc_set_username is closed to visitors');
select ok(has_function_privilege('authenticated', 'public.rpc_my_username()', 'execute'), 'grants: rpc_my_username is open to signed-in people');
select ok(not has_function_privilege('anon', 'public.rpc_my_username()', 'execute'), 'grants: rpc_my_username is closed to visitors');
select ok(
  not has_function_privilege('anon', 'public.username_find(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.username_find(text)', 'execute')
  and not has_function_privilege('anon', 'public.username_sign_in_gate(text, text)', 'execute')
  and not has_function_privilege('authenticated', 'public.username_sign_in_gate(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.username_sign_in_ok(bigint, bigint)', 'execute')
  and not has_function_privilege('authenticated', 'public.username_sign_in_ok(bigint, bigint)', 'execute'),
  'grants: the service-role sign-in helpers are closed to visitors and signed-in people');
select is((select count(*) from public.reserved_usernames where name in
  ('admin', 'administrator', 'support', 'azaria', 'azariabooks', 'help', 'root', 'system', 'official', 'staff', 'owner', 'moderator')),
  12::bigint, 'reserved names are seeded');

-- Format rules -------------------------------------------------------------------------------------------------
select tests.authenticate(:'user1');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'ab'), '22023', 'AZ_USERNAME_INVALID', 'too short is refused');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'abcdefghijklmnopqrstu'), '22023', 'AZ_USERNAME_INVALID', 'too long is refused');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', '1kofi'), '22023', 'AZ_USERNAME_INVALID', 'must start with a letter');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'kofi@shop'), '22023', 'AZ_USERNAME_INVALID', 'an @ is refused');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'kofi shop'), '22023', 'AZ_USERNAME_INVALID', 'spaces are refused');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'admin'), '22023', 'AZ_USERNAME_RESERVED', 'reserved admin is refused');
select throws_ok(format('select public.rpc_set_username(%L, gen_random_uuid())', 'AzariaBooks'), '22023', 'AZ_USERNAME_RESERVED', 'reserved names are checked after lowercasing');

-- Chosen once, stored lowercase and trimmed ---------------------------------------------------------------------
select public.rpc_set_username('  Zed.User_1  ', '55555555-0000-0000-0000-000000000101') as set1 \gset
select is((:'set1'::jsonb) ->> 'username', 'zed.user_1', 'spaces are trimmed and the name is stored lowercase');
select is(public.rpc_my_username(), 'zed.user_1', 'rpc_my_username returns the caller''s name');
select tests.clear_auth();
select is((select username from public.usernames where user_id = :'user1'), 'zed.user_1', 'the stored row is lowercase');
select ok((select business_id from public.sync_operations where client_operation_id = '55555555-0000-0000-0000-000000000101') is null,
  'a person with no shop records the operation with no business id');
select is((select count(*) from public.usernames where user_id = :'user1'), 1::bigint, 'one username row for the person');
select is((select count(*) from public.sync_operations where client_operation_id = '55555555-0000-0000-0000-000000000101'), 1::bigint, 'one operation row');

-- Replay with the same operation id --------------------------------------------------------------------------------
select tests.authenticate(:'user1');
select public.rpc_set_username('zed.user_1', '55555555-0000-0000-0000-000000000101') as replay1 \gset
select is(:'replay1'::jsonb, :'set1'::jsonb, 'the same operation id returns the first answer');
select tests.clear_auth();
select is((select count(*) from public.usernames where user_id = :'user1'), 1::bigint, 'a replay stores no second username row');
select is((select count(*) from public.sync_operations where client_operation_id = '55555555-0000-0000-0000-000000000101'), 1::bigint, 'a replay records no second operation');

-- A username is fixed once chosen --------------------------------------------------------------------------------
select tests.authenticate(:'user1');
select throws_ok(format('select public.rpc_set_username(%L, %L)', 'zed.other', '55555555-0000-0000-0000-000000000102'), '22023', 'AZ_USERNAME_FIXED', 'a different name for the same person is refused');
select is(public.rpc_set_username('zed.user_1', '55555555-0000-0000-0000-000000000102') ->> 'username', 'zed.user_1', 'the same name with a new operation id is accepted');
select throws_ok(format('select public.rpc_set_username(%L, null)', 'zed.user_1'), '22023', 'AZ_INVALID_INPUT', 'an operation id is required');
select tests.clear_auth();
select throws_ok(format('select public.rpc_set_username(%L, %L)', 'someone', '55555555-0000-0000-0000-000000000103'), '42501', 'AZ_FORBIDDEN', 'a signed-in person is required');
select throws_ok('select public.rpc_my_username()', '42501', 'AZ_FORBIDDEN', 'rpc_my_username needs a signed-in person');

-- Taken names, other people and operation ids -------------------------------------------------------------------
select tests.authenticate(:'user2');
select throws_ok(format('select public.rpc_set_username(%L, %L)', 'zed.user_1', '55555555-0000-0000-0000-000000000201'), '22023', 'AZ_USERNAME_TAKEN', 'another person cannot take the name');
select ok(public.rpc_my_username() is null, 'a person who has not chosen a name gets null');
select throws_ok(format('select public.rpc_set_username(%L, %L)', 'other.one', '55555555-0000-0000-0000-000000000101'), '22023', 'AZ_INVALID_INPUT', 'reusing another person''s operation id gets nothing');
select ok(public.rpc_my_username() is null, 'the other person is still without a username');
select tests.clear_auth();
insert into public.sync_operations (business_id, client_operation_id, kind, actor_id, result)
values (null, '55555555-0000-0000-0000-000000000202', 'something_else', :'user2', '{"x": 1}'::jsonb);
select tests.authenticate(:'user2');
select throws_ok(format('select public.rpc_set_username(%L, %L)', 'other.one', '55555555-0000-0000-0000-000000000202'), '22023', 'AZ_INVALID_INPUT', 'an operation id of another kind is refused');
select is(public.rpc_set_username('Other.One', '55555555-0000-0000-0000-000000000203') ->> 'username', 'other.one', 'a second person chooses their own name');
select is(public.rpc_my_username(), 'other.one', 'rpc_my_username returns only the second person''s name');
select tests.clear_auth();
select tests.authenticate(:'user1');
select is(public.rpc_my_username(), 'zed.user_1', 'the first person still sees only their own name');
select tests.clear_auth();
select tests.authenticate(:'user3');
select ok(public.rpc_my_username() is null, 'a third person with no name gets null');
select tests.clear_auth();

-- Lookup and constraints ------------------------------------------------------------------------------------------
select is(public.username_find('  ZED.User_1 ')::text, :'user1'::text, 'username_find finds by the normalised name');
select ok(public.username_find('nobody.here') is null, 'username_find returns null for an unknown name');
select ok(public.username_find('kofi@shop') is null, 'username_find never matches an @');
select throws_ok(format('insert into public.usernames (user_id, username) values (%L, %L)', :'user4', 'zed.user_1'), '23505', null, 'the database refuses two people with the same username');
select throws_ok(format('insert into public.usernames (user_id, username) values (%L, %L)', :'user4', 'Bad@Name'), '23514', null, 'the table refuses a name outside the rules');

-- Sign-in gates (service role only) --------------------------------------------------------------------------------
select public.username_sign_in_gate('zgate', 'zconn-1') as g1 \gset
select public.username_sign_in_gate('zgate', 'zconn-2') as g2 \gset
select public.username_sign_in_gate('zgate', 'zconn-3') as g3 \gset
select public.username_sign_in_gate('zgate', 'zconn-4') as g4 \gset
select public.username_sign_in_gate('zgate', 'zconn-5') as g5 \gset
select is((:'g1'::jsonb) ->> 'allowed', 'true', 'gate: the first try is allowed');
select ok(((:'g1'::jsonb) ->> 'attempt')::bigint > 0 and ((:'g1'::jsonb) ->> 'connection')::bigint > 0, 'gate: an allowed try returns the two row ids');
select is((:'g5'::jsonb) ->> 'allowed', 'true', 'gate: the fifth try is allowed');
select is(public.username_sign_in_gate('zgate', 'zconn-6') ->> 'reason', 'username', 'gate: the sixth try in 15 minutes is locked by username');
select is((select count(*) from public.username_sign_in_failures where scope = 'username' and key = 'zgate'), 5::bigint, 'gate: the locked try adds no row');

select public.username_sign_in_ok(((:'g1'::jsonb) ->> 'attempt')::bigint, ((:'g1'::jsonb) ->> 'connection')::bigint);
select is((select count(*) from public.username_sign_in_failures where scope = 'username' and key = 'zgate'), 4::bigint, 'sign_in_ok removes the username try');
select is((select count(*) from public.username_sign_in_failures where scope = 'connection' and key = 'zconn-1'), 0::bigint, 'sign_in_ok removes the connection try');
select is(public.username_sign_in_gate('zgate', 'zconn-7') ->> 'allowed', 'true', 'after a success the name may try again');

insert into public.username_sign_in_failures (scope, key, failed_at)
select 'username', 'zold', now() - interval '20 minutes' from generate_series(1, 5);
select is(public.username_sign_in_gate('zold', 'zconn-old') ->> 'allowed', 'true', 'tries older than 15 minutes do not lock the name');

insert into public.username_sign_in_failures (scope, key, failed_at) values ('global', 'zstale', now() - interval '25 hours');
select public.username_sign_in_gate('zprune', 'zconn-prune');
select ok(not exists (select 1 from public.username_sign_in_failures where key = 'zstale'), 'rows older than 24 hours are pruned on the next gate call');

select bool_and((x.r ->> 'allowed')::boolean)::text as all_cap_allowed
from generate_series(1, 20) g
cross join lateral (select public.username_sign_in_gate('zcap' || g, 'zconn-cap') as r) x \gset
select is(:'all_cap_allowed'::text, 'true', 'gate: twenty tries from one connection are allowed');
select is(public.username_sign_in_gate('zcap-extra', 'zconn-cap') ->> 'reason', 'connection', 'gate: the twenty-first try from one connection is locked by connection');

insert into public.username_sign_in_failures (scope, key) select 'global', 'zcapfill' from generate_series(1, 100);
select is(public.username_sign_in_gate('zanyone', 'zconn-global') ->> 'reason', 'busy', 'gate: the global cap answers busy');
select is(public.username_sign_in_gate('zanyone', 'zconn-global') ->> 'allowed', 'false', 'gate: busy is not allowed');

select * from finish();
rollback;
