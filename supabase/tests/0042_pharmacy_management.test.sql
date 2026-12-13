begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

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

select tests.create_user('zqph-super@example.test') as super \gset
select tests.create_user('zqph-owner@example.test') as owner \gset
select tests.create_user('zqph-staff@example.test') as staff \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqph Care Pharmacy', 'pharmacy', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'staff', 'staff', 'active');

select ok('pharmacy' = any (public.early_features()), '1. pharmacy is registered in early_features()');

-- Gated while the shop has no Plus (a pharmacy gets the tool with Plus alone, 20261219000100)
insert into public.business_plus_switches (business_id, plus_on, reason, updated_by) values (:'biz', false, 'test: no Plus', :'super');
select tests.authenticate(:'owner');
select throws_like(format($$select public.rpc_pharmacy_dashboard(%L)$$, :'biz'), '%AZ_FEATURE_OFF%', '2. dashboard refused when off');
select throws_like(format($$select public.rpc_save_pharmacy_item(gen_random_uuid(), %L, null, 'Panadol', 'Paracetamol', 'Card', 10, 5)$$, :'biz'), '%AZ_FEATURE_OFF%', '3. save item refused when off');
select throws_like(format($$select public.rpc_receive_pharmacy_batch(gen_random_uuid(), %L, %L, 'B1', current_date + 30, 1, 0)$$, :'biz', gen_random_uuid()), '%AZ_FEATURE_OFF%', '4. receive batch refused when off');
select throws_like(format($$select public.rpc_write_off_expired(gen_random_uuid(), %L, %L)$$, :'biz', gen_random_uuid()), '%AZ_FEATURE_OFF%', '5. write off refused when off');

-- Plus back: on by itself for a pharmacy (the admin switch below changes nothing)
select tests.clear_auth();
delete from public.business_plus_switches where business_id = :'biz';
select tests.authenticate(:'super');
select public.rpc_admin_set_business_feature(:'biz', 'pharmacy', true);

select tests.authenticate(:'staff');
select throws_like(format($$select public.rpc_save_pharmacy_item(gen_random_uuid(), %L, null, 'Panadol', 'Paracetamol', 'Card', 10, 5)$$, :'biz'), '%AZ_FORBIDDEN%', '6. staff cannot create pharmacy items');

select tests.authenticate(:'owner');
select (public.rpc_save_pharmacy_item(gen_random_uuid(), :'biz', null, 'Panadol 500mg', 'Paracetamol', 'Card', 10, 5) ->> 'id') as item \gset
select ok(:'item' is not null, '7. pharmacy item saved');

select tests.authenticate(:'staff');
select (public.rpc_receive_pharmacy_batch('99999999-0000-0000-0000-000000000001', :'biz', :'item', 'B-OLD', (current_date + 10)::date, 0, 3) ->> 'batch_id') as b_old \gset
select (public.rpc_receive_pharmacy_batch('99999999-0000-0000-0000-000000000001', :'biz', :'item', 'B-OLD', (current_date + 10)::date, 0, 3) ->> 'added')::numeric as b_old_replay \gset
select is(:'b_old_replay'::numeric, 3::numeric, '8. replay returns same added result');
select (public.rpc_receive_pharmacy_batch(gen_random_uuid(), :'biz', :'item', 'B-NEW', (current_date + 120)::date, 1, 0) ->> 'batch_id') as b_new \gset
select (public.rpc_receive_pharmacy_batch(gen_random_uuid(), :'biz', :'item', 'B-EXP', (current_date - 5)::date, 0, 2) ->> 'batch_id') as b_exp \gset

select tests.clear_auth();
select is((select sum(quantity) from public.stock_movements where item_id = :'item'), 15::numeric, '9. pack conversion + replay math exact (3 + 10 + 2 = 15)');
select is((select sum(quantity) from public.stock_movements where batch_id = :'b_new'), 10::numeric, '10. 1 pack of 10 added 10 cards');

select tests.authenticate(:'owner');
select is((public.rpc_pharmacy_dashboard(:'biz') ->> 'expired_count')::bigint, 1::bigint, '11. 1 expired batch flagged');
select is((public.rpc_pharmacy_dashboard(:'biz') ->> 'expiring_30d_count')::bigint, 1::bigint, '12. 1 expiring-soon batch flagged');

-- Sell 5 units with prescription_ref: FEFO skips B-EXP, empties B-OLD (3), takes 2 from B-NEW (8 left)
select tests.authenticate(:'staff');
select (public.rpc_create_sale_with_items(
  gen_random_uuid(), :'biz', now(), 2500, 2500, :'cash', null, null, null, null,
  jsonb_build_array(jsonb_build_object('id', :'item', 'quantity', 5)),
  'RX-2026-104'
) ->> 'transaction_id') as tx \gset

select tests.clear_auth();
select is((select prescription_ref from public.transactions where id = :'tx'), 'RX-2026-104', '13. prescription_ref saved');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where batch_id = :'b_old'), 0::numeric, '14. FEFO depletes B-OLD first');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where batch_id = :'b_new'), 8::numeric, '15. FEFO takes remaining 2 from B-NEW');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where batch_id = :'b_exp'), 2::numeric, '16. FEFO skips expired B-EXP');

-- Undo restores exact batches
select tests.authenticate(:'owner');
select public.rpc_reverse_transaction(gen_random_uuid(), :'biz', :'tx', 'Returned by customer');
select tests.clear_auth();
select is((select coalesce(sum(quantity), 0) from public.stock_movements where batch_id = :'b_old'), 3::numeric, '17. undo restores 3 to B-OLD');
select is((select coalesce(sum(quantity), 0) from public.stock_movements where batch_id = :'b_new'), 10::numeric, '18. undo restores 2 to B-NEW');

-- Write off expired batch
select tests.authenticate(:'owner');
select is((public.rpc_write_off_expired(gen_random_uuid(), :'biz', :'b_exp') ->> 'written_off')::numeric, 2::numeric, '19. expired batch written off cleanly');
select throws_like(format($$select public.rpc_write_off_expired(gen_random_uuid(), %L, %L)$$, :'biz', :'b_exp'), '%AZ_NOT_FOUND%', '20. cannot write off twice');
select is((public.rpc_pharmacy_dashboard(:'biz') ->> 'expired_count')::bigint, 0::bigint, '21. expired count clears to zero');

-- Hostile text + closed table checks
select tests.clear_auth();
select is((select count(*) from information_schema.role_table_grants where grantee in ('anon','authenticated') and table_schema = 'public' and table_name = 'stock_batches'), 0::bigint, '22. stock_batches closed to API roles');
select ok((select relrowsecurity from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'stock_batches'), '23. RLS enabled on stock_batches');

select * from finish();
rollback;
