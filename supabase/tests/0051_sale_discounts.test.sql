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

select tests.create_user('zdc-owner@example.test') as owner \gset
select tests.create_user('zdc-free@example.test') as free \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zdc Premium Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.authenticate(:'free');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zdc Free Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as free_biz \gset
select id as free_cash from public.money_accounts where business_id = :'free_biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');

-- An amount discount on a typed sale -----------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_sale_with_items('77777777-0000-0000-0000-000000000001', :'biz', now(), 45000, 45000, :'cash',
  null, null, 'Party sound', null, '[]', null, '[]', 5000, null) ->> 'transaction_id') as tx \gset
select tests.clear_auth();
select is((select amount_minor from public.transactions where id = :'tx'), 45000::bigint, 'amount: the books keep the amount to pay');
select is((select subtotal_minor from public.sale_discounts where transaction_id = :'tx'), 50000::bigint, 'amount: the subtotal is kept');
select is((select discount_minor from public.sale_discounts where transaction_id = :'tx'), 5000::bigint, 'amount: the money off is kept');
select is((select percent from public.sale_discounts where transaction_id = :'tx'), null, 'amount: no percent');

-- A repeat stores nothing twice ----------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is((public.rpc_create_sale_with_items('77777777-0000-0000-0000-000000000001', :'biz', now(), 45000, 45000, :'cash',
  null, null, 'Party sound', null, '[]', null, '[]', 5000, null) ->> 'transaction_id'), :'tx', 'repeat: the same sale comes back');
select tests.clear_auth();
select is((select count(*) from public.sale_discounts where transaction_id = :'tx'), 1::bigint, 'repeat: one discount row');
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'sale'), 1::bigint, 'repeat: one sale');

-- A percent discount on items -------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 9000, 9000, :'cash', null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":2,"unit_price_minor":5000}]', 1000, 10) ->> 'transaction_id') as tx2 \gset
select tests.clear_auth();
select is((select percent from public.sale_discounts where transaction_id = :'tx2'), 10.00::numeric, 'percent: 10% is kept');
select is((select subtotal_minor from public.sale_discounts where transaction_id = :'tx2'), 10000::bigint, 'percent: the subtotal is the items total');

-- Rounding: 7.5% of 333 = 24.975, rounds to 25 ----------------------------------------------------------------------
select tests.authenticate(:'owner');
select lives_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 308, 308, '$$ || :'cash' || $$', null, null, 'Pens', null, '[]', null, '[]', 25, 7.5)$$,
  'percent: half away from zero (25 off 333 at 7.5%)');

-- What is refused ---------------------------------------------------------------------------------------------------
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 9000, 9000, '$$ || :'cash' || $$', null, null, null, null, '[]', null,
  '[{"name":"Rice","quantity":2,"unit_price_minor":5000}]', 500, null)$$, '22023', 'AZ_LINES_TOTAL', 'items: total must be amount plus discount');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 9000, 9000, '$$ || :'cash' || $$', null, null, 'X', null, '[]', null, '[]', 1200, 10)$$,
  '22023', 'AZ_DISCOUNT', 'percent: money off must match the percent');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 9000, 9000, '$$ || :'cash' || $$', null, null, 'X', null, '[]', null, '[]', 0, null)$$,
  '22023', 'AZ_DISCOUNT', 'zero: no discount of nothing');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 9000, 9000, '$$ || :'cash' || $$', null, null, 'X', null, '[]', null, '[]', null, 10)$$,
  '22023', 'AZ_DISCOUNT', 'percent alone: the money off is needed too');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 9000, 9000, '$$ || :'cash' || $$', null, null, 'X', null, '[]', null, '[]', 1000, 10.005)$$,
  '22023', 'AZ_DISCOUNT', 'percent: two decimals at most');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'biz' || $$', now(), 0, 0, '$$ || :'cash' || $$', null, null, 'X', null, '[]', null, '[]', 1000, null)$$,
  null, 'whole: a discount cannot take the amount to nothing');
select tests.clear_auth();
select is((select count(*) from public.sale_discounts where business_id = :'biz'), 3::bigint, 'refused: nothing extra stored');

-- Premium only --------------------------------------------------------------------------------------------------------
select tests.authenticate(:'free');
select throws_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'free_biz' || $$', now(), 900, 900, '$$ || :'free_cash' || $$', null, null, 'X', null, '[]', null, '[]', 100, null)$$,
  '42501', 'AZ_PLUS_REQUIRED', 'free plan: a discount is refused');
select lives_ok($$select public.rpc_create_sale_with_items(gen_random_uuid(), '$$ || :'free_biz' || $$', now(), 900, 900, '$$ || :'free_cash' || $$', null, null, 'X', null, '[]', null, '[]', null, null)$$,
  'free plan: a sale without a discount still saves');
select tests.clear_auth();
select is((select count(*) from public.sale_discounts where business_id = :'free_biz'), 0::bigint, 'free plan: no discount stored');

-- On the receipt and on a customer link ----------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx2', 'receipt') ->> 'document_id') as doc \gset
select is(public.rpc_get_document(:'biz', :'doc') -> 'discount' ->> 'discount_minor', '1000', 'receipt: shows the money off');
select is(public.rpc_get_document(:'biz', :'doc') -> 'discount' ->> 'subtotal_minor', '10000', 'receipt: shows the subtotal');
select is((public.rpc_get_document(:'biz', :'doc') ->> 'total_minor')::bigint, 9000::bigint, 'receipt: the total is the amount paid');
select is(jsonb_array_length(public.rpc_get_document(:'biz', :'doc') -> 'lines'), 1, 'receipt: still lists the items');
select (public.rpc_share_document(gen_random_uuid(), :'biz', :'doc') ->> 'token') as token \gset
select tests.clear_auth();
set role anon;
select is(public.public_get_shared_document(:'token') -> 'discount' ->> 'percent', '10.00', 'link: the customer sees 10%');
reset role;

-- Reports: discounts given on posted sales; undo takes it out ------------------------------------------------------------
select tests.authenticate(:'owner');
select is((public.rpc_report_sales(:'biz', current_date - 1, current_date + 1) ->> 'discount_minor')::bigint, 6025::bigint, 'report: three discounts');
select is((public.rpc_report_sales(:'biz', current_date - 1, current_date + 1) ->> 'total_minor')::bigint, 54308::bigint, 'report: sales are the amounts charged');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'tx', 'test');
select is((public.rpc_report_sales(:'biz', current_date - 1, current_date + 1) ->> 'discount_minor')::bigint, 1025::bigint, 'report: an undone sale drops its discount');
select tests.clear_auth();

-- Closed to the API -------------------------------------------------------------------------------------------------------
select ok(not has_table_privilege('authenticated', 'public.sale_discounts', 'select')
          and not has_table_privilege('anon', 'public.sale_discounts', 'select'), 'table: no direct reads');
select ok(not has_function_privilege('authenticated', 'public.document_discount(uuid)', 'execute'), 'helper: closed to the API');
select is((select count(*)::int from pg_proc where proname = 'rpc_create_sale_with_items'), 1, 'one sale function');

select * from finish();
rollback;
