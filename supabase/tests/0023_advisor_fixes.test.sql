begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

-- The sign-up trigger cannot be called through the API.
select ok(not has_function_privilege('anon', 'public.handle_new_user()', 'execute'), 'anon cannot call handle_new_user');
select ok(not has_function_privilege('authenticated', 'public.handle_new_user()', 'execute'), 'signed-in users cannot call handle_new_user');

-- The trigger still runs on sign-up and makes a profile.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('dddd0000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'advisor-check@example.test', crypt('password123', gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', '{}', now(), now());
select ok(exists (select 1 from public.profiles where id = 'dddd0000-0000-0000-0000-000000000001'), 'sign-up still makes a profile');

-- The new indexes exist.
select has_index('public', 'money_movements', 'money_movements_money_account_idx', 'index on movements by account');
select has_index('public', 'documents', 'documents_transaction_idx', 'index on documents by transaction');

-- The profile policies ask for the user once per query.
select ok((select qual from pg_policies where tablename = 'profiles' and policyname = 'profiles_select_own') ~ 'SELECT auth\.uid\(\)', 'select policy uses (select auth.uid())');
select ok((select with_check from pg_policies where tablename = 'profiles' and policyname = 'profiles_update_own') ~ 'SELECT auth\.uid\(\)', 'update policy uses (select auth.uid())');

select * from finish();
rollback;
