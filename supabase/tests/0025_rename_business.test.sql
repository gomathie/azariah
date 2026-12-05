begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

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

-- fixtures -------------------------------------------------------------------
select tests.create_user('rename-owner@example.test') as uid \gset
select tests.create_user('rename-manager@example.test') as uid_mgr \gset
select tests.create_user('rename-stranger@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Sunrise Mni Mart', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now(), 5000, 5000, :'cash', null, null, 'Rice', null) ->> 'transaction_id') as tx \gset
select (public.rpc_issue_document(gen_random_uuid(), :'biz', :'tx', 'receipt') ->> 'document_id') as doc \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'uid_mgr', 'manager', 'active');

-- The owner corrects the name; outer spaces are dropped.
select tests.authenticate(:'uid');
select is(public.rpc_update_business_name('cccc0000-0000-0000-0000-000000000001', :'biz', '  Sunrise Mini Mart ') ->> 'name', 'Sunrise Mini Mart', 'owner renames the shop');
select is((select name from public.businesses where id = :'biz'), 'Sunrise Mini Mart', 'the new name is saved');
select is(public.rpc_get_document(:'biz', :'doc') ->> 'business_name', 'Sunrise Mni Mart', 'a receipt already issued keeps the name it was issued with');

-- Sending the same request again changes nothing and returns the first answer.
select public.rpc_update_business_name(gen_random_uuid(), :'biz', 'Another Name');
select is(public.rpc_update_business_name('cccc0000-0000-0000-0000-000000000001', :'biz', 'Ignored') ->> 'name', 'Sunrise Mini Mart', 'a repeat of the same request is a replay');
select is((select name from public.businesses where id = :'biz'), 'Another Name', 'the replay did not rename again');

-- Refusals.
select throws_like(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, '   ')$$, :'biz'), '%AZ_INVALID_INPUT%', 'an empty name is refused');
select throws_like(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, %L)$$, :'biz', repeat('a', 121)), '%AZ_INVALID_INPUT%', '121 characters is refused');
select lives_ok(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, %L)$$, :'biz', repeat('a', 120)), '120 characters is accepted');

select tests.authenticate(:'uid_mgr');
select throws_like(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, 'Manager Mart')$$, :'biz'), '%AZ_FORBIDDEN%', 'a manager cannot rename the shop');
select tests.authenticate(:'uid_other');
select throws_like(format($$select public.rpc_update_business_name(gen_random_uuid(), %L, 'Stranger Mart')$$, :'biz'), '%AZ_FORBIDDEN%', 'a stranger cannot rename the shop');

select * from finish();
rollback;
