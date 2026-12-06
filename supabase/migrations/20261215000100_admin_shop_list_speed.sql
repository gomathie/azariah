-- The Admin console's two shop lists asked "may this admin see this shop?" once for every shop on the platform
-- before picking the 25 to show (public.admin_sees_shop(b.id), added in 20261212000100). Each question cost
-- about 3 ms, so at about 2,500 shops the list passed the 8-second limit and showed an error.
--
-- The rule is not changed (ADR-013 as amended on 2026-12-05): an admin who is also an account manager, and not
-- a superadmin, sees only the shops tagged to them. What changes is how often it is worked out: whether this
-- admin is limited is now asked once for the whole list, and a shop's tag is looked up by its key only when
-- the admin is limited.
--
-- Each step stops the migration if the text it expects is not there.
do $$
declare
  v_def text;
  v_fn text;
  v_old constant text := 'public.admin_sees_shop(b.id)';
  v_new constant text :=
    '(not (select public.admin_own_shops_only()) or exists (select 1 from public.shop_referrals sr '
    || 'where sr.business_id = b.id and sr.account_manager_id = (select auth.uid())))';
begin
  foreach v_fn in array array['rpc_admin_list_businesses', 'rpc_admin_search_businesses']
  loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = v_fn;
    if v_def is null or (position(v_old in v_def) = 0 and position('admin_own_shops_only' in v_def) = 0) then
      raise exception 'admin shop list speed: % has changed shape', v_fn;
    end if;
    if position(v_old in v_def) > 0 then
      execute replace(v_def, v_old, v_new);
    end if;
  end loop;
end $$;
