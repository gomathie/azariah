-- An account manager who is given admin rights sees and acts on their own shops only (ADR-013, amended
-- 2026-12-05 by the owner: "managers see only shops under them or tagged to them").
--
-- The rule: a platform admin who is not a superadmin and who has a row in account_managers is limited to the
-- shops whose shop_referrals row names them. A superadmin is never limited. The limit holds in the shop lists,
-- in opening a shop, in every per-shop switch, and in the row-level check that lets an admin read an opened
-- shop, so a shop moved to someone else is closed to them at once. The dashboard and the accounts list cover
-- the whole platform, so a limited admin is refused there.

create or replace function public.admin_own_shops_only()
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.platform_admins a where a.user_id = auth.uid() and not a.is_super)
     and exists (select 1 from public.account_managers m where m.user_id = auth.uid());
$$;

create or replace function public.admin_sees_shop(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select not public.admin_own_shops_only()
      or exists (select 1 from public.shop_referrals r
                 where r.business_id = p_business_id and r.account_manager_id = auth.uid());
$$;

create or replace function public.assert_admin_sees_shop(p_business_id uuid)
returns void
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if not public.admin_sees_shop(p_business_id) then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
end $$;

create or replace function public.assert_admin_sees_all()
returns void
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if public.admin_own_shops_only() then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;
end $$;

-- Helpers for other functions only; nobody calls them through the API.
revoke all on function public.admin_own_shops_only() from public, anon, authenticated;
revoke all on function public.admin_sees_shop(uuid) from public, anon, authenticated;
revoke all on function public.assert_admin_sees_shop(uuid) from public, anon, authenticated;
revoke all on function public.assert_admin_sees_all() from public, anon, authenticated;

-- Reading or changing an opened shop: the session is not enough once the shop is no longer theirs.
create or replace function public.has_support_access(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.support_sessions s
    where s.admin_id = auth.uid() and s.business_id = p_business_id and s.expires_at > now()
  ) and public.has_admin_right('view_shops') and public.admin_sees_shop(p_business_id);
$$;

create or replace function public.has_support_edit(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.support_sessions s
    where s.admin_id = auth.uid() and s.business_id = p_business_id and s.expires_at > now() and s.can_edit
  ) and public.has_admin_right('edit_shops') and public.admin_sees_shop(p_business_id);
$$;

-- The live functions are extended in place, so nothing else about them changes. Each step stops the migration
-- if the text it expects is not there.
do $$
declare
  v_def text;
  v_step record;
begin
  for v_step in
    select * from (values
      -- Per-shop actions: refuse a shop that is not theirs.
      ('rpc_admin_open_business',
       'perform public.assert_platform_admin(case when v_edit then ''edit_shops'' else ''view_shops'' end);',
       E'\n  perform public.assert_admin_sees_shop(p_business_id);', 'assert_admin_sees_shop'),
      ('rpc_admin_set_business_plus', 'perform public.assert_platform_admin(''plus'');',
       E'\n  perform public.assert_admin_sees_shop(p_business_id);', 'assert_admin_sees_shop'),
      ('rpc_admin_set_business_status', 'perform public.assert_platform_admin(''suspend_shops'');',
       E'\n  perform public.assert_admin_sees_shop(p_business_id);', 'assert_admin_sees_shop'),
      ('rpc_admin_set_business_payments', 'perform public.assert_platform_admin(''billing'');',
       E'\n  perform public.assert_admin_sees_shop(p_business_id);', 'assert_admin_sees_shop'),
      -- Whole-platform figures and the accounts list: not for a limited admin.
      ('rpc_admin_dashboard', 'perform public.assert_platform_admin();',
       E'\n  perform public.assert_admin_sees_all();', 'assert_admin_sees_all'),
      ('rpc_admin_overview', 'perform public.assert_platform_admin();',
       E'\n  perform public.assert_admin_sees_all();', 'assert_admin_sees_all'),
      ('rpc_admin_list_accounts', 'perform public.assert_platform_admin();',
       E'\n  perform public.assert_admin_sees_all();', 'assert_admin_sees_all'),
      ('rpc_admin_search_accounts', 'perform public.assert_platform_admin();',
       E'\n  perform public.assert_admin_sees_all();', 'assert_admin_sees_all'),
      -- What the console is told about the signed-in admin, and about each admin in the team list.
      ('rpc_admin_whoami', '''is_super'', coalesce(a.is_super, false),',
       E'\n    ''own_shops_only'', public.admin_own_shops_only(),', 'own_shops_only'),
      ('rpc_admin_list_admins', '''is_me'', a.user_id = auth.uid()',
       E',\n      ''own_shops_only'', not a.is_super and exists (select 1 from public.account_managers m where m.user_id = a.user_id)',
       'own_shops_only')
    ) as s(fn, anchor, added, marker)
  loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = v_step.fn;
    if v_def is null or position(v_step.anchor in v_def) = 0 then
      raise exception 'manager admin scope: % has changed shape', v_step.fn;
    end if;
    if position(v_step.marker in v_def) = 0 then
      execute replace(v_def, v_step.anchor, v_step.anchor || v_step.added);
    end if;
  end loop;
end $$;

-- The two shop lists: only their shops.
do $$
declare
  v_def text;
  v_step record;
begin
  for v_step in
    select * from (values
      ('rpc_admin_list_businesses', 'where (p_before is null or b.created_at < p_before)',
       'where public.admin_sees_shop(b.id) and (p_before is null or b.created_at < p_before)'),
      ('rpc_admin_search_businesses', 'where (v_like is null or b.name ilike',
       'where public.admin_sees_shop(b.id) and (v_like is null or b.name ilike')
    ) as s(fn, anchor, changed)
  loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = v_step.fn;
    if v_def is null or (position(v_step.anchor in v_def) = 0 and position('admin_sees_shop' in v_def) = 0) then
      raise exception 'manager admin scope: % has changed shape', v_step.fn;
    end if;
    if position('admin_sees_shop' in v_def) = 0 then
      execute replace(v_def, v_step.anchor, v_step.changed);
    end if;
  end loop;
end $$;
