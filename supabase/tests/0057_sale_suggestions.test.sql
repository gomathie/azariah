begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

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

-- 20261231000100: words offered under "What did you sell?".
select tests.create_user('zsg-owner@example.test') as owner \gset
select tests.create_user('zsg-other@example.test') as otherowner \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsg Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset

select is(has_function_privilege('anon', 'public.rpc_sale_suggestions(uuid)', 'execute'), false, 'visitors cannot ask');

select tests.authenticate(:'owner');
select is(public.rpc_sale_suggestions(:'biz'), '[]'::jsonb, 'a new shop has no suggestions');
select public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '3 hours', 500, 500, :'cash', null, null, 'Bread', null) as a \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '2 hours', 500, 500, :'cash', null, null, ' bread ', null) as b \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '1 hour', 900, 900, :'cash', null, null, 'Wrong thing', null) as c \gset
select public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 700, 700, :'cash', null, null, null, null,
  p_lines => '[{"name":"Eggs","quantity":7,"unit_price_minor":100}]'::jsonb) as d \gset
select is((select count(*)::int from jsonb_array_elements_text(public.rpc_sale_suggestions(:'biz')) w where lower(w) = 'bread'), 1,
  'the same words in another case are offered once');
select ok(public.rpc_sale_suggestions(:'biz') ? 'Eggs', 'item names are offered');
select ok(public.rpc_sale_suggestions(:'biz') ? 'Wrong thing', 'a posted sale is offered');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', (:'c'::jsonb ->> 'transaction_id')::uuid, 'mistake') as r \gset
select ok(not public.rpc_sale_suggestions(:'biz') ? 'Wrong thing', 'an undone sale is not');
select tests.clear_auth();

insert into public.stock_items (business_id, name) select :'biz', 'Shelf item ' || n from generate_series(1, 12) n;
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_sale_suggestions(:'biz')), 2, 'without Stock the shelf is not offered');
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_sale_suggestions(:'biz')), 8, 'never more than eight');
select ok((select bool_and(lower(w) in ('bread', 'eggs')) from (select public.rpc_sale_suggestions(:'biz') ->> i as w from generate_series(0, 1) i) x),
  'what was sold comes before the shelf');
select tests.clear_auth();

select tests.authenticate(:'otherowner');
select throws_ok(format('select public.rpc_sale_suggestions(%L)', :'biz'), null, null, 'another person''s shop is refused');
select tests.clear_auth();
select * from finish();
rollback;
