begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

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

-- "Only a Plus member can hide 'Made with azariabooks.com'" (owner, 2026-12-14). A shop that hid the line
-- while it had Plus and then lost Plus shows the line again everywhere, without anyone changing the setting.

select tests.create_user('zfp-owner@example.test') as owner \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zfp Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset

-- Without Plus, asking to hide the line is not kept.
select public.rpc_save_branding(gen_random_uuid(), :'biz', null, '#aa3300', true);
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'false', 'no Plus: hiding the line is not kept');
select tests.clear_auth();
select is((select hide_footer from public.business_branding where business_id = :'biz'), false, 'no Plus: nothing hidden is stored');

-- With Plus (the team switches it on), the line can be hidden, on the document and on a customer link.
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
select tests.authenticate(:'owner');
select public.rpc_save_branding(gen_random_uuid(), :'biz', null, '#aa3300', true);
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'true', 'Plus: the line can be hidden');
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 1500, 1500, :'cash', null, null, 'Milk', null) ->> 'transaction_id') as tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx', 'receipt') ->> 'document_id') as doc \gset
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'hide_footer', 'true', 'Plus: the receipt hides the line');
select (public.rpc_share_document(gen_random_uuid(), :'biz', :'doc') ->> 'token') as token \gset
select tests.clear_auth();
set role anon;
select is(public.public_get_shared_document(:'token') -> 'branding' ->> 'hide_footer', 'true', 'Plus: the customer link hides the line');
reset role;

-- Plus ends: the line comes back on the settings, the receipt and the customer link.
update public.business_plus_switches set plus_on = false where business_id = :'biz';
select tests.authenticate(:'owner');
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'false', 'Plus ended: settings show the line as not hidden');
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'hide_footer', 'false', 'Plus ended: the receipt shows the line again');
select tests.clear_auth();
set role anon;
select is(public.public_get_shared_document(:'token') -> 'branding' ->> 'hide_footer', 'false', 'Plus ended: the customer link shows the line again');
reset role;

-- Saving the logo or colour without Plus does not keep the old choice either.
select tests.authenticate(:'owner');
select public.rpc_save_branding(gen_random_uuid(), :'biz', null, '#0f766e', true);
select tests.clear_auth();
select is((select hide_footer from public.business_branding where business_id = :'biz'), false, 'Plus ended: a new save stores the line as shown');

-- Plus back on: the shop chooses again; nothing is hidden until it does.
update public.business_plus_switches set plus_on = true where business_id = :'biz';
select tests.authenticate(:'owner');
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'false', 'Plus again: the line stays until the shop hides it again');
select public.rpc_save_branding(gen_random_uuid(), :'biz', null, '#0f766e', true);
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'hide_footer', 'true', 'Plus again: hiding works once chosen');
select tests.clear_auth();

-- The Plus check without membership is internal only.
select ok(not has_function_privilege('authenticated', 'public.shop_has_plus(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.shop_has_plus(uuid)', 'execute'), 'shop_has_plus is closed to the API');

select * from finish();
rollback;
