begin;
create extension if not exists pgtap with schema extensions;
select plan(85);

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
-- The local database also holds data from browser tests, so codes and names here start with ZQM.
select tests.create_user('zqm-super@example.test') as super \gset
select tests.create_user('zqm-admin@example.test') as admin_all \gset
select tests.create_user('zqm-am1@example.test') as am1 \gset
select tests.create_user('zqm-am2@example.test') as am2 \gset
select tests.create_user('zqm-plain@example.test') as plain \gset
select tests.create_user('zqm-owner@example.test') as owner \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
insert into public.platform_admins (user_id, note, is_super, rights)
  values (:'admin_all', 'every right, not super', false, array['view_shops', 'edit_shops', 'suspend_shops', 'billing']);
update public.billing_settings set payments_on = false;
update public.account_manager_settings set default_percent = 5, hold_days = 14, min_payout_minor = 5000;
update public.profiles set display_name = 'Kofi Mensah' where id = :'am2';

-- 1. A superadmin adds managers ------------------------------------------------------------------------
select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqm-am1@example.test') as saved_1 \gset
select is((:'saved_1'::jsonb ->> 'effective_percent')::numeric, 5::numeric, 'superadmin_adds_manager: the default rate is 5');
select matches(:'saved_1'::jsonb ->> 'code', '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$', 'superadmin_adds_manager: a six-character code with no look-alike letters');
select :'saved_1'::jsonb ->> 'code' as code_1 \gset
select public.rpc_admin_save_account_manager(' ZQM-AM2@example.test ', 15, 'zqm-kofi7', 'Makola market') as saved_2 \gset
select is(:'saved_2'::jsonb ->> 'code', 'ZQMKOFI7', 'custom_rate_and_code: the code is stored in capitals without the dash');
select is((:'saved_2'::jsonb ->> 'effective_percent')::numeric, 15::numeric, 'custom_rate_and_code: the manager''s own rate');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-am1@example.test', null, 'ZQMKOFI7')$$, '%AZ_CODE_TAKEN%', 'code_taken');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-am1@example.test', 51)$$, '%AZ_INVALID_INPUT%', 'a rate above 50 is refused');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-am1@example.test', 5.555)$$, '%AZ_INVALID_INPUT%', 'a rate with three decimals is refused');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-am1@example.test', null, 'ab')$$, '%AZ_INVALID_INPUT%', 'a code shorter than four characters is refused');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-nobody@example.test')$$, '%AZ_NOT_FOUND%', 'a person with no account cannot be made a manager');
select is((select r ->> 'code' from jsonb_array_elements(public.rpc_admin_list_account_managers() -> 'rows') r where r ->> 'user_id' = :'am1'), :'code_1', 'saving again without a code keeps the code');

select public.rpc_admin_save_commission_settings(12, 14, 5000);
select is((select (r ->> 'effective_percent')::numeric from jsonb_array_elements(public.rpc_admin_list_account_managers() -> 'rows') r where r ->> 'user_id' = :'am1'), 12::numeric, 'default_rate_changes: a manager without a rate follows it');
select is((select (r ->> 'effective_percent')::numeric from jsonb_array_elements(public.rpc_admin_list_account_managers() -> 'rows') r where r ->> 'user_id' = :'am2'), 15::numeric, 'default_rate_changes: a manager with a rate keeps it');
select throws_like($$select public.rpc_admin_save_commission_settings(60, 14, 5000)$$, '%AZ_INVALID_INPUT%', 'a default above 50 is refused');
select throws_like($$select public.rpc_admin_save_commission_settings(5, 91, 5000)$$, '%AZ_INVALID_INPUT%', 'a hold longer than 90 days is refused');
select public.rpc_admin_save_commission_settings(5, 14, 5000);
select tests.clear_auth();

-- 2. Only a superadmin -----------------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Plain Shop', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz_plain \gset
-- One shop per account (20261218000500): the team lets this owner keep several shops.
select tests.clear_auth();
insert into public.business_features (business_id, feature) values (:'biz_plain', 'branches');
select tests.authenticate(:'owner');
select tests.authenticate(:'admin_all');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-plain@example.test')$$, '%AZ_FORBIDDEN%', 'only_superadmin: an admin with every right cannot add a manager');
select throws_like(format($$select public.rpc_admin_set_account_manager_active(%L, false)$$, :'am1'), '%AZ_FORBIDDEN%', 'only_superadmin: nor turn one off');
select throws_like($$select public.rpc_admin_list_account_managers()$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor list them');
select throws_like($$select public.rpc_admin_save_commission_settings(5, 14, 5000)$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor change the rules');
select throws_like(format($$select public.rpc_admin_assign_shop(%L, %L, 'because')$$, :'biz_plain', :'am1'), '%AZ_FORBIDDEN%', 'only_superadmin: nor assign a shop');
select throws_like(format($$select public.rpc_admin_set_shop_commission(%L, 8)$$, :'biz_plain'), '%AZ_FORBIDDEN%', 'only_superadmin: nor set a shop''s rate');
select throws_like($$select public.rpc_admin_list_unassigned_shops()$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor see who shops named');
select throws_like(format($$select public.rpc_admin_shop_referral(%L)$$, :'biz_plain'), '%AZ_FORBIDDEN%', 'only_superadmin: nor see a shop''s manager');
select throws_like($$select public.rpc_admin_list_payouts()$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor see what is to pay');
select throws_like($$select public.rpc_admin_mark_commissions_paid(array[gen_random_uuid()], 'MOMO-1')$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor record a payout');
select throws_like($$select public.rpc_admin_cancel_commission(gen_random_uuid(), 'refund')$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor cancel a share');
select throws_like($$select public.rpc_my_referred_shops()$$, '%AZ_FORBIDDEN%', 'an admin is not a manager');
select tests.authenticate(:'plain');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-plain@example.test')$$, '%AZ_FORBIDDEN%', 'only_superadmin: an ordinary person cannot make themselves a manager');
select throws_like($$select public.rpc_admin_list_account_managers()$$, '%AZ_FORBIDDEN%', 'only_superadmin: nor list managers');
select ok(public.rpc_my_account_manager() is null, 'my_account_manager: nothing for an ordinary person');
select throws_like($$select public.rpc_my_referred_shops()$$, '%AZ_FORBIDDEN%', 'an ordinary person has no manager page');
select throws_like($$select public.rpc_my_commissions()$$, '%AZ_FORBIDDEN%', 'an ordinary person has no earnings page');
select throws_ok($$select * from public.account_managers$$, '42501', null, 'tables_closed: account_managers');
select throws_ok($$select * from public.account_manager_settings$$, '42501', null, 'tables_closed: account_manager_settings');
select throws_ok($$select * from public.shop_referrals$$, '42501', null, 'tables_closed: shop_referrals');
select throws_ok($$select * from public.commissions$$, '42501', null, 'tables_closed: commissions');
select throws_ok($$select public.create_business_core(gen_random_uuid(), 'Zqm X', 'retail', 'GH', 'Africa/Accra', 'GHS')$$, '42501', null, 'the inner set-up function cannot be called from the browser');
select throws_ok($$select public.record_commission(gen_random_uuid())$$, '42501', null, 'nobody can write a share from the browser');

-- 3. A manager is not an admin ---------------------------------------------------------------------------
select tests.authenticate(:'am1');
select throws_like($$select public.rpc_admin_save_account_manager('zqm-am1@example.test', 50)$$, '%AZ_FORBIDDEN%', 'a manager cannot change their own rate');
select throws_like($$select public.rpc_admin_search_accounts()$$, '%AZ_FORBIDDEN%', 'manager_is_not_admin: accounts');
select throws_like($$select public.rpc_admin_search_businesses()$$, '%AZ_FORBIDDEN%', 'manager_is_not_admin: shops');
select throws_like($$select public.rpc_admin_dashboard()$$, '%AZ_FORBIDDEN%', 'manager_is_not_admin: dashboard');
select throws_like(format($$select public.rpc_admin_open_business(%L)$$, :'biz_plain'), '%AZ_FORBIDDEN%', 'manager_is_not_admin: opening a shop');
select is(public.is_platform_admin(), false, 'manager_is_not_admin: not a platform admin');
select is(public.rpc_my_account_manager() ->> 'code', :'code_1', 'my_account_manager: the manager sees their code');
select is((public.rpc_my_account_manager() ->> 'effective_percent')::numeric, 5::numeric, 'my_account_manager: and their rate');
select is(public.rpc_my_account_manager() ->> 'payments_on', 'false', 'my_account_manager: and that shops do not pay yet');
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am1', false);
select tests.authenticate(:'am1');
select ok(public.rpc_my_account_manager() is null, 'my_account_manager: nothing once turned off');
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am1', true);
select tests.clear_auth();
select is((select count(*) from public.audit_events where entity_id = :'am1' and action = 'account_manager.saved'), 1::bigint, 'audited: saved');
select is((select count(*) from public.audit_events where entity_id = :'am1' and action in ('account_manager.deactivated', 'account_manager.activated')), 2::bigint, 'audited: turned off and on');
select ok((select count(*) from public.audit_events where action = 'account_manager.settings_saved') >= 2, 'audited: the rules');

-- 4. Linking a shop at set-up ----------------------------------------------------------------------------
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Code Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMKOFI7') ->> 'business_id') as biz_code \gset
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Link Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', ' zqm-kofi7 ', 'link') ->> 'business_id') as biz_link \gset
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Heard Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', null, 'code', 'Ama at Makola, 024 555 0101') ->> 'business_id') as biz_heard \gset
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Wrong Code Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMNOPE9') ->> 'business_id') as biz_wrong \gset
select (public.rpc_create_business_and_owner(
  p_client_operation_id => gen_random_uuid(), p_name => 'Zqm Old Phone Shop', p_business_type => 'retail',
  p_country_code => 'GH', p_timezone => 'Africa/Accra', p_currency_code => 'GHS') ->> 'business_id') as biz_old \gset
select gen_random_uuid() as op_replay \gset
select (public.rpc_create_business_and_owner(:'op_replay', 'Zqm Replay Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMKOFI7') ->> 'business_id') as biz_replay \gset
select is(public.rpc_create_business_and_owner(:'op_replay', 'Zqm Replay Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMKOFI7') ->> 'business_id', :'biz_replay', 'replay_once: the same answer the second time');
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am2', false);
select tests.authenticate(:'owner');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Late Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMKOFI7', 'link') ->> 'business_id') as biz_late \gset
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am2', true);
select tests.authenticate(:'am2');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqm Own Shop', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQMKOFI7') ->> 'business_id') as biz_own \gset
select tests.clear_auth();

select is((select account_manager_id from public.shop_referrals where business_id = :'biz_code'), :'am2'::uuid, 'code_links_shop');
select is((select source from public.shop_referrals where business_id = :'biz_code'), 'code', 'code_links_shop: the source is the typed code');
select is((select account_manager_id from public.shop_referrals where business_id = :'biz_link'), :'am2'::uuid, 'code_matching_is_forgiving');
select is((select source from public.shop_referrals where business_id = :'biz_link'), 'link', 'link_source_kept');
select ok((select account_manager_id is null and heard_from = 'Ama at Makola, 024 555 0101' from public.shop_referrals where business_id = :'biz_heard'), 'heard_from_only');
select ok((select account_manager_id is null and heard_from = 'ZQMNOPE9' from public.shop_referrals where business_id = :'biz_wrong'), 'an unknown code is kept as a hint, with no error');
select ok((select account_manager_id is null and heard_from = 'ZQMKOFI7' from public.shop_referrals where business_id = :'biz_late'), 'inactive_code_is_kept_as_hint');
select ok((select account_manager_id is null from public.shop_referrals where business_id = :'biz_own'), 'no_self_referral');
select is((select count(*) from public.shop_referrals where business_id = :'biz_old'), 0::bigint, 'six_args_still_work: a shop with no code has no row');
select is((select count(*) from public.businesses where name = 'Zqm Replay Shop'), 1::bigint, 'replay_once: one shop');
select is((select count(*) from public.shop_referrals where business_id = :'biz_replay'), 1::bigint, 'replay_once: one link');
select is((select count(*) from public.audit_events where business_id = :'biz_code' and action = 'shop.referred'), 1::bigint, 'a link made at set-up is audited');
select is((select count(*) from public.money_accounts where business_id = :'biz_code'), 2::bigint, 'the shop is still set up as before');

-- 5. Who is behind a code --------------------------------------------------------------------------------
set local role anon;
select is(public.public_referral_inviter('zqm kofi7'), '{"valid": true, "name": "Kofi"}'::jsonb, 'a link shows the first name of the person who sent it');
select is(public.public_referral_inviter(:'code_1'), '{"valid": true, "name": null}'::jsonb, 'a name that was never set is not shown');
select is(public.public_referral_inviter('ZQMNOPE9'), '{"valid": false, "name": null}'::jsonb, 'an unknown code is not valid');
select is(public.public_referral_inviter(''), '{"valid": false, "name": null}'::jsonb, 'an empty code is not valid');
select throws_ok($$select public.rpc_my_account_manager()$$, '42501', null, 'a visitor cannot ask about managers');
select tests.clear_auth();

-- 6. Assigning by hand -----------------------------------------------------------------------------------
select tests.authenticate(:'super');
select ok((select bool_or(r ->> 'heard_from' = 'Ama at Makola, 024 555 0101') from jsonb_array_elements(public.rpc_admin_list_unassigned_shops(null, 50)) r), 'the answer to "who told you" reaches the superadmin');
select throws_like(format($$select public.rpc_admin_assign_shop(%L, %L, '  ')$$, :'biz_heard', :'am1'), '%AZ_INVALID_INPUT%', 'assign_by_hand: a reason is needed');
select throws_like(format($$select public.rpc_admin_assign_shop(%L, %L, 'x')$$, :'biz_own', :'am2'), '%AZ_INVALID_INPUT%', 'assign_by_hand: not to a manager who works in the shop');
select throws_like(format($$select public.rpc_admin_assign_shop(%L, %L, 'x')$$, :'biz_heard', :'plain'), '%AZ_NOT_FOUND%', 'assign_by_hand: not to someone who is not a manager');
select throws_like(format($$select public.rpc_admin_assign_shop(%L, null, 'x', 8)$$, :'biz_heard'), '%AZ_INVALID_INPUT%', 'assign_by_hand: no rate without a manager');
select public.rpc_admin_assign_shop(:'biz_heard', :'am1', 'Ama is her sister');
select is(public.rpc_admin_shop_referral(:'biz_heard') ->> 'account_manager_id', :'am1', 'assign_by_hand: assigned');
select is(public.rpc_admin_shop_referral(:'biz_heard') ->> 'heard_from', 'Ama at Makola, 024 555 0101', 'assign_by_hand: the answer is kept');
select is((public.rpc_admin_shop_referral(:'biz_heard') ->> 'effective_percent')::numeric, 5::numeric, 'a shop with no rate follows the manager');
select public.rpc_admin_assign_shop(:'biz_heard', :'am2', 'Moved to Kofi', 8);
select is((public.rpc_admin_shop_referral(:'biz_heard') ->> 'effective_percent')::numeric, 8::numeric, 'assign_by_hand: moved, with a rate for this shop');
select public.rpc_admin_set_shop_commission(:'biz_heard', null);
select is((public.rpc_admin_shop_referral(:'biz_heard') ->> 'effective_percent')::numeric, 15::numeric, 'shop_rate_null_follows_manager');
select throws_like(format($$select public.rpc_admin_set_shop_commission(%L, 60)$$, :'biz_heard'), '%AZ_INVALID_INPUT%', 'a shop rate above 50 is refused');
select throws_like(format($$select public.rpc_admin_set_shop_commission(%L, 8)$$, :'biz_old'), '%AZ_NOT_FOUND%', 'a shop with no manager cannot have a rate');
select public.rpc_admin_assign_shop(:'biz_heard', null, 'Asked to be removed');
select ok(public.rpc_admin_shop_referral(:'biz_heard') ->> 'account_manager_id' is null, 'assign_by_hand: unlinked');
select public.rpc_admin_set_account_manager_active(:'am1', false);
select throws_like(format($$select public.rpc_admin_assign_shop(%L, %L, 'x')$$, :'biz_heard', :'am1'), '%AZ_INVALID_INPUT%', 'assign_by_hand: not to a manager who was turned off');
select tests.clear_auth();
select is((select count(*) from public.audit_events where business_id = :'biz_heard' and action = 'shop.referral_changed'), 3::bigint, 'assign_by_hand: each change is audited');
select is((select count(*) from public.audit_events where business_id = :'biz_heard' and action = 'commission.shop_rate_set'), 1::bigint, 'a shop rate change is audited');

select * from finish();
rollback;
