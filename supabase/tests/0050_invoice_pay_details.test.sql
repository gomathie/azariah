begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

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

select tests.create_user('zpd-owner@example.test') as owner \gset
select tests.create_user('zpd-staff@example.test') as staff \gset
select tests.create_user('zpd-other@example.test') as other \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zpd Visuals', 'services', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
insert into public.contacts (business_id, name) values (:'biz', 'Toyota Ghana') returning id as client \gset

-- Nothing saved yet ------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is(public.rpc_get_pay_details(:'biz') ->> 'bank_name', null, 'empty: no bank before anything is saved');

-- Saving bank and Mobile Money ------------------------------------------------------------------------------
select is(public.rpc_set_pay_details('88888888-0000-0000-0000-000000000001', :'biz',
  '  GCB Bank ', 'Wilford Visuals', '1234  5678 9012', 'Accra Central', '024 123 4567', 'Wilford M.') ->> 'account_number',
  '1234 5678 9012', 'save: the account number keeps single spaces');
select is(public.rpc_get_pay_details(:'biz') ->> 'bank_name', 'GCB Bank', 'save: the bank name is trimmed');
select is(public.rpc_get_pay_details(:'biz') ->> 'momo_number', '024 123 4567', 'save: the Mobile Money number is kept');

-- A repeat with the same operation id changes nothing ---------------------------------------------------------
select is(public.rpc_set_pay_details('88888888-0000-0000-0000-000000000001', :'biz',
  'Other Bank', 'X', '9999', null, null, null) ->> 'bank_name', 'GCB Bank', 'repeat: the first answer comes back');
select is(public.rpc_get_pay_details(:'biz') ->> 'bank_name', 'GCB Bank', 'repeat: nothing changed');
select tests.clear_auth();
select is((select count(*) from public.audit_events where business_id = :'biz' and action = 'business.pay_details_changed'), 1::bigint,
  'repeat: one audit row');
select ok(not exists (select 1 from public.audit_events where business_id = :'biz' and action = 'business.pay_details_changed'
  and data::text like '%1234%'), 'audit: the account number is not written in the log');

-- The checks ------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', 'GCB', null, '12345', null, null, null)$$,
  '22023', 'AZ_INVALID_INPUT', 'check: a bank needs the account name');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', null, null, null, 'Accra', null, null)$$,
  '22023', 'AZ_INVALID_INPUT', 'check: a branch alone is refused');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', 'GCB', 'Me', '12', null, null, null)$$,
  '22023', 'AZ_INVALID_INPUT', 'check: an account number needs at least four characters');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', null, null, null, null, 'call me', null)$$,
  '22023', 'AZ_INVALID_INPUT', 'check: a Mobile Money number must look like a number');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', null, null, null, null, null, 'Ama')$$,
  '22023', 'AZ_INVALID_INPUT', 'check: a Mobile Money name needs a number');
select is(public.rpc_get_pay_details(:'biz') ->> 'bank_name', 'GCB Bank', 'check: a refused save leaves the details as they were');

-- Who may save ----------------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select is(public.rpc_get_pay_details(:'biz') ->> 'bank_name', 'GCB Bank', 'staff: can read the details');
select throws_ok($$select public.rpc_set_pay_details(gen_random_uuid(), '$$ || :'biz' || $$', null, null, null, null, '0244', null)$$,
  null, 'staff: cannot change them');
select tests.authenticate(:'other');
select throws_ok($$select public.rpc_get_pay_details('$$ || :'biz' || $$')$$, null, 'stranger: cannot read them');

-- On an invoice, not on a receipt ---------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 270000, 0, :'cash', :'client', null, 'Photography', null) ->> 'transaction_id') as inv_tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'inv_tx', 'invoice') ->> 'document_id') as inv \gset
select is(public.rpc_get_document(:'biz', :'inv') -> 'pay_to' ->> 'account_name', 'Wilford Visuals', 'invoice: shows the account name');
select is(public.rpc_get_document(:'biz', :'inv') -> 'pay_to' ->> 'momo_name', 'Wilford M.', 'invoice: shows the Mobile Money name');
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 1500, 1500, :'cash', null, null, 'Milk', null) ->> 'transaction_id') as rct_tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'rct_tx', 'receipt') ->> 'document_id') as rct \gset
select is(public.rpc_get_document(:'biz', :'rct') -> 'pay_to', 'null'::jsonb, 'receipt: no pay-to block');

-- A customer link to the invoice shows them (customer links are Premium) --------------------------------------
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
select tests.authenticate(:'owner');
select (public.rpc_share_document(gen_random_uuid(), :'biz', :'inv') ->> 'token') as token \gset
select tests.clear_auth();
set role anon;
select is(public.public_get_shared_document(:'token') -> 'pay_to' ->> 'bank_name', 'GCB Bank', 'link: the customer sees where to pay');
reset role;

-- An issued invoice shows the current details; clearing everything removes the block --------------------------
select tests.authenticate(:'owner');
select public.rpc_set_pay_details(gen_random_uuid(), :'biz', null, null, null, null, '055 000 1111', null);
select is(public.rpc_get_document(:'biz', :'inv') -> 'pay_to' ->> 'bank_name', null, 'change: the bank is gone from the issued invoice');
select is(public.rpc_get_document(:'biz', :'inv') -> 'pay_to' ->> 'momo_number', '055 000 1111', 'change: the new number shows');
select public.rpc_set_pay_details(gen_random_uuid(), :'biz', ' ', '', null, null, '', null);
select is(public.rpc_get_document(:'biz', :'inv') -> 'pay_to', 'null'::jsonb, 'clear: all blank removes the block');
select tests.clear_auth();
select is((select count(*) from public.business_pay_details where business_id = :'biz'), 0::bigint, 'clear: the row is deleted');

-- Closed to the API -----------------------------------------------------------------------------------------
select ok(not has_table_privilege('authenticated', 'public.business_pay_details', 'select')
          and not has_table_privilege('anon', 'public.business_pay_details', 'select'), 'table: no direct reads');
select ok(not has_function_privilege('anon', 'public.rpc_set_pay_details(uuid, uuid, text, text, text, text, text, text)', 'execute')
          and not has_function_privilege('anon', 'public.rpc_get_pay_details(uuid)', 'execute'), 'functions: closed to visitors');
select ok(not has_function_privilege('authenticated', 'public.document_pay_to(uuid, text)', 'execute')
          and not has_function_privilege('authenticated', 'public.pay_details_json(uuid)', 'execute'), 'helpers: closed to the API');

select * from finish();
rollback;
