begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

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
select tests.create_user('share-owner@example.test') as uid \gset
select tests.create_user('share-stranger@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Sunrise Mini Mart', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as momo from public.money_accounts where business_id = :'biz' and type = 'mobile_money' \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 24500, 24500, :'momo', null, null, 'Rice and oil', null) ->> 'transaction_id') as tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx', 'receipt') ->> 'document_id') as doc \gset
select tests.clear_auth();

select tests.create_user('share-other-owner@example.test') as uid_b \gset
select tests.authenticate(:'uid_b');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Other Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_b \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz_b'); set role authenticated;
select tests.clear_auth();

-- The table itself is closed to everyone but the functions.
select ok(not has_table_privilege('authenticated', 'public.document_shares', 'select'), 'shares table closed to members');
select ok(not has_table_privilege('anon', 'public.document_shares', 'select'), 'shares table closed to anon');

select tests.authenticate(:'uid');
select is(public.rpc_get_document_share(:'biz', :'doc') ->> 'token', null, 'no link at first');

-- Payments off: every shop has Plus, so sharing works.
select (public.rpc_share_document('cccc0000-0000-0000-0000-000000000001', :'biz', :'doc') ->> 'token') as token \gset
select ok(:'token' ~ '^[A-Za-z0-9_-]{22}$', 'link code is 22 URL-safe characters');
select is(public.rpc_share_document(gen_random_uuid(), :'biz', :'doc') ->> 'token', :'token', 'sharing again returns the same active link');
select is(public.rpc_get_document_share(:'biz', :'doc') ->> 'token', :'token', 'members can see the active link');
select tests.clear_auth();

-- Anyone with the code sees the document, display fields only.
set local role anon;
select is(public.public_get_shared_document(:'token') ->> 'display_number', 'RCT-0001', 'anon reads the shared receipt');
select is(public.public_get_shared_document(:'token') ->> 'paid_into', 'Mobile Money', 'shared receipt shows paid into');
select ok(not (public.public_get_shared_document(:'token') ? 'document_id'), 'no document id exposed');
select ok(not (public.public_get_shared_document(:'token') ? 'transaction_id'), 'no transaction id exposed');
select is(public.public_get_shared_document('RCT-0001'), null, 'a document number is not a link');
select is(public.public_get_shared_document('AAAAAAAAAAAAAAAAAAAAAA'), null, 'a made-up code finds nothing');
select is(public.public_get_shared_document(null), null, 'no code finds nothing');
select throws_like($$select public.rpc_share_document(gen_random_uuid(), gen_random_uuid(), gen_random_uuid())$$, '%permission denied%', 'anon cannot share');
reset role;

-- Someone from another shop can neither see nor share nor stop this shop's links.
select tests.authenticate(:'uid_other');
select throws_like(format($$select public.rpc_get_document_share(%L, %L)$$, :'biz', :'doc'), '%AZ_FORBIDDEN%', 'stranger cannot see the link');
select throws_like(format($$select public.rpc_share_document(gen_random_uuid(), %L, %L)$$, :'biz', :'doc'), '%AZ_FORBIDDEN%', 'stranger cannot share');
select throws_like(format($$select public.rpc_stop_sharing_document(gen_random_uuid(), %L, %L)$$, :'biz', :'doc'), '%AZ_FORBIDDEN%', 'stranger cannot stop');
select tests.clear_auth();

-- A member of another shop cannot share this document through their own shop.
select tests.authenticate(:'uid_b');
select throws_like(format($$select public.rpc_share_document(gen_random_uuid(), %L, %L)$$, :'biz_b', :'doc'), '%AZ_NOT_FOUND%', 'document of another shop not found');
select tests.clear_auth();

-- Stop sharing: the link dies, and sharing again makes a new code.
select tests.authenticate(:'uid');
select is(public.rpc_stop_sharing_document(gen_random_uuid(), :'biz', :'doc') ->> 'stopped', 'true', 'link stopped');
select tests.clear_auth();
set local role anon;
select is(public.public_get_shared_document(:'token'), null, 'a stopped link shows nothing');
reset role;
select tests.authenticate(:'uid');
select is(public.rpc_get_document_share(:'biz', :'doc') ->> 'token', null, 'no active link after stopping');
select (public.rpc_share_document(gen_random_uuid(), :'biz', :'doc') ->> 'token') as token2 \gset
select isnt(:'token2'::text, :'token'::text, 'sharing again makes a new code');
select tests.clear_auth();

-- Payments on and no paid time: sharing needs Plus; stopping does not.
update public.billing_settings set payments_on = true;
delete from public.business_entitlements where business_id = :'biz';
select tests.authenticate(:'uid');
select throws_like(format($$select public.rpc_share_document(gen_random_uuid(), %L, %L)$$, :'biz', (select id from public.documents where business_id = :'biz' limit 1)), '%AZ_PLUS_REQUIRED%', 'without Plus, no new link');
select is(public.rpc_stop_sharing_document(gen_random_uuid(), :'biz', :'doc') ->> 'stopped', 'true', 'without Plus, a link can still be stopped');
select tests.clear_auth();

-- Every share and stop is audited.
select is((select count(*)::int from public.audit_events where business_id = :'biz' and action in ('document.shared', 'document.share_stopped')), 4, 'shares and stops are audited');

select * from finish();
rollback;
