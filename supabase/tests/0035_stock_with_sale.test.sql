begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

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


select tests.create_user('zqs-super@example.test') as super \gset
select tests.create_user('zqs-owner@example.test') as owner \gset
select tests.create_user('zqs-staff@example.test') as staff \gset
select tests.create_user('zqs-other@example.test') as other \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);

select tests.authenticate(:'other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqs Other', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_other \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz_other'); set role authenticated;
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqs Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');

create or replace function tests.left_of(p_business uuid, p_item uuid) returns numeric language sql as $$
  select (r ->> 'quantity')::numeric from jsonb_array_elements(public.rpc_stock_list(p_business) -> 'items') r
  where (r ->> 'id')::uuid = p_item;
$$;
grant execute on all functions in schema tests to anon, authenticated;

-- While the Stock tool is off, a sale with items is still saved and nothing else happens ------------------------
select tests.authenticate(:'owner');
select ok((public.rpc_create_sale_with_items(gen_random_uuid(), :'biz', now(), 1000, 1000, :'cash', null, null, null, null,
  jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'quantity', 1))) ->> 'transaction_id') is not null,
  'tool off: the sale is saved');
select tests.clear_auth();
select is((select count(*) from public.stock_movements where business_id = :'biz'), 0::bigint, 'tool off: no stock moves');

select tests.authenticate(:'super');
select public.rpc_admin_set_business_feature(:'biz', 'stock', true);
select public.rpc_admin_set_business_feature(:'biz_other', 'stock', true);
select tests.authenticate(:'other');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz_other', null, 'Their oil', 0, 9) ->> 'id') as theirs \gset
select tests.authenticate(:'owner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Rice 5kg', 3, 10) ->> 'id') as rice \gset
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Sugar', 0, 2) ->> 'id') as sugar \gset
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Old soap', 0, 5) ->> 'id') as soap \gset
select public.rpc_remove_stock_item(gen_random_uuid(), :'biz', :'soap');

-- A sale takes its items off the shelf -------------------------------------------------------------------------
select tests.authenticate(:'staff');
select (public.rpc_create_sale_with_items('88888888-0000-0000-0000-000000000001', :'biz', now(), 5000, 5000, :'cash', null, null, null, null,
  jsonb_build_array(jsonb_build_object('id', :'rice', 'quantity', 4), jsonb_build_object('id', :'sugar', 'quantity', 5),
                    jsonb_build_object('id', :'soap', 'quantity', 1), jsonb_build_object('id', :'theirs', 'quantity', 2))) ->> 'transaction_id') as tx \gset
select is(tests.left_of(:'biz', :'rice'), 6::numeric, 'sale: 4 of 10 sold leaves 6');
select is(tests.left_of(:'biz', :'sugar'), 0::numeric, 'sale: selling 5 when the book says 2 stops at zero, and the sale is not refused');
select is((public.rpc_create_sale_with_items('88888888-0000-0000-0000-000000000001', :'biz', now(), 5000, 5000, :'cash', null, null, null, null,
  jsonb_build_array(jsonb_build_object('id', :'rice', 'quantity', 4))) ->> 'transaction_id')::uuid, :'tx'::uuid, 'replay: the same sale sent twice is one sale');
select is(tests.left_of(:'biz', :'rice'), 6::numeric, 'replay: stock is not taken twice');
select is((public.rpc_stock_list(:'biz') ->> 'low_count')::int, 1, 'sale: sugar at zero is running low');
select tests.clear_auth();
select is((select count(*) from public.stock_movements where transaction_id = :'tx'), 2::bigint, 'sale: a removed item and another shop''s item are passed over');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'theirs'), 9::numeric, 'isolation: another shop''s stock is untouched');
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'sale'), 2::bigint, 'two sales in the book, not three');

-- A bad list is refused before anything is saved ---------------------------------------------------------------
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[{"id":"x","quantity":1}]')$$, :'biz', :'cash'), '%AZ_INVALID_INPUT%', 'a line without a real item id is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '[{"id":"%s","quantity":0}]')$$, :'biz', :'cash', :'rice'), '%AZ_INVALID_INPUT%', 'a quantity of zero is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, null, null, '{"id":1}')$$, :'biz', :'cash'), '%AZ_INVALID_INPUT%', 'a list that is not a list is refused');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 0, 0, %L, null, null, null, null, '[]')$$, :'biz', :'cash'), '%AZ_INVALID_AMOUNT%', 'the sale keeps its own rules');
select throws_like(format($$select public.rpc_create_sale_with_items(gen_random_uuid(), %L, now(), 100, 100, null, null, null, null, null, '[]')$$, :'biz_other'), '%AZ_%', 'another shop cannot be sold from');
select tests.clear_auth();
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'sale'), 2::bigint, 'a refused list saves no sale');

-- Undoing the sale puts back what it took ----------------------------------------------------------------------
select tests.authenticate(:'owner');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'tx', 'Wrong entry');
select is(tests.left_of(:'biz', :'rice'), 10::numeric, 'undo: the 4 rice are back');
select is(tests.left_of(:'biz', :'sugar'), 2::numeric, 'undo: only the 2 sugar that were taken come back, not 5');
select is((select (r ->> 'sold_30d')::numeric from jsonb_array_elements(public.rpc_stock_list(:'biz') -> 'items') r where (r ->> 'id')::uuid = :'rice'), 0::numeric, 'undo: the undone sale no longer counts as sold');

select * from finish();
rollback;
