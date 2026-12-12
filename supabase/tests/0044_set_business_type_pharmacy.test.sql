begin;
create extension if not exists pgtap with schema extensions;
select plan(2);

-- 20261218000400: changing a shop's kind accepts "pharmacy", added by 20261218000100.
select ok(
  (select prosrc like '%''salon'', ''pharmacy'', ''other''%' from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'rpc_admin_set_business_type'),
  'an admin can change a shop to pharmacy');
select ok(
  (select pg_get_constraintdef(c.oid) like '%pharmacy%' from pg_constraint c
   where c.conname = 'businesses_business_type_check'),
  'the shop table accepts pharmacy as a kind');

select * from finish();
rollback;
