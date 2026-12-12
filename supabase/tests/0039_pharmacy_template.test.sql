begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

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

select tests.create_user('zqp-super@example.test') as super \gset
select tests.create_user('zqp-owner@example.test') as owner \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(
  gen_random_uuid(), 'Zqp Pharmacy', 'pharmacy', 'GH', 'Africa/Accra', 'GHS'
) ->> 'business_id') as biz \gset

select is((select business_type from public.businesses where id = :'biz'), 'pharmacy', '1. pharmacy is an accepted kind of shop');
select ok(exists (select 1 from public.categories where business_id = :'biz' and kind = 'sale' and name = 'Prescriptions'), '2. Prescriptions sale category seeded');
select ok(exists (select 1 from public.categories where business_id = :'biz' and kind = 'sale' and name = 'Over-the-counter (OTC)'), '3. OTC sale category seeded');
select ok(exists (select 1 from public.categories where business_id = :'biz' and kind = 'operating_expense' and name = 'Cold chain and storage'), '4. Cold chain expense category seeded');
select ok(exists (select 1 from public.categories where business_id = :'biz' and kind = 'operating_expense' and name = 'Licensing and regulatory'), '5. Licensing expense category seeded');
select ok(exists (select 1 from public.categories where business_id = :'biz' and kind = 'stock_purchase' and name = 'Medicines and pharmaceuticals'), '6. Medicines stock purchase category seeded');

-- Basic shop logo & colour work even when Plus is switched off for the shop; hide_footer stays false.
select tests.authenticate(:'super');
select public.rpc_admin_set_business_plus(:'biz', 'off', 'basic plan test');
select tests.authenticate(:'owner');
select public.rpc_save_branding(gen_random_uuid(), :'biz', 'data:image/png;base64,iVBORw0KGgo=', '#1d4ed8', true);
select is(public.rpc_get_branding(:'biz') ->> 'colour', '#1d4ed8', '7. a basic shop can save its logo and colour without Plus');
select is(public.rpc_get_branding(:'biz') ->> 'hide_footer', 'false', '8. hide_footer stays off without Plus');

select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 2500, 2500,
  (select id from public.money_accounts where business_id = :'biz' and type = 'cash' limit 1), null, null, 'Vitamin C', null) ->> 'transaction_id') as tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx', 'receipt') ->> 'document_id') as doc \gset
select is(public.rpc_get_document(:'biz', :'doc') -> 'branding' ->> 'colour', '#1d4ed8', '9. receipts on the basic plan display the shop branding');

select * from finish();
rollback;
