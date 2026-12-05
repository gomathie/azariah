begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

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
select tests.create_user('zqp-helper@example.test') as helper \gset
select tests.create_user('zqp-viewer@example.test') as viewer \gset
select tests.create_user('zqp-am@example.test') as am \gset
select tests.create_user('zqp-owner@example.test') as owner \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
update public.billing_settings set payments_on = true;

select tests.authenticate(:'super');
select public.rpc_admin_save_admin('zqp-helper@example.test', array['view_shops', 'plus']);
select public.rpc_admin_save_admin('zqp-viewer@example.test', array['view_shops', 'billing']);
select public.rpc_admin_save_account_manager('zqp-am@example.test', null, 'ZQPAAA1');
select throws_like($$select public.rpc_admin_save_admin('zqp-viewer@example.test', array['plus', 'everything'])$$, '%AZ_INVALID_INPUT%', 'an unknown right is still refused');
select ok((public.rpc_admin_whoami() -> 'rights') ? 'plus', 'a superadmin holds the new right');

select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqp Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz \gset
select is(public.has_plus(:'biz'), false, 'with payments on and nothing paid, the shop has no Plus');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'on', 'I would like it')$$, :'biz'), '%AZ_FORBIDDEN%', 'owner_cannot_grant: a shop cannot give itself Plus');

-- Who may ---------------------------------------------------------------------------------------------------
select tests.authenticate(:'viewer');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'on', 'Gift')$$, :'biz'), '%AZ_FORBIDDEN%', 'needs_the_right: an admin with other rights is refused');
select tests.authenticate(:'am');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'on', 'Gift')$$, :'biz'), '%AZ_FORBIDDEN%', 'an account manager without the right is refused');

-- On ------------------------------------------------------------------------------------------------------------
select tests.authenticate(:'helper');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'on', ' ')$$, :'biz'), '%AZ_INVALID_INPUT%', 'switching on needs a reason');
select throws_like(format($$select public.rpc_admin_set_business_plus(%L, 'maybe', 'Reason')$$, :'biz'), '%AZ_INVALID_INPUT%', 'an unknown mode is refused');
select is(public.rpc_admin_set_business_plus(:'biz', 'on', 'Demo for the market day') ->> 'plus_mode', 'on', 'an admin with the right switches Plus on');
select is((select (r ->> 'plus_mode') from jsonb_array_elements(public.rpc_admin_list_businesses('Zqp Shop')) r), 'on', 'the shop list shows it');
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), true, 'switched_on: the shop has Plus without paying');
select is(public.rpc_billing_status(:'biz') ->> 'plus_set', 'on', 'the shop is told the team switched it on');
select is((public.rpc_billing_status(:'biz') ->> 'has_plus')::boolean, true, 'and its status agrees');

-- Off, even while Azaria is free for everyone -----------------------------------------------------------------------
select tests.clear_auth();
update public.billing_settings set payments_on = false;
select tests.authenticate(:'helper');
select public.rpc_admin_set_business_plus(:'biz', 'off', 'Refunded after a dispute');
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), false, 'switched_off: no Plus even while payments are off for everyone');
select is(public.rpc_billing_status(:'biz') ->> 'plus_set', 'off', 'the shop is told the team switched it off');

-- Back to the usual rule ----------------------------------------------------------------------------------------------
select tests.authenticate(:'helper');
select is(public.rpc_admin_set_business_plus(:'biz', 'default') ->> 'plus_mode', 'default', 'going back to the usual rule needs no reason');
select tests.authenticate(:'owner');
select is(public.has_plus(:'biz'), true, 'default: payments are off, so the shop counts as having Plus again');
select is(public.rpc_billing_status(:'biz') ->> 'plus_set', null, 'and nothing says the team set it');

-- An account manager can be given the right by a superadmin -----------------------------------------------------------
select tests.authenticate(:'super');
select public.rpc_admin_save_admin('zqp-am@example.test', array['view_shops', 'plus']);
-- Since 20261212000100 a manager with admin rights acts only on shops tagged to them.
select public.rpc_admin_assign_shop(:'biz', :'am', 'Shop brought by this manager');
select tests.authenticate(:'am');
select is(public.rpc_admin_set_business_plus(:'biz', 'on', 'Shop I look after') ->> 'plus_mode', 'on', 'an account manager given the right can switch Plus for a shop tagged to them');
select tests.clear_auth();
select is((select count(*) from public.audit_events where business_id = :'biz' and action = 'billing.shop_plus_set'), 4::bigint, 'every change is in the audit trail');
select is((select data ->> 'reason' from public.audit_events where business_id = :'biz' and action = 'billing.shop_plus_set' and data ->> 'mode' = 'off'), 'Refunded after a dispute', 'with its reason');

select * from finish();
rollback;
