begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

-- helpers --------------------------------------------------------------------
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

-- 20261226000100: events as a kind of shop, with its own starting categories (label and categories only).
select tests.create_user('kofi.dj@example.test') as uid \gset
select tests.authenticate(:'uid');

select public.rpc_create_business_and_owner('77777777-7777-7777-7777-777777777777', 'DJ Kofi Sounds', 'events', 'GH', 'Africa/Accra', 'GHS') as ev \gset
select (:'ev')::jsonb ->> 'business_id' as eid \gset
select is((select business_type from public.businesses where id = :'eid'), 'events', 'events is an accepted kind of shop');
select is(
  (select array_agg(name order by sort_order) from public.categories where business_id = :'eid' and kind = 'sale'),
  array['Sales', 'Bookings', 'Show', 'Event covering', 'Equipment hire', 'Prints and albums'], 'events money-in categories seeded'
);
select is(
  (select array_agg(name order by sort_order) from public.categories where business_id = :'eid' and kind = 'operating_expense'),
  array['Rent', 'Transport', 'Airtime and data', 'Packaging', 'Electricity and water', 'Wages',
        'Equipment and repairs', 'Crew and helpers', 'Other expense'], 'events spending categories seeded'
);
select is(
  (select array_agg(name) from public.categories where business_id = :'eid' and kind = 'stock_purchase'),
  array['Event supplies'], 'events stock category seeded'
);

-- a retry with the same operation id gives the first answer and makes nothing new (rule 10)
select is(
  public.rpc_create_business_and_owner('77777777-7777-7777-7777-777777777777', 'DJ Kofi Sounds', 'events', 'GH', 'Africa/Accra', 'GHS'),
  (:'ev')::jsonb, 'a repeated set-up returns the first answer');

-- other kinds are unchanged
select tests.clear_auth();
insert into public.business_features (business_id, feature) values (:'eid', 'branches');
select tests.authenticate(:'uid');
select public.rpc_create_business_and_owner('88888888-8888-8888-8888-888888888888', 'Kofi Provisions', 'retail', 'GH', 'Africa/Accra', 'GHS') as rt \gset
select is(
  (select array_agg(name order by sort_order) from public.categories where business_id = ((:'rt')::jsonb ->> 'business_id')::uuid and kind = 'sale'),
  array['Sales', 'Goods sold'], 'a shop keeps its own categories');
select is(
  (select count(*) from public.categories where business_id = ((:'rt')::jsonb ->> 'business_id')::uuid
     and name in ('Bookings', 'Show', 'Event covering', 'Equipment hire', 'Prints and albums', 'Equipment and repairs', 'Crew and helpers', 'Event supplies')),
  0::bigint, 'a shop gets no events categories');

select tests.clear_auth();
select is((select count(*) from public.businesses where created_by = :'uid' and business_type = 'events'), 1::bigint, 'the repeat made one shop');

-- an admin can change a shop to events, and the table accepts it
select ok(
  (select prosrc like '%''pharmacy'', ''events'', ''other''%' from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'rpc_admin_set_business_type'),
  'an admin can change a shop to events');
select ok(
  (select pg_get_constraintdef(c.oid) like '%events%' from pg_constraint c where c.conname = 'businesses_business_type_check'),
  'the shop table accepts events as a kind');

select * from finish();
rollback;
