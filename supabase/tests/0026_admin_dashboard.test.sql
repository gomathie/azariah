begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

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

-- fixtures -------------------------------------------------------------------
-- The local database also holds shops made by browser tests, so every check here looks only at
-- shops named 'Zqd …' or compares a count before and after.
select tests.create_user('zqd-owner-a@example.test') as owner_a \gset
select tests.create_user('zqd-owner-b@example.test') as owner_b \gset
select tests.create_user('zqd-owner-c@example.test') as owner_c \gset
select tests.create_user('zqd-noshop@example.test') as noshop \gset
select tests.create_user('zqd-super@example.test') as super \gset
select tests.create_user('zqd-viewer@example.test') as viewer \gset
update auth.users set email_confirmed_at = null where id = :'noshop';
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, is_super, rights) values (:'viewer', 'test viewer', false, array['view_shops']);

-- Shop A: an entry today (active). Shop B: an entry 20 days ago (quiet). Shop C: none (never).
select tests.authenticate(:'owner_a');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqd Shop A', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_a \gset
select id as cash_a from public.money_accounts where business_id = :'biz_a' and type = 'cash' \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz_a', now(), 10000, 10000, :'cash_a', null, null, 'Rice', null);
select tests.authenticate(:'owner_b');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqd Shop B', 'food', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_b \gset
select id as cash_b from public.money_accounts where business_id = :'biz_b' and type = 'cash' \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz_b', now() - interval '20 days', 5000, 5000, :'cash_b', null, null, 'Jollof', null);
select tests.authenticate(:'owner_c');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqd Shop C', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_c \gset
select tests.clear_auth();
-- Shop C signed up just over 3 days ago (so it is the newest that qualifies) and never started. Shop B is suspended. Shop A has Plus ending in 3 days.
update public.businesses set created_at = now() - interval '3 days 1 minute' where id = :'biz_c';
update public.businesses set created_at = now() - interval '2 hours' where id = :'biz_b';
update public.businesses set created_at = now() - interval '1 hour' where id = :'biz_a';
update public.businesses set status = 'suspended' where id = :'biz_b';
insert into public.business_entitlements (business_id, plus_until) values (:'biz_a', now() + interval '3 days')
  on conflict (business_id) do update set plus_until = excluded.plus_until;

-- 1. Who may ask ------------------------------------------------------------------------------------
select tests.authenticate(:'owner_a');
select throws_like($$select public.rpc_admin_dashboard()$$, '%AZ_FORBIDDEN%', 'not_admin_refused: dashboard');
select throws_like($$select public.rpc_admin_search_businesses()$$, '%AZ_FORBIDDEN%', 'not_admin_refused: shops');
select throws_like($$select public.rpc_admin_search_accounts()$$, '%AZ_FORBIDDEN%', 'not_admin_refused: accounts');

-- 2. Dashboard ---------------------------------------------------------------------------------------
select tests.authenticate(:'viewer');
select public.rpc_admin_dashboard() as dash_viewer \gset
select ok(not (:'dash_viewer'::jsonb ? 'money'), 'dashboard_hides_money_without_right');
select is(jsonb_array_length(:'dash_viewer'::jsonb -> 'series' -> 'days'), 30, 'series_has_30_days');
select is(jsonb_array_length(:'dash_viewer'::jsonb -> 'series' -> 'new_shops'), 30, 'new shops: one figure per day');
select is(jsonb_array_length(:'dash_viewer'::jsonb -> 'series' -> 'active_shops'), 30, 'active shops: one figure per day');
select ok((:'dash_viewer'::jsonb -> 'series' -> 'active_shops' ->> 29)::int >= 1, 'today counts the shop that recorded today');
select ok((:'dash_viewer'::jsonb -> 'shops' ->> 'never')::int >= 1, 'a shop with no entry is counted as never');
select ok((:'dash_viewer'::jsonb -> 'shops' ->> 'total')::int
          = (:'dash_viewer'::jsonb -> 'shops' ->> 'active')::int + (:'dash_viewer'::jsonb -> 'shops' ->> 'quiet')::int + (:'dash_viewer'::jsonb -> 'shops' ->> 'never')::int,
          'every shop is active, quiet or never, and only one of them');
select ok(exists (select 1 from jsonb_array_elements(:'dash_viewer'::jsonb -> 'attention' -> 'not_started') e where e ->> 'name' = 'Zqd Shop C'),
          'never_is_not_quiet: a shop that signed up 3 days ago and never recorded needs attention');
select ok(not exists (select 1 from jsonb_array_elements(:'dash_viewer'::jsonb -> 'attention' -> 'not_started') e where e ->> 'name' = 'Zqd Shop B'),
          'a quiet shop is not listed as not started');
select ok((:'dash_viewer'::jsonb -> 'accounts' ->> 'no_shop')::int >= 1, 'an account with no shop is counted');
select ok(not (:'dash_viewer'::text like '%sales_minor%') and not (:'dash_viewer'::text like '%Rice%'), 'no shop books in the dashboard');

select tests.authenticate(:'super');
select public.rpc_admin_dashboard() as dash_super \gset
select ok(:'dash_super'::jsonb ? 'money', 'an admin with the billing right gets the money figures');
select ok(exists (select 1 from jsonb_array_elements(:'dash_super'::jsonb -> 'money' -> 'ending') e where e ->> 'name' = 'Zqd Shop A'),
          'a shop whose Plus ends in 3 days is listed as ending');

-- 3. Shop filters ------------------------------------------------------------------------------------
select is(public.rpc_admin_search_businesses('Zqd Shop') ->> 'total', '3', 'search finds the three shops and counts them');
select is((select string_agg(e ->> 'name', ',' order by e ->> 'name') from jsonb_array_elements(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, null, 'active') -> 'rows') e), 'Zqd Shop A', 'activity filter: active');
select is((select string_agg(e ->> 'name', ',' order by e ->> 'name') from jsonb_array_elements(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, null, 'quiet') -> 'rows') e), 'Zqd Shop B', 'activity filter: quiet');
select is((select string_agg(e ->> 'name', ',' order by e ->> 'name') from jsonb_array_elements(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, null, 'never') -> 'rows') e), 'Zqd Shop C', 'never_is_not_quiet: activity filter');
select is((select string_agg(e ->> 'name', ',' order by e ->> 'name') from jsonb_array_elements(public.rpc_admin_search_businesses('Zqd Shop', 25, null, 'suspended') -> 'rows') e), 'Zqd Shop B', 'status filter');
select is((select string_agg(e ->> 'name', ',' order by e ->> 'name') from jsonb_array_elements(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, 'plus') -> 'rows') e), 'Zqd Shop A', 'plan filter: plus');
select is(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, 'free') ->> 'total', '2', 'plan filter: free');
select is(public.rpc_admin_search_businesses('Zqd Shop', 25, null, null, null, null, 'food') ->> 'total', '1', 'kind filter');

-- filters_page_without_repeats: two pages of one, each shop once, newest first, total unchanged.
select public.rpc_admin_search_businesses('Zqd Shop', 1, null, 'active') as page1 \gset
select public.rpc_admin_search_businesses('Zqd Shop', 1, (:'page1'::jsonb -> 'rows' -> 0 ->> 'created_at')::timestamptz, 'active') as page2 \gset
select is((:'page1'::jsonb -> 'rows' -> 0 ->> 'name') || ',' || (:'page2'::jsonb -> 'rows' -> 0 ->> 'name'), 'Zqd Shop A,Zqd Shop C', 'filters_page_without_repeats');
select is(:'page2'::jsonb ->> 'total', '2', 'the total does not shrink on the second page');

select throws_like($$select public.rpc_admin_search_businesses(null, 25, null, 'deleted')$$, '%AZ_INVALID_INPUT%', 'bad_filter_value_is_invalid_input');
select is(public.rpc_admin_search_businesses('Zqd%') ->> 'total', '0', 'a percent sign in the search is matched literally');

-- 4. Account filters ---------------------------------------------------------------------------------
select is(public.rpc_admin_search_accounts('zqd-', 25, null, 'no_shop') ->> 'total', '1', 'accounts: no shop yet (admins are not counted)');
select is((public.rpc_admin_search_accounts('zqd-', 25, null, 'unconfirmed') -> 'rows' -> 0 ->> 'email'), 'zqd-noshop@example.test', 'accounts: email not confirmed');

select * from finish();
rollback;
