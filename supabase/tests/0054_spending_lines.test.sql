begin;
create extension if not exists pgtap with schema extensions;
select plan(34);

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

-- 20261228000100: lines on spending. Stock purchase lines add to the shelf and keep the buying price.
select tests.create_user('zsl-owner@example.test') as owner \gset
select tests.create_user('zsl-staff@example.test') as staff \gset
select tests.create_user('zsl-other@example.test') as otherowner \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsl Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
select tests.authenticate(:'otherowner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsl Other', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as other \gset
select tests.clear_auth();
select tests.authenticate(:'staff');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zsl Pharm', 'pharmacy', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as pharm \gset
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test'), (:'other', true, 'test'), (:'pharm', true, 'test');
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select id as pcash from public.money_accounts where business_id = :'pharm' and type = 'cash' \gset
select id as buycat from public.categories where business_id = :'biz' and kind = 'stock_purchase' limit 1 \gset
select id as runcat from public.categories where business_id = :'biz' and kind = 'operating_expense' limit 1 \gset
select id as pbuycat from public.categories where business_id = :'pharm' and kind = 'stock_purchase' limit 1 \gset

select tests.authenticate(:'otherowner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'other', null, 'Other tin', 0, 0) ->> 'id') as otheritem \gset
select public.rpc_record_expense(gen_random_uuid(), :'other', now(), 100, (select id from public.money_accounts where business_id = :'other' and type = 'cash'),
  (select id from public.categories where business_id = :'other' and kind = 'operating_expense' limit 1), 'Other shop thing');
select tests.clear_auth();
select tests.authenticate(:'owner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Milo tin', 0, 0) ->> 'id') as milo \gset
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Old thing', 0, 0) ->> 'id') as gone \gset
select public.rpc_remove_stock_item(gen_random_uuid(), :'biz', :'gone');
select tests.clear_auth();
create or replace function tests.shelf(p_item uuid) returns numeric language sql as $$
  select coalesce(sum(quantity), 0) from public.stock_movements where item_id = p_item $$;
create or replace function tests.cost(p_item uuid) returns bigint language sql as $$
  select cost_minor from public.stock_items where id = p_item $$;

-- A stock purchase with a picked line and a typed line --------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_record_stock_purchase('77777777-0000-0000-0000-000000000001', :'biz', now(), 24500, :'cash', :'buycat', 'Restock', null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 12, 'unit_price_minor', 2000, 'stock_item_id', :'milo'),
                    jsonb_build_object('name', 'Bags', 'quantity', 1, 'unit_price_minor', 500))) ->> 'transaction_id') as buy1 \gset
select tests.clear_auth();
select is((select count(*) from public.expense_lines where transaction_id = :'buy1'), 2::bigint, 'purchase: both lines saved');
select is(tests.shelf(:'milo'), 12::numeric, 'purchase: 12 tins added to the shelf');
select is(tests.cost(:'milo'), 2000::bigint, 'purchase: the price of one becomes the buying price');
select is((select description from public.transactions where id = :'buy1'), 'Restock', 'purchase: the typed description is kept');

-- Retry changes nothing ---------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is((public.rpc_record_stock_purchase('77777777-0000-0000-0000-000000000001', :'biz', now(), 24500, :'cash', :'buycat', 'Restock', null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 12, 'unit_price_minor', 2000, 'stock_item_id', :'milo'),
                    jsonb_build_object('name', 'Bags', 'quantity', 1, 'unit_price_minor', 500))) ->> 'transaction_id')::uuid,
  :'buy1'::uuid, 'repeat: the first answer comes back');
select tests.clear_auth();
select is(tests.shelf(:'milo'), 12::numeric, 'repeat: the shelf is not added to twice');
select is((select count(*) from public.expense_lines where transaction_id = :'buy1'), 2::bigint, 'repeat: lines are not stored twice');

-- Refused and dropped links -----------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_ok(format($q$select public.rpc_record_stock_purchase(gen_random_uuid(), %L, now(), 24000, %L, %L, null, null,
  '[{"name":"Milo tin","quantity":12,"unit_price_minor":2000},{"name":"Bags","quantity":1,"unit_price_minor":500}]')$q$, :'biz', :'cash', :'buycat'),
  'AZ_LINES_TOTAL', 'lines that do not add up are refused');
select throws_ok(format($q$select public.rpc_record_expense(gen_random_uuid(), %L, now(), 100, %L, %L, null, null,
  '[{"name":"","quantity":1,"unit_price_minor":100}]')$q$, :'biz', :'cash', :'runcat'),
  'AZ_INVALID_INPUT', 'a line with no name is refused');
select (public.rpc_record_expense(gen_random_uuid(), :'biz', now(), 2000, :'cash', :'runcat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Transport', 'quantity', 2, 'unit_price_minor', 1000, 'stock_item_id', :'milo'))) ->> 'transaction_id') as run1 \gset
select (public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 1000, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Other tin', 'quantity', 1, 'unit_price_minor', 1000, 'stock_item_id', :'otheritem'))) ->> 'transaction_id') as buyother \gset
select (public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 1000, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Old thing', 'quantity', 1, 'unit_price_minor', 1000, 'stock_item_id', :'gone'))) ->> 'transaction_id') as buygone \gset
select tests.clear_auth();
select is((select stock_item_id from public.expense_lines where transaction_id = :'run1'), null, 'day-to-day: the stock link is dropped');
select is(tests.shelf(:'milo'), 12::numeric, 'day-to-day: no stock moves');
select is((select description from public.transactions where id = :'run1'), 'Transport', 'no description: the line names are used');
select is(tests.shelf(:'otheritem'), 0::numeric, 'another shop''s item: nothing moves');
select is(tests.shelf(:'gone'), 0::numeric, 'a removed item: nothing moves');
select is((select stock_item_id from public.expense_lines where transaction_id = :'buygone'), null, 'a removed item: the line is saved without a link');

-- Decimals, old call, staff -----------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 5000, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 2.5, 'unit_price_minor', 2000, 'stock_item_id', :'milo')));
select tests.clear_auth();
select is(tests.shelf(:'milo'), 14.5::numeric, 'a quantity of 2.5 adds 2.5');
select tests.authenticate(:'owner');
select lives_ok(format($q$select public.rpc_record_expense(gen_random_uuid(), %L, now(), 700, %L, %L, 'Water', null)$q$, :'biz', :'cash', :'runcat'),
  'an entry without lines, as an older phone sends it, still saves');
select tests.clear_auth();
select tests.authenticate(:'staff');
select (public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 2200, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 1, 'unit_price_minor', 2200, 'stock_item_id', :'milo'))) ->> 'transaction_id') as staffbuy \gset
select is((((public.rpc_stock_list(:'biz') -> 'items') -> 0) ? 'cost_minor'), true, 'staff: the stock list carries the buying price');
select tests.clear_auth();
select is(tests.cost(:'milo'), 2200::bigint, 'staff: a purchase updates the buying price');
select is(tests.shelf(:'milo'), 15.5::numeric, 'staff: the purchase adds to the shelf');

-- Pharmacy: stock comes in through Receive, never through spending --------------------------------------------------
select tests.authenticate(:'staff');
select (public.rpc_save_stock_item(gen_random_uuid(), :'pharm', null, 'Paracetamol', 0, 0) ->> 'id') as para \gset
select public.rpc_record_stock_purchase(gen_random_uuid(), :'pharm', now(), 1000, :'pcash', :'pbuycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Paracetamol', 'quantity', 10, 'unit_price_minor', 100, 'stock_item_id', :'para')));
select tests.clear_auth();
select is(tests.shelf(:'para'), 0::numeric, 'pharmacy: a purchase moves no stock');

-- Undo --------------------------------------------------------------------------------------------------------------
-- Undo the staff purchase (1 at 2200): the shelf loses 1 and the cost goes back to 2000.
select tests.authenticate(:'owner');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'staffbuy', 'Wrong');
select tests.clear_auth();
select is(tests.shelf(:'milo'), 14.5::numeric, 'undo: the purchase is taken back off the shelf');
select is(tests.cost(:'milo'), 2000::bigint, 'undo: the old buying price comes back');
select is((select count(*) from public.stock_movements where item_id = :'milo' and kind = 'purchase_undone'), 1::bigint, 'undo: recorded as a purchase undone');

-- A typo purchase, then a later purchase; undoing the typo leaves the later price.
select tests.authenticate(:'owner');
select (public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 20000, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 1, 'unit_price_minor', 20000, 'stock_item_id', :'milo'))) ->> 'transaction_id') as typo \gset
select public.rpc_record_stock_purchase(gen_random_uuid(), :'biz', now(), 2500, :'cash', :'buycat', null, null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 1, 'unit_price_minor', 2500, 'stock_item_id', :'milo')));
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'typo', 'Typo');
select tests.clear_auth();
select is(tests.cost(:'milo'), 2500::bigint, 'undo: a later purchase''s price stays');

-- Sell 20, then undo the first purchase of 12: the shelf may go below zero, and it is not counted as sold.
select tests.authenticate(:'owner');
select ((public.rpc_stock_list(:'biz') -> 'items') -> 0 ->> 'sold_30d') as sold_before \gset
select public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 40000, 40000, :'cash', null, null, null, null, '[]', null,
  jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 15.5, 'unit_price_minor', 2000, 'stock_item_id', :'milo'),
                    jsonb_build_object('name', 'Extra', 'quantity', 1, 'unit_price_minor', 9000)));
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'buy1', 'Returned');
select (select (i ->> 'sold_30d')::numeric from jsonb_array_elements(public.rpc_stock_list(:'biz') -> 'items') i where i ->> 'id' = :'milo') as sold_after \gset
select tests.clear_auth();
select is(tests.shelf(:'milo'), -12::numeric, 'undo after selling: exactly 12 come off, below zero if need be');
select is(:'sold_after'::numeric, 15.5::numeric, 'undo after selling: an undone purchase does not count as sold');

-- Reading the lines, recent descriptions, possible double -----------------------------------------------------------
select tests.authenticate(:'staff');
select is(jsonb_array_length(public.rpc_expense_lines(:'biz', :'buy1')), 2, 'lines: any member can read them');
select is((public.rpc_recent_expense_descriptions(:'biz') -> 0 ->> 'description'), 'Milo tin', 'recent: newest description first');
select tests.clear_auth();
select tests.authenticate(:'otherowner');
select is(jsonb_array_length(public.rpc_recent_expense_descriptions(:'other')), 1, 'recent: only this shop''s spending');
select tests.clear_auth();
select tests.authenticate(:'owner');
select is((public.rpc_possible_double_expense(:'biz', 700, ' water ') ->> 'found')::boolean, true, 'double: same amount and words within the hour are found');
select is((public.rpc_possible_double_expense(:'biz', 701, 'Water') ->> 'found')::boolean, false, 'double: a different amount is not');
select tests.clear_auth();

-- Who may call ------------------------------------------------------------------------------------------------------
select is(has_function_privilege('anon', 'public.rpc_record_stock_purchase(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)', 'execute')
  or has_function_privilege('anon', 'public.rpc_record_expense(uuid, uuid, timestamptz, bigint, uuid, uuid, text, text, jsonb)', 'execute')
  or has_function_privilege('anon', 'public.rpc_expense_lines(uuid, uuid)', 'execute')
  or has_function_privilege('anon', 'public.rpc_recent_expense_descriptions(uuid)', 'execute')
  or has_function_privilege('anon', 'public.rpc_possible_double_expense(uuid, bigint, text)', 'execute'), false, 'visitors cannot call the new functions');
select is(has_function_privilege('authenticated', 'public.save_expense_lines(uuid, uuid, public.transaction_kind, jsonb)', 'execute')
  or has_table_privilege('authenticated', 'public.expense_lines', 'select'), false, 'the helper and the table stay closed');

select * from finish();
rollback;
