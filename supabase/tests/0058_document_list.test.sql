begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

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

-- 20270101000100: the Invoices and Receipts lists beside Reports.
select tests.create_user('zdl-owner@example.test') as owner \gset
select tests.create_user('zdl-other@example.test') as otherowner \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zdl Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
insert into public.contacts (business_id, name) values (:'biz', 'Kofi 100% Mensah') returning id as kofi \gset
insert into public.contacts (business_id, name) values (:'biz', 'Abena') returning id as abena \gset

select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '3 days', 10000, 0, null, :'kofi', null, 'Rice', null) ->> 'transaction_id') as t1 \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '2 days', 8000, 3000, :'cash', :'abena', null, 'Oil', null) ->> 'transaction_id') as t2 \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '1 day', 5000, 5000, :'cash', :'abena', null, 'Soap', null) ->> 'transaction_id') as t3 \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 2000, :'cash', :'abena', null, 'Salt', null) ->> 'transaction_id') as t4 \gset
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'t1', 'invoice');
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'t2', 'invoice');
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'t3', 'invoice');
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'t4', 'invoice');
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'t2', 'receipt');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'t4', 'Mistake');

create or replace function tests.numbers(p_list jsonb) returns text language sql as $$
  select coalesce(string_agg(r ->> 'display_number', ',' order by n), '')
  from jsonb_array_elements(p_list -> 'rows') with ordinality as x(r, n);
$$;

select is(has_function_privilege('anon', 'public.rpc_list_documents(uuid, text, text, text, jsonb, integer)', 'execute'), false, 'visitors cannot ask');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice')), 'INV-0004,INV-0003,INV-0002,INV-0001', 'every invoice, newest first');
select is(public.rpc_list_documents(:'biz', 'invoice') ->> 'more', 'false', 'nothing more to show');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'receipt')), 'RCT-0001', 'receipts have their own list');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'unpaid')), 'INV-0002,INV-0001', 'not paid holds part paid too, and no cancelled one');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'paid')), 'INV-0003', 'paid holds no cancelled one');
select is(public.rpc_list_documents(:'biz', 'invoice') #>> '{rows,2,left_minor}', '5000', 'what is left on a part-paid one');
select is(public.rpc_list_documents(:'biz', 'invoice') #>> '{rows,0,status}', 'void', 'a cancelled one says so');

select public.rpc_record_collection(gen_random_uuid(), :'biz', now(), 10000, :'cash', :'kofi', null);
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'unpaid')), 'INV-0002', 'an invoice paid later leaves Not paid');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'paid')), 'INV-0003,INV-0001', 'and is under Paid');

select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'all', ' KOFI ')), 'INV-0001', 'search by customer, any letter case');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'all', '0003')), 'INV-0003', 'search by number');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'all', '%')), 'INV-0001', 'a percent sign is only a character');

select public.rpc_list_documents(:'biz', 'invoice', 'all', null, null, 3) as first \gset
select is((:'first')::jsonb ->> 'more', 'true', 'a full page says there is more');
select is(tests.numbers(public.rpc_list_documents(:'biz', 'invoice', 'all', null, (:'first')::jsonb #> '{rows,2}', 3)), 'INV-0001', 'the next page starts after the last row');
select throws_ok(format('select public.rpc_list_documents(%L, %L, %L)', :'biz', 'invoice', 'odd'), 'AZ_INVALID_INPUT');

select tests.authenticate(:'otherowner');
select throws_ok(format('select public.rpc_list_documents(%L, %L)', :'biz', 'invoice'), 'AZ_FORBIDDEN');

select * from finish();
rollback;
