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

select tests.create_user('zqh-owner@example.test') as uid \gset
select tests.create_user('zqh-am@example.test') as am \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqh Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset

-- 1. Helpers are closed to visitors -----------------------------------------------------------------------
select ok(not has_function_privilege('anon', 'public.billing_grace()', 'execute'), 'a visitor cannot call billing_grace');
select ok(not has_function_privilege('anon', 'public.currency_minor_unit(text)', 'execute'), 'a visitor cannot call currency_minor_unit');
select ok(not has_function_privilege('anon', 'public.set_updated_at()', 'execute'), 'a visitor cannot call a trigger function');
select ok(not has_function_privilege('authenticated', 'public.guard_deposit_reversal()', 'execute'), 'nor can a signed-in person');
select is((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
           and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a where a.grantee = 0 and a.privilege_type = 'EXECUTE')),
          0::bigint, 'no function in public is open to everyone by default');

-- 2. A shop's row changes only through its functions ---------------------------------------------------------
select throws_ok(format($$update public.businesses set name = 'Renamed past the function' where id = %L$$, :'biz'), '42501', null, 'an owner cannot rename the shop past the function');
select throws_ok(format($$update public.businesses set timezone = 'Not/AZone' where id = %L$$, :'biz'), '42501', null, 'nor set a time zone nobody checked');
select lives_ok(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, 'Zqh Shop Two')$$, :'biz'), 'the rename function still works');

-- 3. Limits on what a person writes directly -----------------------------------------------------------------
update public.profiles set display_name = repeat('x', 500) where id = :'uid';
select ok((select char_length(display_name) <= 120 from public.profiles where id = :'uid'), 'a very long name is never stored longer than 120 characters');
select lives_ok(format($$update public.profiles set display_name = repeat('x', 120) where id = %L$$, :'uid'), 'a name of 120 characters is kept');
select throws_ok(format($$insert into public.business_preferences (business_id, settings) values (%L, jsonb_build_object('x', (select string_agg(md5(i::text), '') from generate_series(1, 2000) i)))$$, :'biz'), '23514', null, 'oversized settings are refused');

-- 4. Typed commands are text, never run ----------------------------------------------------------------------
select (public.rpc_record_deposit(gen_random_uuid(), :'biz', now(), :'kofi', 1000, :'cash', $$'; drop table public.customer_deposits; --$$) ->> 'transaction_id') as dep \gset
select is((select note from public.transactions where id = :'dep'), $$'; drop table public.customer_deposits; --$$, 'SQL typed into a deposit note is stored word for word');
select is((select count(*) from public.customer_deposits where business_id = :'biz'), 1::bigint, 'and the table it named is still there, with the deposit in it');
select tests.clear_auth();

-- 5. The cleaning triggers added by the review -----------------------------------------------------------------
insert into public.account_managers (user_id, code, note) values (:'am', 'ZQHAAA1', 'Tema' || chr(8203) || ' market' || chr(7));
select is((select note from public.account_managers where user_id = :'am'), 'Tema market', 'invisible characters are removed from a manager note');
insert into public.shop_referrals (business_id, account_manager_id, source, heard_from) values (:'biz', :'am', 'admin', chr(8238) || 'Ama, 024 555 0101 ');
select is((select heard_from from public.shop_referrals where business_id = :'biz'), 'Ama, 024 555 0101', 'a direction override is removed from "who told you"');
update public.account_managers set note = $$<script>alert(1)</script>$$ where user_id = :'am';
select is((select note from public.account_managers where user_id = :'am'), $$<script>alert(1)</script>$$, 'markup is kept as the text it is; the screen shows it as text');

select * from finish();
rollback;
