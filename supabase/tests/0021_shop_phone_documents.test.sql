begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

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
select tests.create_user('docphone-owner@example.test') as uid \gset
select tests.create_user('docphone-stranger@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Sunrise Mini Mart', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as momo from public.money_accounts where business_id = :'biz' and type = 'mobile_money' \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset
select tests.authenticate(:'uid');

-- A shop starts with no phone; documents then show none.
select is((select phone from public.businesses where id = :'biz'), null, 'new shop: no phone');

-- Part-paid sale into Mobile Money, and an unpaid sale.
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 15000, 10000, :'momo', :'kofi', null, 'Cement', null) ->> 'transaction_id') as tx_part \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 0, null, :'kofi', null, 'Rice', null) ->> 'transaction_id') as tx_unpaid \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx_part', 'invoice') ->> 'document_id') as doc_part \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx_unpaid', 'invoice') ->> 'document_id') as doc_unpaid \gset

select is(public.rpc_get_document(:'biz', :'doc_part') ->> 'paid_into', 'Mobile Money', 'part paid: paid into Mobile Money');
select is(public.rpc_get_document(:'biz', :'doc_unpaid') ->> 'paid_into', null, 'unpaid: paid into is empty');
select is(public.rpc_get_document(:'biz', :'doc_part') ->> 'business_phone', null, 'no phone yet: none on the document');

-- The new fields leave the stored amounts as they were.
select is(public.rpc_get_document(:'biz', :'doc_part') ->> 'total_minor', '15000', 'amounts unchanged');

-- Setting the phone: trimmed, shown on documents, including ones issued earlier.
select public.rpc_set_business_phone('bbbb0000-0000-0000-0000-000000000001', :'biz', '  +233 24 123 4567 ');
select is((select phone from public.businesses where id = :'biz'), '+233 24 123 4567', 'phone saved, outer spaces dropped');
select is(public.rpc_get_document(:'biz', :'doc_part') ->> 'business_phone', '+233 24 123 4567', 'earlier document shows the phone');
select public.rpc_set_business_phone('bbbb0000-0000-0000-0000-000000000001', :'biz', '020 000 0000');
select is((select phone from public.businesses where id = :'biz'), '+233 24 123 4567', 'same request again changes nothing');

-- Not a phone number: refused, nothing changes.
select throws_like(
  format($$select public.rpc_set_business_phone(gen_random_uuid(), %L, 'call me <b>')$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'letters and tags refused'
);
select throws_like(
  format($$select public.rpc_set_business_phone(gen_random_uuid(), %L, '123456789012345678901234567890123')$$, :'biz'),
  '%AZ_INVALID_INPUT%', 'longer than 32 refused'
);

-- Blank clears it.
select public.rpc_set_business_phone(gen_random_uuid(), :'biz', '   ');
select is((select phone from public.businesses where id = :'biz'), null, 'blank clears the phone');

-- Shop people cannot change the column directly; only through the function.
select throws_like(
  format($$update public.businesses set phone = '0244' where id = %L$$, :'biz'),
  '%permission denied%', 'no direct update of phone'
);
select tests.clear_auth();

-- Someone from another shop cannot set this shop's phone.
select tests.authenticate(:'uid_other');
select throws_like(
  format($$select public.rpc_set_business_phone(gen_random_uuid(), %L, '0244000000')$$, :'biz'),
  '%AZ_FORBIDDEN%', 'stranger cannot set the phone'
);
select tests.clear_auth();

select ok(not has_function_privilege('anon', 'public.rpc_set_business_phone(uuid, uuid, text)', 'execute'), 'anon cannot execute');

select * from finish();
rollback;
