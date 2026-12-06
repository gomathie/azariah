begin;
create extension if not exists pgtap with schema extensions;
select plan(4);

-- The two shop lists work out the admin's limit once, not once per shop (migration 20261215000100).
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('rpc_admin_list_businesses', 'rpc_admin_search_businesses')
     and p.prosrc like '%admin_sees_shop(b.id)%'),
  0, 'neither shop list asks about each shop in turn');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('rpc_admin_list_businesses', 'rpc_admin_search_businesses')
     and p.prosrc like '%(select public.admin_own_shops_only())%' and p.prosrc like '%shop_referrals%'),
  2, 'both shop lists still hold the rule for an admin who is an account manager');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('rpc_admin_list_businesses', 'rpc_admin_search_businesses')
     and p.prosecdef and has_function_privilege('authenticated', p.oid, 'execute')
     and not has_function_privilege('anon', p.oid, 'execute')),
  2, 'both lists keep their grants: signed-in people only, never visitors');
select throws_ok(
  $$ select public.rpc_admin_list_businesses(null, 25, null) $$,
  null, null, 'someone who is not signed in as an admin is still refused');

select * from finish();
rollback;
