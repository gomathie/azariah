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

select tests.create_user('paper-owner@example.test') as uid \gset
select tests.create_user('paper-other@example.test') as uid_other \gset

select tests.authenticate(:'uid');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Paper Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz'); set role authenticated;
select id as cash from public.money_accounts where business_id = :'biz' and type = 'cash' \gset

select tests.authenticate(:'uid_other');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Other Paper', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_other \gset
-- Shops made before 2026-12-14 keep free Plus while payments are off; this test needs one.
reset role; insert into public.business_free_plus (business_id) values (:'biz_other'); set role authenticated;
select tests.clear_auth();
select tests.authenticate(:'uid');

-- No Plus: create is refused
select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason, updated_by) values (:'biz', false, 'test: no Plus', :'uid');
select tests.authenticate(:'uid');
select throws_like(
  format($$select public.rpc_create_attachment(gen_random_uuid(), %L, 'image/jpeg', 1200, null)$$, :'biz'),
  '%AZ_FEATURE_OFF%',
  'create attachment refused while paper is off'
);

select tests.clear_auth();
delete from public.business_plus_switches where business_id = :'biz';
-- early_features() is closed to API roles; check it as the database owner.
select ok('paper' = any (public.early_features()), 'paper is an early feature');
select ok(
  exists (select 1 from storage.buckets where id = 'papers' and public = false),
  'papers bucket is private'
);
select tests.authenticate(:'uid');

select public.rpc_create_attachment(
  'aaaaaaaa-0000-0000-0000-000000000001', :'biz', 'image/jpeg', 2048, null
) as att \gset
select is(((:'att')::jsonb ->> 'bucket'), 'papers', 'create returns the papers bucket');
select ok(
  ((:'att')::jsonb ->> 'storage_path') like :'biz' || '/%',
  'storage path starts with the business id'
);
select is(
  public.rpc_create_attachment(
    'aaaaaaaa-0000-0000-0000-000000000001', :'biz', 'image/jpeg', 9999, null
  ),
  (:'att')::jsonb,
  'replaying create attachment returns the same row'
);

select throws_like(
  format($$select public.rpc_create_attachment(gen_random_uuid(), %L, 'image/gif', 100, null)$$, :'biz'),
  '%AZ_INVALID_INPUT%',
  'gif is refused'
);
select throws_like(
  format($$select public.rpc_create_attachment(gen_random_uuid(), %L, 'image/jpeg', 6000000, null)$$, :'biz'),
  '%AZ_INVALID_INPUT%',
  'over 5 MB is refused'
);

select public.rpc_create_sale(
  gen_random_uuid(), :'biz', now(), 5000, 5000, :'cash', null, null, 'Soap', null
) as sale \gset
select ((:'sale')::jsonb ->> 'transaction_id') as tx \gset

select public.rpc_link_attachment(
  gen_random_uuid(), :'biz', ((:'att')::jsonb ->> 'attachment_id')::uuid, :'tx'
) as linked \gset
select is(((:'linked')::jsonb ->> 'transaction_id'), :'tx', 'attachment links to the sale');

select is(
  (public.rpc_list_attachments(:'biz', :'tx') -> 0 ->> 'attachment_id'),
  ((:'att')::jsonb ->> 'attachment_id'),
  'list returns the linked paper'
);

select throws_like(
  format(
    $$insert into public.attachments (
      business_id, storage_path, mime_type, size_bytes, created_by
    ) values (%L, 'x/y.jpg', 'image/jpeg', 10, %L)$$,
    :'biz', :'uid'
  ),
  '%permission denied%',
  'members cannot insert attachments directly'
);

select tests.clear_auth();
select tests.authenticate(:'uid_other');
select throws_like(
  format(
    $$select public.rpc_create_attachment(gen_random_uuid(), %L, 'image/jpeg', 100, null)$$,
    :'biz'
  ),
  '%AZ_FORBIDDEN%',
  'another shop cannot create an attachment'
);
select is(
  (select count(*) from public.attachments where business_id = :'biz'),
  0::bigint,
  'another shop cannot read attachments'
);

select tests.clear_auth();
insert into public.business_plus_switches (business_id, plus_on, reason, updated_by) values (:'biz', false, 'test: Plus off', :'uid');
select tests.authenticate(:'uid');
select is(
  public.rpc_list_attachments(:'biz', :'tx'),
  '[]'::jsonb,
  'list is empty when the shop loses Plus'
);

select * from finish();
rollback;
