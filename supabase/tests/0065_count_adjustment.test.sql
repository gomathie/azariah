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

-- Writing down a count difference.
select tests.create_user('zca-owner@example.test') as uid \gset
select tests.create_user('zca-staff@example.test') as staff \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zca Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
insert into public.business_free_plus (business_id) values (:'biz');
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
select tests.authenticate(:'uid');
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 10000, 10000, :'cash', null, null, 'A', null);
select public.rpc_close_day(gen_random_uuid(), :'biz', :'cash', 9800, 'short') ->> 'id' as cnt \gset
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_adjust_count(gen_random_uuid(), %L, %L, 'x')$$, :'biz', :'cnt'), '%AZ_FORBIDDEN%', 'staff do not write a difference down');
select tests.authenticate(:'uid');
select throws_like(format($$select public.rpc_adjust_count(gen_random_uuid(), %L, %L, ' ')$$, :'biz', :'cnt'), '%AZ_INVALID_INPUT%', 'a reason is required');
select public.rpc_adjust_count('88888888-0000-0000-0000-000000000001', :'biz', :'cnt', 'Coins lost');
select public.rpc_adjust_count('88888888-0000-0000-0000-000000000001', :'biz', :'cnt', 'Coins lost');
select is((select balance_minor from public.v_account_balances where money_account_id = :'cash'), 9800::bigint, 'the account moves to what was counted, once');
select throws_like(format($$select public.rpc_adjust_count(gen_random_uuid(), %L, %L, 'again')$$, :'biz', :'cnt'), '%AZ_INVALID_INPUT%', 'one adjustment per count');
select is(public.rpc_report_expenses(:'biz', '2020-01-01', '2030-01-01', '{}'::jsonb) ->> 'total_minor', '0', 'it is not spending');
select is((public.rpc_day_summary(:'biz') -> 'counts' -> 0 ->> 'adjusted'), 'true', 'the day shows it was written down');

-- Counting is free: a shop without any tool can count and read its counts.
select tests.clear_auth();
delete from public.business_free_plus where business_id = :'biz';
select tests.authenticate(:'uid');
select lives_ok(format($$select public.rpc_close_day(gen_random_uuid(), %L, %L, 10, null)$$, :'biz', :'cash'), 'a shop on the free plan counts its money');
select is(jsonb_array_length(public.rpc_list_counts(:'biz')), 2, 'and reads its counts');
select * from finish();
rollback;
