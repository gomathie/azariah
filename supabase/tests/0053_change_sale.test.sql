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

-- 20261227000100: changing a saved sale. The old sale is undone and the corrected one recorded in one step.
select tests.create_user('zcs-owner@example.test') as owner \gset
select tests.create_user('zcs-staff@example.test') as staff \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zcs Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset
insert into public.contacts (business_id, name) values (:'biz', 'Abena') returning id as abena \gset

select tests.authenticate(:'owner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Milo tin', 0, 10) ->> 'id') as milo \gset
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now() - interval '1 day', 5500, 5500, :'cash', null, null, null, 'Morning', '[]', null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 2, 'unit_price_minor', 2500, 'stock_item_id', :'milo'),
                    jsonb_build_object('name', 'Bag', 'quantity', 1, 'unit_price_minor', 500))) ->> 'transaction_id') as old \gset
select public.rpc_issue_document(gen_random_uuid(), :'biz', :'old', 'receipt') as doc \gset

-- What the form reads ----------------------------------------------------------------------------------------------
select public.rpc_get_sale_for_change(:'biz', :'old') as sale \gset
select is(((:'sale')::jsonb ->> 'blocked'), null, 'read: a paid sale may be changed');
select is(jsonb_array_length((:'sale')::jsonb -> 'lines'), 2, 'read: the items come back');
select is(((:'sale')::jsonb ->> 'received_minor')::bigint, 5500::bigint, 'read: what was paid then');
select is(((:'sale')::jsonb ->> 'money_account_id')::uuid, :'cash'::uuid, 'read: into which account');
select is(((:'sale')::jsonb ->> 'description'), null, 'read: item names written as the description are not offered back');
select is(((:'sale')::jsonb ->> 'note'), 'Morning', 'read: the note comes back');

-- Change: three tins instead of two -------------------------------------------------------------------------------
select public.rpc_correct_sale('88888888-0000-0000-0000-000000000001', :'biz', :'old', 'Changed', now() - interval '1 day', 8000, 8000, :'cash',
  null, null, null, 'Morning',
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 3, 'unit_price_minor', 2500, 'stock_item_id', :'milo'),
                    jsonb_build_object('name', 'Bag', 'quantity', 1, 'unit_price_minor', 500))) as fix \gset
select ((:'fix')::jsonb ->> 'transaction_id') as new \gset
select tests.clear_auth();
select is((select status::text from public.transactions where id = :'old'), 'reversed', 'change: the old sale is undone');
select is((select note from public.transactions where reverses_transaction_id = :'old'), 'Changed', 'change: the undo says why');
select is((select amount_minor from public.transactions where id = :'new'), 8000::bigint, 'change: the corrected sale has the new total');
select is((select count(*) from public.sale_lines where transaction_id = :'new'), 2::bigint, 'change: its items are saved');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 7::numeric, 'change: stock shows three tins sold, not five');
select is((select sum(amount_minor)::bigint from public.money_movements where money_account_id = :'cash'), 8000::bigint, 'change: cash holds the new total once');
select is((select status from public.documents where id = ((:'doc')::jsonb ->> 'document_id')::uuid), 'void', 'change: the old receipt is cancelled');
select is(((:'fix')::jsonb ->> 'replaces_transaction_id')::uuid, :'old'::uuid, 'change: the answer names the sale it replaces');
select is((select count(*) from public.audit_events where business_id = :'biz' and action = 'sale.corrected'), 1::bigint, 'change: one audit row');

-- A retry changes nothing -------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is((public.rpc_correct_sale('88888888-0000-0000-0000-000000000001', :'biz', :'old', 'Changed', now(), 1, 1, :'cash') ->> 'transaction_id')::uuid,
  :'new'::uuid, 'repeat: the first answer comes back');
select tests.clear_auth();
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'sale' and status = 'posted'), 1::bigint, 'repeat: still one sale');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 7::numeric, 'repeat: stock moved once');

-- An undone sale cannot be changed again ----------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now(), 100, 100, %L)$$, :'biz', :'old', :'cash'),
  '%AZ_ALREADY_REVERSED%', 'refused: an undone sale');

-- A credit sale changed to part paid: the customer owes the new rest -----------------------------------------------
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 4000, 0, null, :'abena', null, 'Cloth', null) ->> 'transaction_id') as credit \gset
select ((public.rpc_correct_sale(gen_random_uuid(), :'biz', :'credit', 'Changed', now(), 3500, 1000, :'cash', :'abena', null, 'Cloth', null)) ->> 'transaction_id') as credit_new \gset
select tests.clear_auth();
select is(
  ((select coalesce(sum(r.amount_minor), 0) from public.receivables r where r.contact_id = :'abena' and r.status <> 'reversed')
   - (select coalesce(sum(ca.amount_minor), 0) from public.credit_allocations ca join public.receivables r on r.id = ca.receivable_id
      where r.contact_id = :'abena' and r.status <> 'reversed'))::bigint,
  2500::bigint, 'credit: Abena owes 2,500 after the change, not 4,000 more');
select is((select status from public.receivables where transaction_id = :'credit'), 'reversed', 'credit: the old debt is closed');

-- A later payment blocks the change until it is undone ---------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 3000, 0, null, :'kofi', null, 'Oil', null) ->> 'transaction_id') as owed \gset
select (public.rpc_record_collection(gen_random_uuid(), :'biz', now(), :'kofi', 1000, :'cash', null) ->> 'transaction_id') as paid \gset
select is((public.rpc_get_sale_for_change(:'biz', :'owed') ->> 'blocked'), 'has_payments', 'payments: the form is told why');
select throws_like(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now(), 2000, 0, null, %L)$$, :'biz', :'owed', :'kofi'),
  '%AZ_SALE_HAS_PAYMENTS%', 'payments: the change is refused');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'paid', 'Wrong customer');
select is((public.rpc_get_sale_for_change(:'biz', :'owed') ->> 'blocked'), null, 'payments: once the payment is undone, the sale may be changed');

-- Who may do it -------------------------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select is((public.rpc_get_sale_for_change(:'biz', :'owed') ->> 'amount_minor')::bigint, 3000::bigint, 'staff: may read the sale');
select throws_like(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now(), 2000, 0, null, %L)$$, :'biz', :'owed', :'kofi'),
  '%AZ_FORBIDDEN%', 'staff: may not change it');
select tests.clear_auth();
select ok(not has_function_privilege('anon', 'public.rpc_correct_sale(uuid, uuid, uuid, text, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text, bigint, numeric)', 'execute'), 'visitors: cannot change a sale');
select ok(not has_function_privilege('authenticated', 'public.sale_paid_later(uuid)', 'execute'), 'helper: closed to signed-in people');

select * from finish();
rollback;
