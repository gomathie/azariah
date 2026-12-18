begin;
create extension if not exists pgtap with schema extensions;
select plan(32);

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

-- 20261230000100: change spending, money received, moving money and owner's money; staff change their own of today.
select tests.create_user('zce-owner@example.test') as owner \gset
select tests.create_user('zce-staff@example.test') as staff \gset
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zce Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason) values (:'biz', true, 'test');
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');
insert into public.contacts (business_id, name) values (:'biz', 'Kofi') returning id as kofi \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select id as momo from public.money_accounts where business_id = :'biz' and type = 'mobile_money' \gset
select id as runcat from public.categories where business_id = :'biz' and kind = 'operating_expense' limit 1 \gset
select id as buycat from public.categories where business_id = :'biz' and kind = 'stock_purchase' limit 1 \gset
create or replace function tests.balance(p_account uuid) returns bigint language sql security definer as $$
  select coalesce(sum(amount_minor), 0)::bigint from public.money_movements where money_account_id = p_account $$;
create or replace function tests.owed(p_contact uuid) returns bigint language sql security definer as $$
  select coalesce(sum(left_minor), 0)::bigint from public.open_debts((select business_id from public.contacts where id = p_contact), p_contact) $$;

-- Owner changes day-to-day spending ------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_record_expense(gen_random_uuid(), :'biz', now(), 5000, :'cash', :'runcat', 'Transport') ->> 'transaction_id') as exp \gset
select public.rpc_get_entry_for_change(:'biz', :'exp') as got \gset
select is((:'got'::jsonb) ->> 'blocked', null, 'get: the owner may change spending');
select is((:'got'::jsonb) ->> 'money_account_id', :'cash', 'get: the account it was paid from');
select public.rpc_correct_entry('99999999-0000-0000-0000-000000000001', :'biz', :'exp', 'Changed',
  jsonb_build_object('kind', 'expense', 'occurred_at', now(), 'amount_minor', 3000, 'money_account_id', :'momo',
                     'category_id', :'runcat', 'description', 'Transport to market')) as fixed \gset
select tests.clear_auth();
select is((select status::text from public.transactions where id = :'exp'), 'reversed', 'change: the old entry is undone');
select is((select amount_minor from public.transactions where id = ((:'fixed'::jsonb) ->> 'transaction_id')::uuid), 3000::bigint, 'change: the new entry has the new amount');
select is(tests.balance(:'cash'), 0::bigint, 'change: cash gets the old money back');
select is(tests.balance(:'momo'), -3000::bigint, 'change: the new account pays');
select tests.authenticate(:'owner');
select is(public.rpc_correct_entry('99999999-0000-0000-0000-000000000001', :'biz', :'exp', 'Changed', '{}'::jsonb) ->> 'transaction_id',
  (:'fixed'::jsonb) ->> 'transaction_id', 'repeat: the first answer, nothing new');
select is(current_setting('azaria.changing', true), '', 'the marker is cleared after a change');
select tests.clear_auth();
select is((select count(*) from public.transactions where business_id = :'biz' and kind = 'expense'), 2::bigint, 'repeat: still two spending entries');

-- Spending becomes a stock purchase with an item from stock ---------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Milo tin', 0, 0) ->> 'id') as milo \gset
select public.rpc_correct_entry(gen_random_uuid(), :'biz', ((:'fixed'::jsonb) ->> 'transaction_id')::uuid, 'Changed',
  jsonb_build_object('kind', 'stock_purchase', 'occurred_at', now(), 'amount_minor', 2400, 'money_account_id', :'momo',
                     'category_id', :'buycat', 'description', 'Restock',
                     'lines', jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 12, 'unit_price_minor', 200, 'stock_item_id', :'milo')))) as tostock \gset
select tests.clear_auth();
select is((select kind::text from public.transactions where id = ((:'tostock'::jsonb) ->> 'transaction_id')::uuid), 'stock_purchase', 'switch: spending becomes a stock purchase');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 12::numeric, 'switch: the items go on the shelf');
select tests.authenticate(:'owner');
select (public.rpc_get_entry_for_change(:'biz', ((:'tostock'::jsonb) ->> 'transaction_id')::uuid) -> 'lines' -> 0 ->> 'stock_item_id') as line_item \gset
select is(:'line_item'::text, :'milo'::text, 'get: the bought lines come back');
select public.rpc_correct_entry(gen_random_uuid(), :'biz', ((:'tostock'::jsonb) ->> 'transaction_id')::uuid, 'Changed',
  jsonb_build_object('kind', 'stock_purchase', 'occurred_at', now(), 'amount_minor', 2000, 'money_account_id', :'momo',
                     'category_id', :'buycat', 'description', 'Restock',
                     'lines', jsonb_build_array(jsonb_build_object('name', 'Milo tin', 'quantity', 10, 'unit_price_minor', 200, 'stock_item_id', :'milo'))));
select tests.clear_auth();
select is((select coalesce(sum(quantity), 0) from public.stock_movements where item_id = :'milo'), 10::numeric, 'change purchase: the shelf shows the corrected count');

-- Money received ------------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 10000, 0, null, :'kofi', null, 'Rice', null);
select (public.rpc_record_collection(gen_random_uuid(), :'biz', now(), :'kofi', 4000, :'cash', null) ->> 'transaction_id') as paid \gset
select is(tests.owed(:'kofi'), 6000::bigint, 'collection: Kofi owes 60 after paying 40');
select (public.rpc_correct_entry(gen_random_uuid(), :'biz', :'paid', 'Changed',
  jsonb_build_object('occurred_at', now(), 'amount_minor', 7000, 'money_account_id', :'cash', 'contact_id', :'kofi')) ->> 'transaction_id') as paid2 \gset
select is(tests.owed(:'kofi'), 3000::bigint, 'collection: changed to 70, Kofi owes 30');
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', jsonb_build_object('occurred_at', now(), 'amount_minor', 20000, 'money_account_id', %L, 'contact_id', %L))$$,
  :'biz', :'paid2', :'cash', :'kofi'), '22023', 'AZ_EXCEEDS_DEBT', 'collection: more than the debt is refused');
select is((select status::text from public.transactions where id = :'paid2'), 'posted', 'collection: a refused change leaves the entry as it was');
select tests.clear_auth();

-- Moving money and owner's money ---------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_transfer_between_accounts(gen_random_uuid(), :'biz', now(), :'cash', :'momo', 1000, null) ->> 'transaction_id') as mv \gset
select (public.rpc_get_entry_for_change(:'biz', :'mv') ->> 'from_account_id') as mvfrom \gset
select is(:'mvfrom'::text, :'cash'::text, 'get: a move says where it came from');
select (public.rpc_correct_entry(gen_random_uuid(), :'biz', :'mv', 'Changed',
  jsonb_build_object('occurred_at', now(), 'amount_minor', 1500, 'from_account_id', :'momo', 'to_account_id', :'cash')) ->> 'transaction_id') as mv2 \gset
select is((select amount_minor from public.money_movements where transaction_id = :'mv2' and money_account_id = :'cash'), 1500::bigint, 'transfer: changed direction and amount');
select (public.rpc_record_owner_movement(gen_random_uuid(), :'biz', now(), 500, :'cash', 'contribution', null) ->> 'transaction_id') as own \gset
select (public.rpc_correct_entry(gen_random_uuid(), :'biz', :'own', 'Changed',
  jsonb_build_object('direction', 'withdrawal', 'occurred_at', now(), 'amount_minor', 500, 'money_account_id', :'cash')) ->> 'transaction_id') as own2 \gset
select is((select kind::text from public.transactions where id = :'own2'), 'owner_withdrawal', 'owner money: money in becomes money out');
select tests.clear_auth();

-- Staff: their own entry of today only ------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select (public.rpc_record_expense(gen_random_uuid(), :'biz', now(), 800, :'cash', :'runcat', 'Water') ->> 'transaction_id') as sexp \gset
select ok((public.rpc_correct_entry(gen_random_uuid(), :'biz', :'sexp', 'Changed',
  jsonb_build_object('kind', 'expense', 'occurred_at', now(), 'amount_minor', 600, 'money_account_id', :'cash', 'category_id', :'runcat', 'description', 'Water')) ->> 'transaction_id') is not null,
  'staff: changes their own spending of today');
select is(public.rpc_get_entry_for_change(:'biz', :'own2') ->> 'blocked', 'not_allowed', 'staff: someone else''s entry is not theirs to change');
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', jsonb_build_object('direction', 'withdrawal', 'occurred_at', now(), 'amount_minor', 100, 'money_account_id', %L))$$,
  :'biz', :'own2', :'cash'), '42501', 'AZ_FORBIDDEN', 'staff: changing someone else''s entry is refused');
select (public.rpc_record_expense(gen_random_uuid(), :'biz', now(), 900, :'cash', :'runcat', 'Bags') ->> 'transaction_id') as old \gset
select tests.clear_auth();
update public.transactions set business_date = business_date - 1 where id = :'old';
select tests.authenticate(:'staff');
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', jsonb_build_object('kind', 'expense', 'occurred_at', now(), 'amount_minor', 100, 'money_account_id', %L, 'category_id', %L, 'description', 'Bags'))$$,
  :'biz', :'old', :'cash', :'runcat'), '42501', 'AZ_FORBIDDEN', 'staff: yesterday''s entry is refused');
select throws_ok(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'x')$$, :'biz', :'sexp'), '42501', null,
  'staff: still cannot Undo on its own');
select set_config('azaria.changing', :'old', true);
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', jsonb_build_object('kind', 'expense', 'occurred_at', now(), 'amount_minor', 100, 'money_account_id', %L, 'category_id', %L, 'description', 'Bags'))$$,
  :'biz', :'old', :'cash', :'runcat'), '42501', 'AZ_FORBIDDEN', 'staff: a marker set by hand does not open a change');
select set_config('azaria.changing', '', true);

-- Staff and sales -------------------------------------------------------------------------------------------------------
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 2000, :'cash', null, null, 'Soap', null) ->> 'transaction_id') as ssale \gset
select ok((public.rpc_correct_sale(gen_random_uuid(), :'biz', :'ssale', 'Changed', now(), 2500, 2500, :'cash') ->> 'transaction_id') is not null,
  'staff: changes their own sale of today');
select tests.clear_auth();
select tests.authenticate(:'owner');
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 3000, 3000, :'cash', null, null, 'Oil', null) ->> 'transaction_id') as osale \gset
select tests.clear_auth();
select tests.authenticate(:'staff');
select is(public.rpc_get_sale_for_change(:'biz', :'osale') ->> 'blocked', 'not_allowed', 'staff: the owner''s sale shows as not theirs');
select throws_ok(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now(), 100, 100, %L)$$, :'biz', :'osale', :'cash'),
  '42501', 'AZ_FORBIDDEN', 'staff: changing the owner''s sale is refused');
select tests.clear_auth();

-- Kinds that are not changed here -----------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', '{}'::jsonb)$$, :'biz', :'exp'), '22023', 'AZ_ALREADY_REVERSED', 'an undone entry is refused');
select throws_ok(format($$select public.rpc_correct_entry(gen_random_uuid(), %L, %L, 'x', '{}'::jsonb)$$, :'biz', :'osale'), '22023', 'AZ_INVALID_INPUT', 'a sale goes through Change this sale');
select tests.clear_auth();
select ok(not has_function_privilege('anon', 'public.rpc_correct_entry(uuid, uuid, uuid, text, jsonb)', 'execute'), 'grants: closed to visitors');

select * from finish();
rollback;
