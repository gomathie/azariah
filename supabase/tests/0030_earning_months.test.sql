begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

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

select tests.create_user('zqe-super@example.test') as super \gset
select tests.create_user('zqe-am@example.test') as am \gset
select tests.create_user('zqe-owner@example.test') as owner \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
update public.billing_products set amount_minor = 8000, active = true where code = 'plus_3m';
update public.billing_settings set payments_on = true;
update public.account_manager_settings set default_percent = 5, hold_days = 14, min_payout_minor = 5000, earning_months = null;

select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqe-am@example.test', null, 'ZQEAAA1');
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqe Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQEAAA1') ->> 'business_id') as biz \gset

-- 1. Setting the limit ------------------------------------------------------------------------------------
select throws_like($$select public.rpc_admin_save_commission_settings(5, 14, 5000, 6)$$, '%AZ_FORBIDDEN%', 'only a superadmin sets the limit');
select tests.authenticate(:'super');
select is((public.rpc_admin_list_account_managers() -> 'settings' ->> 'earning_months'), null, 'no_limit_by_default');
select throws_like($$select public.rpc_admin_save_commission_settings(5, 14, 5000, 0)$$, '%AZ_INVALID_INPUT%', 'a limit of 0 months is refused');
select throws_like($$select public.rpc_admin_save_commission_settings(5, 14, 5000, 121)$$, '%AZ_INVALID_INPUT%', 'a limit above 120 months is refused');
select is((public.rpc_admin_save_commission_settings(5, 14, 5000, 6) ->> 'earning_months')::int, 6, 'the limit is saved');
select is((public.rpc_admin_list_account_managers() -> 'settings' ->> 'earning_months')::int, 6, 'and listed with the other rules');
select public.rpc_admin_save_commission_settings(6, 10, 4000);
select tests.clear_auth();
select is((select earning_months from public.account_manager_settings), 6, 'older_site_keeps_limit: saving three values leaves the limit alone');
select is((select default_percent from public.account_manager_settings), 6::numeric, 'older_site_keeps_limit: and still saves the three');
select tests.authenticate(:'super');
select public.rpc_admin_save_commission_settings(5, 14, 5000, 6);

-- 2. Inside the time: the payment earns ---------------------------------------------------------------------
select tests.authenticate(:'owner');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz', 'plus_3m') ->> 'reference' as ref1 \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref1', 8000, 'GHS', 'mobile_money', now());
select is((select amount_minor from public.commissions where business_id = :'biz'), 400::bigint, 'within_limit: 5% of 80.00');

select tests.authenticate(:'am');
select is((public.rpc_my_account_manager() ->> 'earning_months')::int, 6, 'the manager is told the limit');
select ok((select (r ->> 'earns_until')::timestamptz > now() + interval '5 months' from jsonb_array_elements(public.rpc_my_referred_shops() -> 'rows') r), 'the manager sees the last earning day of a shop');
select tests.clear_auth();

-- 3. After the time: the payment earns nothing, earlier shares stay ------------------------------------------
update public.shop_referrals set assigned_at = now() - interval '6 months 1 day' where business_id = :'biz';
select tests.authenticate(:'owner');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz', 'plus_3m') ->> 'reference' as ref2 \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref2', 8000, 'GHS', 'mobile_money', now());
select is((select count(*) from public.commissions where business_id = :'biz'), 1::bigint, 'after_limit: the payment earns nothing');
select is((select status from public.billing_payments where reference = :'ref2'), 'paid', 'after_limit: the shop''s payment still goes through');
select is((select amount_minor from public.commissions where business_id = :'biz'), 400::bigint, 'after_limit: the earlier share is untouched');
select tests.authenticate(:'am');
select ok((select (r ->> 'earns_until')::timestamptz < now() from jsonb_array_elements(public.rpc_my_referred_shops() -> 'rows') r), 'the manager sees that the time is over');

-- 4. No limit again: earns again ------------------------------------------------------------------------------
select tests.authenticate(:'super');
select public.rpc_admin_save_commission_settings(5, 14, 5000, null);
select tests.authenticate(:'owner');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz', 'plus_3m') ->> 'reference' as ref3 \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref3', 8000, 'GHS', 'mobile_money', now());
select is((select count(*) from public.commissions where business_id = :'biz'), 2::bigint, 'limit_removed: the next payment earns');
select tests.authenticate(:'am');
select is((select r ->> 'earns_until' from jsonb_array_elements(public.rpc_my_referred_shops() -> 'rows') r), null, 'limit_removed: no last day is shown');
select tests.clear_auth();

select * from finish();
rollback;
