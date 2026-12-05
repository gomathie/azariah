begin;
create extension if not exists pgtap with schema extensions;
select plan(55);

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
select tests.create_user('zqc-super@example.test') as super \gset
select tests.create_user('zqc-am-a@example.test') as am_a \gset
select tests.create_user('zqc-am-b@example.test') as am_b \gset
select tests.create_user('zqc-owner1@example.test') as owner1 \gset
select tests.create_user('zqc-owner2@example.test') as owner2 \gset
select tests.create_user('zqc-owner3@example.test') as owner3 \gset
insert into public.platform_admins (user_id, note, is_super) values (:'super', 'test super', true);
-- Known prices and rules, whatever the local database held before. Payments on for every shop.
update public.billing_products set amount_minor = 3333, active = true where code = 'plus_1m';
update public.billing_products set amount_minor = 8000, active = true where code = 'plus_3m';
update public.billing_settings set payments_on = true;
update public.account_manager_settings set default_percent = 5, hold_days = 14, min_payout_minor = 5000;

select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqc-am-a@example.test', null, 'ZQCAAA1');
select public.rpc_admin_save_account_manager('zqc-am-b@example.test', 12.5, 'ZQCBBB1');
select public.rpc_admin_create_discount_code('ZQCQUARTER', 25);
select public.rpc_admin_create_discount_code('ZQCFREE100', 100);
-- Shop 1 came through A, shop 2 through B, shop 3 through nobody.
select tests.authenticate(:'owner1');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqc Shop One', 'retail', 'GH', 'Africa/Accra', 'GHS', 'ZQCAAA1') ->> 'business_id') as biz1 \gset
select tests.authenticate(:'owner2');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqc Shop Two', 'food', 'GH', 'Africa/Accra', 'GHS', 'ZQCBBB1', 'link') ->> 'business_id') as biz2 \gset
select tests.authenticate(:'owner3');
select (public.rpc_create_business_and_owner(gen_random_uuid(), 'Zqc Shop Three', 'retail', 'GH', 'Africa/Accra', 'GHS') ->> 'business_id') as biz3 \gset

-- 1. The share on a payment ------------------------------------------------------------------------------
select tests.authenticate(:'owner1');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz1', 'plus_3m') ->> 'reference' as ref1 \gset
select tests.clear_auth();
select is((select count(*) from public.commissions where business_id = :'biz1'), 0::bigint, 'a payment that is only started earns nothing');
select public.billing_apply_payment(:'ref1', 8000, 'GHS', 'mobile_money', now());
select is((select amount_minor from public.commissions where business_id = :'biz1'), 400::bigint, 'default_five_percent: 5% of 80.00 is 4.00');
select is((select percent from public.commissions where business_id = :'biz1'), 5::numeric, 'default_five_percent: the rate is on the row');
select is((select status from public.commissions where business_id = :'biz1'), 'owed', 'default_five_percent: owed');
select ok((select payable_at > now() + interval '13 days' and payable_at <= now() + interval '14 days' from public.commissions where business_id = :'biz1'), 'a share can be paid out 14 days after the payment');
select public.billing_apply_payment(:'ref1', 8000, 'GHS', 'mobile_money', now());
select is((select count(*) from public.commissions where business_id = :'biz1'), 1::bigint, 'commission_once_per_payment');
select is((select count(*) from public.audit_events where business_id = :'biz1' and action = 'commission.earned'), 1::bigint, 'the share is audited once');

select tests.authenticate(:'owner2');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz2', 'plus_3m') ->> 'reference' as ref2 \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref2', 8000, 'GHS');
select is((select amount_minor from public.commissions where business_id = :'biz2'), 1000::bigint, 'custom_rate: 12.5% of 80.00 is 10.00');

-- 7.5% of 33.33 is 2.49975: rounded down to 2.49.
select tests.authenticate(:'super');
select public.rpc_admin_set_shop_commission(:'biz2', 7.5);
select tests.authenticate(:'owner2');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz2', 'plus_1m') ->> 'reference' as ref2b \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref2b', 3333, 'GHS');
select is((select c.amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref2b'), 249::bigint, 'rounds_down');
select is((select c.percent from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref2b'), 7.5::numeric, 'shop_rate_beats_manager_rate');
select is((select c.amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref2'), 1000::bigint, 'shop_rate_change_does_not_touch_old_rows');

-- A discount: the share is counted on what the shop paid.
select tests.authenticate(:'owner1');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz1', 'plus_3m', 'ZQCQUARTER') ->> 'reference' as ref1d \gset
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz1', 'plus_3m', 'ZQCFREE100') ->> 'status' as free_status \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref1d', 6000, 'GHS');
select is((select c.base_amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref1d'), 6000::bigint, 'discount_base: counted on what was paid');
select is((select c.amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref1d'), 300::bigint, 'discount_base: 5% of 60.00');
select is(:'free_status'::text, 'paid'::text, 'a 100% code still turns Plus on');
select is((select count(*) from public.commissions where business_id = :'biz1'), 2::bigint, 'free_earns_nothing');

select tests.authenticate(:'owner3');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz3', 'plus_3m') ->> 'reference' as ref3 \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref3', 8000, 'GHS');
select is((select count(*) from public.commissions where business_id = :'biz3'), 0::bigint, 'unassigned_earns_nothing');
select is((select plus_until > now() from public.business_entitlements where business_id = :'biz3'), true, 'and the shop still gets its Plus');

-- The rate is copied at the moment of payment.
select tests.authenticate(:'super');
select public.rpc_admin_save_account_manager('zqc-am-a@example.test', 10);
select tests.authenticate(:'owner1');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz1', 'plus_3m') ->> 'reference' as ref1c \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref1c', 8000, 'GHS');
select is((select c.amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref1c'), 800::bigint, 'rate_snapshot: a new payment uses the new rate');
select is((select c.amount_minor from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref1'), 400::bigint, 'rate_snapshot: the old row keeps its rate');

-- Moving the shop changes future payments only.
select tests.authenticate(:'super');
select public.rpc_admin_assign_shop(:'biz1', :'am_b', 'Moved for the test');
select tests.authenticate(:'owner1');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz1', 'plus_3m') ->> 'reference' as ref1e \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref1e', 8000, 'GHS');
select is((select c.account_manager_id from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref1e'), :'am_b'::uuid, 'reassignment_future_only: the next payment goes to the new manager');
select is((select count(*) from public.commissions where business_id = :'biz1' and account_manager_id = :'am_a'), 3::bigint, 'reassignment_future_only: earlier rows stay with the first manager');

-- A manager who was turned off earns nothing new.
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am_b', false);
select tests.authenticate(:'owner2');
select public.rpc_billing_start_payment(gen_random_uuid(), :'biz2', 'plus_3m') ->> 'reference' as ref2c \gset
select tests.clear_auth();
select public.billing_apply_payment(:'ref2c', 8000, 'GHS');
select is((select count(*) from public.commissions c join public.billing_payments p on p.id = c.payment_id where p.reference = :'ref2c'), 0::bigint, 'inactive_manager_earns_nothing');
select tests.authenticate(:'super');
select public.rpc_admin_set_account_manager_active(:'am_b', true);
select tests.clear_auth();

-- 2. What the manager sees -------------------------------------------------------------------------------
-- A so far: 400 + 300 + 800 = 1500 from shop one. B: 1000 + 249 from shop two, 1000 from shop one (12.5%).
select tests.authenticate(:'am_a');
select public.rpc_my_referred_shops() as shops_a \gset
select public.rpc_my_commissions() as earn_a \gset
select is((:'shops_a'::jsonb ->> 'total')::int, 0, 'manager_sees_own_only: the shop that moved away is no longer listed');
select is(jsonb_array_length(:'earn_a'::jsonb -> 'rows'), 3, 'what was earned before the move is still theirs');
select is((:'earn_a'::jsonb -> 'totals' -> 0 ->> 'waiting_minor')::bigint, 1500::bigint, 'totals: inside the hold everything is waiting');
select is((:'earn_a'::jsonb -> 'totals' -> 0 ->> 'payable_minor')::bigint, 0::bigint, 'totals: nothing can be paid out yet');
select is((:'earn_a'::jsonb -> 'months' -> 0 ->> 'earned_minor')::bigint, 1500::bigint, 'this month''s line adds up');
select tests.authenticate(:'am_b');
select public.rpc_my_referred_shops() as shops_b \gset
select is((:'shops_b'::jsonb ->> 'total')::int, 2, 'manager_sees_own_only: two shops');
select ok(not (:'shops_b'::jsonb -> 'rows' -> 0 ? 'business_id') and not (:'shops_b'::jsonb -> 'rows' -> 0 ? 'id'), 'manager_sees_own_only: no shop id leaves the database');
select is((select r ->> 'state' from jsonb_array_elements(:'shops_b'::jsonb -> 'rows') r where r ->> 'name' = 'Zqc Shop Two'), 'never', 'a shop with no entry reads as not started');
select is((select (r ->> 'percent')::numeric from jsonb_array_elements(:'shops_b'::jsonb -> 'rows') r where r ->> 'name' = 'Zqc Shop Two'), 7.5::numeric, 'the shop''s own rate is shown');
select is((select (r ->> 'earned_minor')::bigint from jsonb_array_elements(:'shops_b'::jsonb -> 'rows') r where r ->> 'name' = 'Zqc Shop Two'), 1249::bigint, 'earned from the shop adds up');
select ok((select (r ->> 'plus_days_left')::int > 80 from jsonb_array_elements(:'shops_b'::jsonb -> 'rows') r where r ->> 'name' = 'Zqc Shop Two'), 'days of Plus left are shown');
select throws_like(format($$select public.rpc_get_dashboard_summary(%L, current_date, current_date)$$, :'biz2'), '%AZ_FORBIDDEN%', 'manager_cannot_read_books: the summary');
select is((select count(*) from public.transactions where business_id = :'biz2'), 0::bigint, 'manager_cannot_read_books: no entries');
select is((select count(*) from public.billing_payments where business_id = :'biz2'), 0::bigint, 'manager_cannot_read_books: not even the payments table');
select throws_like($$select public.rpc_admin_list_payouts()$$, '%AZ_FORBIDDEN%', 'only_superadmin_pays: a manager cannot see the payout list');
select throws_like($$select public.rpc_admin_mark_commissions_paid(array[gen_random_uuid()], 'X')$$, '%AZ_FORBIDDEN%', 'only_superadmin_pays: nor pay themselves');
select tests.clear_auth();

-- 3. Paying managers -------------------------------------------------------------------------------------
select tests.authenticate(:'super');
select is((select count(*) from jsonb_array_elements(public.rpc_admin_list_payouts() -> 'groups') g where g ->> 'account_manager_id' in (:'am_a', :'am_b')), 0::bigint, 'nothing is to pay while the hold runs');
select tests.clear_auth();
select array_agg(id order by created_at) as ids_a from public.commissions where account_manager_id = :'am_a' \gset
-- Every row in one test run has the same time, so the rows are picked by amount.
select id as first_a from public.commissions where account_manager_id = :'am_a' and amount_minor = 400 \gset
select id as last_a from public.commissions where account_manager_id = :'am_a' and amount_minor = 800 \gset
-- The hold is over for A's first two shares (400 and 300), not the third (800).
update public.commissions set payable_at = now() - interval '1 minute' where account_manager_id = :'am_a' and id <> :'last_a';
select tests.authenticate(:'super');
select g as group_a from jsonb_array_elements(public.rpc_admin_list_payouts() -> 'groups') g where g ->> 'account_manager_id' = :'am_a' \gset
select is((:'group_a'::jsonb ->> 'total_minor')::bigint, 700::bigint, 'the payout list adds up what is past its hold');
select is(:'group_a'::jsonb ->> 'above_minimum', 'false', 'below GHS 50.00 it is marked as not yet worth sending');
select throws_like(format($$select public.rpc_admin_mark_commissions_paid(%L, '  ')$$, :'ids_a'), '%AZ_INVALID_INPUT%', 'a payout needs a reference');
select is((public.rpc_admin_mark_commissions_paid(:'ids_a', 'MOMO-123') ->> 'updated')::int, 2, 'mark_paid: only the two past their hold');
select is((public.rpc_admin_mark_commissions_paid(:'ids_a', 'MOMO-123') ->> 'updated')::int, 0, 'mark_paid: asking again changes nothing');
select is((public.rpc_admin_cancel_commission(:'first_a', 'refund') ->> 'updated')::int, 0, 'cancel: a share already paid out stays');
select throws_like(format($$select public.rpc_admin_cancel_commission(%L, '')$$, :'last_a'), '%AZ_INVALID_INPUT%', 'cancel: a reason is needed');
select is((public.rpc_admin_cancel_commission(:'last_a', 'Payment refunded') ->> 'updated')::int, 1, 'cancel: an owed share is cancelled');
select is((select (m -> 'money' -> 0 ->> 'paid_out_minor')::bigint from jsonb_array_elements(public.rpc_admin_list_account_managers() -> 'rows') m where m ->> 'user_id' = :'am_a'), 700::bigint, 'the managers list shows what was paid out');
select is((select (m ->> 'shop_count')::int from jsonb_array_elements(public.rpc_admin_list_account_managers() -> 'rows') m where m ->> 'user_id' = :'am_b'), 2, 'and how many shops each has');
select tests.authenticate(:'am_a');
select public.rpc_my_commissions() as earn_a2 \gset
select is((:'earn_a2'::jsonb -> 'totals' -> 0 ->> 'paid_out_minor')::bigint, 700::bigint, 'totals: paid to you');
select is((:'earn_a2'::jsonb -> 'totals' -> 0 ->> 'waiting_minor')::bigint, 0::bigint, 'totals: a cancelled share is no longer waiting');
select is((select r ->> 'payout_reference' from jsonb_array_elements(:'earn_a2'::jsonb -> 'rows') r where r ->> 'status' = 'paid_out' limit 1), 'MOMO-123', 'the manager sees the payout reference');
select is((:'earn_a2'::jsonb -> 'months' -> 0 ->> 'earned_minor')::bigint, 700::bigint, 'a cancelled share is not counted as earned');
select tests.clear_auth();
select is((select count(*) from public.audit_events where action = 'commission.paid_out' and data ->> 'reference' = 'MOMO-123'), 1::bigint, 'a payout is audited once');
select is((select count(*) from public.audit_events where action = 'commission.cancelled' and entity_id = :'last_a'), 1::bigint, 'a cancelled share is audited');

select * from finish();
rollback;
