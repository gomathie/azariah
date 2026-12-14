begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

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

select tests.create_user('zsl-owner@example.test') as owner \gset
select tests.create_user('zsl-staff@example.test') as staff \gset
select tests.create_user('zsl-basic@example.test') as basic \gset

-- A shop with Plus (so the Stock tool is on) and a basic shop without it.
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsl Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.authenticate(:'basic');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsl Basic', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as basic_biz \gset
select id as basic_cash from public.money_accounts where business_id = :'basic_biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');

-- Lines are saved with their amounts --------------------------------------------------------------------------
select tests.authenticate(:'basic');
select (public.rpc_create_sale_with_items('99999999-0000-0000-0000-000000000001', :'basic_biz', now(), 73000, 73000, :'basic_cash',
  null, null, null, null, '[]', null,
  '[{"name":"Rice 5 kg","quantity":2,"unit_price_minor":25000},{"name":"Sugar","quantity":1,"unit_price_minor":23000}]') ->> 'transaction_id') as tx \gset
select tests.clear_auth();
select is((select count(*) from public.sale_lines where transaction_id = :'tx'), 2::bigint, 'lines: a basic shop saves two lines');
select is((select array_agg(line_minor order by position) from public.sale_lines where transaction_id = :'tx'), array[50000, 23000]::bigint[], 'lines: each line is quantity times price');
select is((select description from public.transactions where id = :'tx'), 'Rice 5 kg, Sugar', 'lines: with no description the item names become it');
select is((select business_id from public.sale_lines where transaction_id = :'tx' limit 1), :'basic_biz'::uuid, 'lines: they belong to the shop that sold');

-- A retried save stores nothing twice -------------------------------------------------------------------------
select tests.authenticate(:'basic');
select is((public.rpc_create_sale_with_items('99999999-0000-0000-0000-000000000001', :'basic_biz', now(), 73000, 73000, :'basic_cash',
  null, null, null, null, '[]', null,
  '[{"name":"Rice 5 kg","quantity":2,"unit_price_minor":25000},{"name":"Sugar","quantity":1,"unit_price_minor":23000}]') ->> 'transaction_id')::uuid,
  :'tx'::uuid, 'repeat: the same operation id gives the same sale');
select tests.clear_auth();
select is((select count(*) from public.sale_lines where transaction_id = :'tx'), 2::bigint, 'repeat: still two lines');
select is((select count(*) from public.transactions where business_id = :'basic_biz' and kind = 'sale'), 1::bigint, 'repeat: one sale in the book');

-- Half quantities round the same way as the app ---------------------------------------------------------------
select tests.authenticate(:'basic');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'basic_biz', now(), 500, 500, :'basic_cash',
  null, null, 'Cloth', null, '[]', null,
  '[{"name":"Cloth","quantity":1.5,"unit_price_minor":333}]') ->> 'transaction_id') as tx_round \gset
select tests.clear_auth();
select is((select line_minor from public.sale_lines where transaction_id = :'tx_round'), 500::bigint, 'round: 1.5 x 333 is 500 (499.5 rounds up)');
select is((select description from public.transactions where id = :'tx_round'), 'Cloth', 'round: a typed description is kept');

-- Lines that do not add up, or are not lines, are refused before anything is saved ------------------------------
select tests.authenticate(:'basic');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 70000, 70000, %L, null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":2,"unit_price_minor":25000},{"name":"Sugar","quantity":1,"unit_price_minor":23000}]')$$, :'basic_biz', :'basic_cash'),
  '%AZ_LINES_TOTAL%', 'total: lines of 73000 on a sale of 70000 are refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '[{"name":"   ","quantity":1,"unit_price_minor":100}]')$$, :'basic_biz', :'basic_cash'), '%AZ_INVALID_INPUT%', 'bad: a blank name is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":0,"unit_price_minor":100}]')$$, :'basic_biz', :'basic_cash'), '%AZ_INVALID_INPUT%', 'bad: a quantity of zero is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":1,"unit_price_minor":0}]')$$, :'basic_biz', :'basic_cash'), '%AZ_INVALID_INPUT%', 'bad: a price of zero is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":1.005,"unit_price_minor":100}]')$$, :'basic_biz', :'basic_cash'), '%AZ_INVALID_INPUT%', 'bad: three decimals in a quantity are refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '{"name":"Rice"}')$$, :'basic_biz', :'basic_cash'), '%AZ_INVALID_INPUT%', 'bad: lines that are not a list are refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 5100, 5100, %L, null, null, null, null, '[]', null, %L)$$,
  :'basic_biz', :'basic_cash', (select jsonb_agg(jsonb_build_object('name', 'Item ' || g, 'quantity', 1, 'unit_price_minor', 100)) from generate_series(1, 51) g)),
  '%AZ_INVALID_INPUT%', 'bad: 51 lines are refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[]', null,
  '[{"name":"%s","quantity":1,"unit_price_minor":100}]')$$, :'basic_biz', :'basic_cash', repeat('a', 81)), '%AZ_INVALID_INPUT%', 'bad: a name of 81 characters is refused');
select tests.clear_auth();
select is((select count(*) from public.transactions where business_id = :'basic_biz' and kind = 'sale'), 2::bigint, 'bad: a refused save adds no sale');

-- Stock: off in a basic shop, on with Plus ------------------------------------------------------------------------
select tests.authenticate(:'basic');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'basic_biz', now(), 200, 200, :'basic_cash', null, null, null, null, '[]', null,
  jsonb_build_array(jsonb_build_object('name', 'Soap', 'quantity', 2, 'unit_price_minor', 100, 'stock_item_id', gen_random_uuid()))) ->> 'transaction_id') as tx_off \gset
select tests.clear_auth();
select is((select stock_item_id from public.sale_lines where transaction_id = :'tx_off'), null::uuid, 'stock off: an item that is not the shop''s is not linked');
select is((select count(*) from public.stock_movements where business_id = :'basic_biz'), 0::bigint, 'stock off: nothing moves');

select tests.authenticate(:'owner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Milo tin', 0, 10) ->> 'id') as milo \gset
select is((public.rpc_set_stock_price('99999999-0000-0000-0000-0000000000a1', :'biz', :'milo', 2500) ->> 'price_minor')::bigint, 2500::bigint, 'price: the owner sets a selling price');
select is((public.rpc_set_stock_price('99999999-0000-0000-0000-0000000000a1', :'biz', :'milo', 9999) ->> 'price_minor')::bigint, 2500::bigint, 'price: a repeat gives the first answer');
select is((select (r ->> 'price_minor')::bigint from jsonb_array_elements(public.rpc_stock_list(:'biz') -> 'items') r where (r ->> 'id')::uuid = :'milo'), 2500::bigint, 'price: the stock list shows it');
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_set_stock_price(gen_random_uuid(), %L, %L, 100)$$, :'biz', :'milo'), '%AZ_%', 'price: staff cannot set it');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 5000, 5000, :'cash', null, null, null, null, '[]', null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 2, 'unit_price_minor', 2500, 'stock_item_id', :'milo'))) ->> 'transaction_id') as tx_stock \gset
select tests.clear_auth();
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 8::numeric, 'stock on: a line from stock takes 2 of 10 off the shelf');
select tests.authenticate(:'owner');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'tx_stock', 'Wrong entry');
select tests.clear_auth();
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 10::numeric, 'stock on: undoing the sale puts them back');

-- Invoices and receipts carry the lines ---------------------------------------------------------------------------
select tests.authenticate(:'basic');
select (public.rpc_issue_document(gen_random_uuid(), :'basic_biz', :'tx', 'receipt') ->> 'document_id') as doc \gset
select is(jsonb_array_length(public.rpc_get_document(:'basic_biz', :'doc') -> 'lines'), 2, 'document: a receipt has the two lines');
select is((public.rpc_get_document(:'basic_biz', :'doc') -> 'lines' -> 0 ->> 'line_minor')::bigint, 50000::bigint, 'document: the first line is Rice at 50000');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'basic_biz', now(), 900, 900, :'basic_cash', null, null, 'Plain sale', null) ->> 'transaction_id') as tx_plain \gset
select (public.rpc_issue_document(gen_random_uuid(), :'basic_biz', :'tx_plain', 'receipt') ->> 'document_id') as doc_plain \gset
select is(public.rpc_get_document(:'basic_biz', :'doc_plain') -> 'lines', '[]'::jsonb, 'document: a sale without lines has an empty list');

-- The table is closed to the API ------------------------------------------------------------------------------------
select throws_ok('select count(*) from public.sale_lines', '42501', null, 'closed: a signed-in person cannot read the table');
select tests.clear_auth();
set role anon;
select throws_ok(format('select public.rpc_set_stock_price(gen_random_uuid(), %L, %L, 100)', :'biz', :'milo'), '42501', null, 'closed: a visitor cannot set a price');
reset role;

select * from finish();
rollback;
