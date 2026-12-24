begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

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

-- Closing the books.
select tests.create_user('zcb-owner@example.test') as uid \gset
select tests.create_user('zcb-manager@example.test') as mgr \gset
select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zcb Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', :'mgr', 'manager', 'active');
select tests.authenticate(:'uid');
select tests.clear_auth();
insert into public.business_memberships (business_id, user_id, role, status) values (:'biz', tests.create_user('zcb-staff@example.test'), 'staff', 'active');
select user_id as staff from public.business_memberships where business_id = :'biz' and role = 'staff' \gset
select tests.authenticate(:'uid');
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset
select ((now() - interval '10 days') at time zone 'Africa/Accra')::date as through \gset
select (now() at time zone 'Africa/Accra')::date as today \gset
select (public.rpc_create_sale(gen_random_uuid(), :'biz', now() - interval '20 days', 5000, 5000, :'cash', null, null, 'Old', null) ->> 'transaction_id') as old_sale \gset

select tests.authenticate(:'mgr');
select throws_like(format($$select public.rpc_close_books(gen_random_uuid(), %L, %L)$$, :'biz', :'through'), '%AZ_FORBIDDEN%', 'only the owner closes the books');
select tests.authenticate(:'uid');
select throws_like(format($$select public.rpc_close_books(gen_random_uuid(), %L, %L)$$, :'biz', :'today'), '%AZ_INVALID_INPUT%', 'today cannot be closed');
select public.rpc_close_books('55555555-0000-0000-0000-000000000001', :'biz', :'through') as closed \gset
select is(public.rpc_close_books('55555555-0000-0000-0000-000000000001', :'biz', :'through'), (:'closed')::jsonb, 'a repeat returns the first answer');
select throws_like(format($$select public.rpc_create_sale(gen_random_uuid(), %L, now() - interval '15 days', 100, 100, %L, null, null, 'Back', null)$$, :'biz', :'cash'), '%AZ_BOOKS_CLOSED%', 'nothing new on a closed day');
select tests.authenticate(:'mgr');
select throws_like(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'x')$$, :'biz', :'old_sale'), '%AZ_BOOKS_CLOSED%', 'a manager without the right cannot undo a closed entry');
select throws_like(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now() - interval '20 days', 100, 100, %L, null, null, 'New', null)$$, :'biz', :'old_sale', :'cash'), '%AZ_BOOKS_CLOSED%', 'or edit it');
select throws_like(format($$select public.rpc_set_closed_right(gen_random_uuid(), %L, %L, true)$$, :'biz', :'mgr'), '%AZ_FORBIDDEN%', 'nor give themselves the right');
select throws_like($$update public.business_memberships set may_change_closed = true$$, '%permission denied%', 'not by writing the row either');
select tests.authenticate(:'uid');
select throws_like(format($$select public.rpc_correct_sale(gen_random_uuid(), %L, %L, 'x', now() - interval '15 days', 100, 100, %L, null, null, 'Moved', null)$$, :'biz', :'old_sale', :'cash'), '%AZ_BOOKS_CLOSED%', 'an edit stays on its own day');
select public.rpc_correct_sale(gen_random_uuid(), :'biz', :'old_sale', 'x', now() - interval '20 days', 4000, 4000, :'cash', null, null, 'Fixed', null) ->> 'transaction_id' as fixed \gset
select is((select count(*) from public.transactions where business_id = :'biz' and business_date <= :'through' and kind = 'sale' and status = 'posted' and amount_minor = 4000), 1::bigint, 'the owner edits a closed entry on its own day');
select throws_like(format($$select public.rpc_create_sale(gen_random_uuid(), %L, now() - interval '20 days', 100, 100, %L, null, null, 'Back', null)$$, :'biz', :'cash'), '%AZ_BOOKS_CLOSED%', 'and still cannot add one there');
select public.rpc_set_closed_right(gen_random_uuid(), :'biz', :'staff', true);
select tests.authenticate(:'staff');
select lives_ok(format($$select public.rpc_reverse_transaction(gen_random_uuid(), %L, %L, 'x')$$, :'biz', :'fixed'), 'staff with the right undo a closed entry');
select tests.authenticate(:'uid');
select lives_ok(format($$select public.rpc_create_sale(gen_random_uuid(), %L, now(), 100, 100, %L, null, null, 'Today', null)$$, :'biz', :'cash'), 'open days still take entries');
select lives_ok(format($$select public.rpc_close_books(gen_random_uuid(), %L, null)$$, :'biz'), 'the owner reopens');

select * from finish();
rollback;
