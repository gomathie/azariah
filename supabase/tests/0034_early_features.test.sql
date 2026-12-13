begin;
create extension if not exists pgtap with schema extensions;
select plan(72);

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

select tests.create_user('zqf-super@example.test') as super \gset
select tests.create_user('zqf-noright@example.test') as noright \gset
select tests.create_user('zqf-owner@example.test') as owner \gset
select tests.create_user('zqf-staff@example.test') as staff \gset
select tests.create_user('zqf-other@example.test') as other \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, rights) values (:'noright', 'test viewer', array['view_shops']);

select tests.authenticate(:'other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqf Other', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_other \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz_other'); set role authenticated;
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqf Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
insert into public.contacts (business_id, name, phone) values (:'biz', 'Kofi', '0241112222') returning id as kofi \gset
insert into public.contacts (business_id, name) values (:'biz', 'Abena') returning id as abena \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');

select cardinality(public.early_features()) - 1 as nfeat \gset
-- With Plus, every tool is on at once (20261219000100); pharmacy only for a pharmacy -----------------------------
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_my_features(:'biz')), :nfeat, 'plus_is_enough: a Plus shop has every tool but pharmacy');
select ok(not (public.rpc_my_features(:'biz') ? 'pharmacy'), 'pharmacy is not on for a retail shop');
select tests.authenticate(:'other');
select is(jsonb_array_length(public.rpc_my_features(:'biz_other')), :nfeat, 'another Plus shop has them too');
select tests.clear_auth();
select ok(not public.may_add_shop(:'owner'), 'All your shops on through Plus does not lift the one-shop rule');
-- Hidden when the shop has no Plus -------------------------------------------------------------------------------
insert into public.business_plus_switches (business_id, plus_on, reason, updated_by) values (:'biz', false, 'test: no Plus', :'super');
select tests.authenticate(:'owner');
select is(public.rpc_my_features(:'biz'), '[]'::jsonb, 'hidden_without_plus: a shop without Plus has no tool');
select throws_like(format($$select public.rpc_collect_list(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'collect is refused while off');
select throws_like(format($$select public.rpc_stock_list(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'stock is refused while off');
select throws_like(format($$select public.rpc_day_summary(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'the day summary is refused while off');
select throws_like(format($$select public.rpc_week_summary(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'the week summary is refused while off');
select throws_like(format($$select public.rpc_business_statement(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'the business statement is refused while off');
select throws_like(format($$select public.rpc_tax_summary(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', 'the tax summary is refused while off');
select throws_like($$select public.rpc_my_shops_summary()$$, '%AZ_FEATURE_OFF%', 'the shops summary is refused while off');
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'false', 'basic branding defaults are readable without enabling early features');
select throws_like(format($$select public.rpc_admin_set_business_feature(%L, 'stock', true)$$, :'biz'), '%AZ_FORBIDDEN%', 'owner_cannot_switch: a shop cannot switch a feature on for itself');
select tests.authenticate(:'noright');
select throws_like(format($$select public.rpc_admin_set_business_feature(%L, 'stock', true)$$, :'biz'), '%AZ_FORBIDDEN%', 'an admin without the Plus right is refused');

select tests.clear_auth();
delete from public.business_plus_switches where business_id = :'biz';
select tests.authenticate(:'super');
select throws_like(format($$select public.rpc_admin_set_business_feature(%L, 'teleport', true)$$, :'biz'), '%AZ_INVALID_INPUT%', 'an unknown feature is refused');
select public.rpc_admin_set_business_feature(:'biz', f, true) from unnest(array['collect','branding','oversight','weekly_summary','stock','loan_record','branches','tax']) f;
select is(jsonb_array_length(public.rpc_admin_business_features(:'biz') -> 'on'), 8, 'the admin sees all eight on');
select tests.clear_auth();
select is((select count(*) from public.audit_events where business_id = :'biz' and action = 'feature.set'), 8::bigint, 'each switch is in the audit trail');
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_my_features(:'biz')), :nfeat, 'the shop has every tool but pharmacy');
select tests.authenticate(:'other');
select ok(public.rpc_my_features(:'biz_other') ? 'stock', 'another Plus shop has the tools without a switch');
select throws_like(format($$select public.rpc_my_features(%L)$$, :'biz'), '%AZ_%', 'and cannot ask about this shop');

-- 1. collect ---------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 0, null, :'kofi', null, 'Rice', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2000, 0, null, :'abena', null, 'Oil', null);
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 4000, 4000, :'cash', null, null, 'Soap', null);
select public.rpc_record_collection(gen_random_uuid(), :'biz', now(), :'kofi', 1000, :'cash', null);
select is((public.rpc_collect_list(:'biz') ->> 'total_minor')::bigint, 6000::bigint, 'collect: 40 + 20 is owed');
select is((public.rpc_collect_list(:'biz') ->> 'due_count')::int, 2, 'collect: nobody was reminded, so both are due');
select public.rpc_log_reminder('66666666-0000-0000-0000-000000000001', :'biz', :'kofi');
select public.rpc_log_reminder('66666666-0000-0000-0000-000000000001', :'biz', :'kofi');
select tests.clear_auth();
select is((select count(*) from public.debt_reminders where contact_id = :'kofi'), 1::bigint, 'reminder_replay: a repeated tap is one reminder');
select tests.authenticate(:'owner');
select is((public.rpc_collect_list(:'biz') ->> 'due_count')::int, 1, 'collect: Kofi was reminded today, so only Abena is due');
select is(public.rpc_collect_list(:'biz') -> 'customers' -> 0 ->> 'name', 'Abena', 'collect: who is due comes first');
select throws_like(format($$select public.rpc_save_collect_settings(gen_random_uuid(), %L, 'drop table', 'Shop', 7)$$, :'biz'), '%AZ_INVALID_INPUT%', 'a MoMo number that is not a number is refused');
select public.rpc_save_collect_settings(gen_random_uuid(), :'biz', '024 000 1111', 'Zqf Shop', 3);
select (public.rpc_share_customer_statement(gen_random_uuid(), :'biz', :'kofi') ->> 'token') as ctoken \gset
select is(public.rpc_share_customer_statement(gen_random_uuid(), :'biz', :'kofi') ->> 'token', :'ctoken', 'sharing again gives the same link');
select tests.clear_auth();
set local role anon;
select is((public.public_get_customer_statement(:'ctoken') ->> 'outstanding_minor')::bigint, 4000::bigint, 'customer_link: a visitor with the link sees what Kofi owes');
select is(public.public_get_customer_statement(:'ctoken') ->> 'momo_number', '024 000 1111', 'customer_link: and where to pay');
select ok(not (public.public_get_customer_statement(:'ctoken')::text like '%' || :'kofi' || '%'), 'customer_link: no ids are in the answer');
select is(public.public_get_customer_statement('AAAAAAAAAAAAAAAAAAAAAA'), null, 'customer_link: an unknown code shows nothing');
reset role;
select tests.authenticate(:'staff');
select public.rpc_stop_customer_statement(gen_random_uuid(), :'biz', :'kofi');
select tests.clear_auth();
set local role anon;
select is(public.public_get_customer_statement(:'ctoken'), null, 'customer_link: a stopped link shows nothing');
reset role;

-- 2. branding --------------------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_save_branding(gen_random_uuid(), %L, null, '#aa3300', true)$$, :'biz'), '%AZ_FORBIDDEN%', 'staff cannot change the branding');
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_save_branding(gen_random_uuid(), %L, 'javascript:alert(1)', null, false)$$, :'biz'), '%AZ_INVALID_INPUT%', 'a logo that is not a picture is refused');
select throws_like(format($$select public.rpc_save_branding(gen_random_uuid(), %L, null, 'red; background:url(x)', false)$$, :'biz'), '%AZ_INVALID_INPUT%', 'a colour that is not a colour is refused');
select public.rpc_save_branding(gen_random_uuid(), :'biz', 'data:image/png;base64,iVBORw0KGgo=', '#AA3300', true);
select is(public.rpc_get_branding(:'biz') ->> 'colour', '#aa3300', 'branding is saved');
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 1500, 1500, :'cash', null, null, 'Milk', null) ->> 'transaction_id') as sale_b \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'sale_b', 'receipt') ->> 'document_id') as doc \gset
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'hide_footer', 'true', 'a receipt carries the branding');
select tests.authenticate(:'super');
select public.rpc_admin_set_business_feature(:'biz', 'branding', false);
select tests.authenticate(:'owner');
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'colour', '#aa3300', 'basic shop logo and colour stay on receipts even when the early switch is off');

-- 3. oversight -------------------------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select is((public.rpc_close_day(gen_random_uuid(), :'biz', :'cash', 6000, 'Counted at closing') ->> 'difference_minor')::bigint, -500::bigint, 'day_count: 65 expected, 60 counted, 5 short');
select throws_like(format($$select public.rpc_day_summary(%L)$$, :'biz'), '%AZ_FORBIDDEN%', 'staff cannot read the owner''s day summary');
select tests.authenticate(:'owner');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'sale_b', 'Entered twice');
select is((public.rpc_day_summary(:'biz') ->> 'sales_minor')::bigint, 11000::bigint, 'day: sales are 50 + 20 + 40, the undone one left out');
select is(jsonb_array_length(public.rpc_day_summary(:'biz') -> 'undone'), 1, 'day: the undone entry is listed');
select is(public.rpc_day_summary(:'biz') -> 'counts' -> 0 ->> 'difference_minor', '-500', 'day: the cash count shows what was short');
select throws_like(format($$select public.rpc_day_summary(%L, current_date + 3)$$, :'biz'), '%AZ_INVALID_INPUT%', 'day: a day that has not come is refused');

-- 4. weekly summary --------------------------------------------------------------------------------------------
select is((public.rpc_week_summary(:'biz') ->> 'sales_minor')::bigint, 11000::bigint, 'week: this week''s sales');
select is((public.rpc_week_summary(:'biz') ->> 'owing_count')::int, 2, 'week: two customers owe');
select ok(not (public.rpc_week_summary(:'biz') ? 'profit'), 'week: no profit figure is worked out');

-- 5. stock -----------------------------------------------------------------------------------------------------
select (public.rpc_save_stock_item(gen_random_uuid(), :'biz', null, 'Rice 5kg', 3, 10) ->> 'id') as rice \gset
select throws_like(format($$select public.rpc_save_stock_item(gen_random_uuid(), %L, null, 'rice 5KG', 0, 0)$$, :'biz'), '%AZ_NAME_TAKEN%', 'stock: the same name twice is refused');
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_save_stock_item(gen_random_uuid(), %L, null, 'Sugar', 0, 0)$$, :'biz'), '%AZ_FORBIDDEN%', 'stock: staff cannot add an item');
select is((public.rpc_stock_move('77777777-0000-0000-0000-000000000001', :'biz', :'rice', 'sold', 8) ->> 'quantity')::numeric, 2::numeric, 'stock: staff record 8 sold, 2 left');
select is((public.rpc_stock_move('77777777-0000-0000-0000-000000000001', :'biz', :'rice', 'sold', 8) ->> 'quantity')::numeric, 2::numeric, 'stock_replay: a repeated tap does not sell twice');
select throws_like(format($$select public.rpc_stock_move(gen_random_uuid(), %L, %L, 'sold', 5)$$, :'biz', :'rice'), '%AZ_NOT_ENOUGH_STOCK%', 'stock: cannot sell more than is left');
select is((public.rpc_stock_list(:'biz') ->> 'low_count')::int, 1, 'stock: 2 left with a warning at 3 is low');
select is((public.rpc_stock_move(gen_random_uuid(), :'biz', :'rice', 'count', 20) ->> 'quantity')::numeric, 20::numeric, 'stock: a count sets what is on the shelf');
select is((public.rpc_stock_list(:'biz') -> 'items' -> 0 ->> 'sold_30d')::numeric, 8::numeric, 'stock: sold in 30 days');
select tests.authenticate(:'other');
select throws_like(format($$select public.rpc_stock_move(gen_random_uuid(), %L, %L, 'in', 5)$$, :'biz_other', :'rice'), '%AZ_%', 'stock: another shop cannot touch this item');

-- 6. the statement for a lender --------------------------------------------------------------------------------
select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_business_statement(%L, 6)$$, :'biz'), '%AZ_FORBIDDEN%', 'statement: only the owner');
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_business_statement(:'biz', 6) -> 'statement' -> 'months'), 6, 'statement: six months');
select is((public.rpc_business_statement(:'biz', 3) -> 'statement' -> 'months' -> -1 ->> 'sales_minor')::bigint, 11000::bigint, 'statement: this month''s sales');
select (public.rpc_share_business_statement(gen_random_uuid(), :'biz', 6) ->> 'token') as stoken \gset
select public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 9000, 9000, :'cash', null, null, 'Later sale', null);
select tests.clear_auth();
set local role anon;
select is((public.public_get_business_statement(:'stoken') -> 'months' -> -1 ->> 'sales_minor')::bigint, 11000::bigint, 'lender_link: the figures are those of the day the link was made');
select is(public.public_get_business_statement('AAAAAAAAAAAAAAAAAAAAAA'), null, 'lender_link: an unknown code shows nothing');
reset role;
select tests.authenticate(:'owner');
select (public.rpc_share_business_statement(gen_random_uuid(), :'biz', 3) ->> 'token') as stoken2 \gset
select tests.clear_auth();
set local role anon;
select is(public.public_get_business_statement(:'stoken'), null, 'lender_link: a new link stops the old one');
select is((public.public_get_business_statement(:'stoken2') ->> 'months_asked')::int, 3, 'lender_link: the new one works');
reset role;

-- 7. branches --------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is(jsonb_array_length(public.rpc_my_shops_summary()), 1, 'branches: the owner sees their one shop');
select is((public.rpc_my_shops_summary() -> 0 ->> 'customers_owe_minor')::bigint, 6000::bigint, 'branches: with what customers owe');
select tests.authenticate(:'staff');
select throws_like($$select public.rpc_my_shops_summary()$$, '%AZ_FEATURE_OFF%', 'branches: staff have no shops view');

-- 8. tax -------------------------------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select is(public.rpc_tax_summary(:'biz') ->> 'estimate_minor', null, 'tax: no rate, no estimate');
select throws_like(format($$select public.rpc_save_tax_rate(gen_random_uuid(), %L, 80)$$, :'biz'), '%AZ_INVALID_INPUT%', 'tax: a rate above 50 is refused');
select public.rpc_save_tax_rate(gen_random_uuid(), :'biz', 3);
select is((public.rpc_tax_summary(:'biz') ->> 'estimate_minor')::bigint, 600::bigint, 'tax: 3 in 100 of 200 sold is 6');

-- Tables are closed --------------------------------------------------------------------------------------------
select is((select count(*) from information_schema.role_table_grants where table_schema = 'public' and grantee in ('anon', 'authenticated')
  and table_name in ('business_features','collect_settings','debt_reminders','customer_statement_shares','business_branding','day_closes','stock_items','stock_movements','business_statement_shares','tax_settings')), 0::bigint, 'no API role holds a grant on any of the new tables');
select is((select count(*) from pg_class where relnamespace = 'public'::regnamespace and relrowsecurity
  and relname in ('business_features','collect_settings','debt_reminders','customer_statement_shares','business_branding','day_closes','stock_items','stock_movements','business_statement_shares','tax_settings')), 10::bigint, 'row security is on for all ten');

select * from finish();
rollback;
