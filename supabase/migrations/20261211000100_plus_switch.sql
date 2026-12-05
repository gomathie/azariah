-- Azaria Plus for one shop, set by the Azaria team (ADR-010, amended 2026-12-05 by the owner).
--
-- Until now a shop had Plus only from paid time, a free trial, or because payments were off.
-- The owner asked that the team can switch Plus on or off for one shop. This is done by a
-- platform admin who holds the new right 'plus' (given by a superadmin, ADR-011), with a
-- reason, and is audited. It is still never granted by the shop's own browser.
--
--   on      the shop has Plus whatever it paid (a gift, a demo, a shop being helped)
--   off     the shop has no Plus whatever it paid or whether payments are on (abuse, a refund)
--   default the usual rule: paid time, trial, or payments off

create table public.business_plus_switches (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  plus_on boolean not null,
  reason text not null check (char_length(reason) between 3 and 500),
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);
alter table public.business_plus_switches enable row level security;
revoke all on public.business_plus_switches from anon, authenticated;
create trigger business_plus_switches_clean before insert or update on public.business_plus_switches
  for each row execute function public.clean_text_columns('reason');

-- What the team set for this shop: true, false, or null when nothing is set.
create or replace function public.plus_switch(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select s.plus_on from public.business_plus_switches s where s.business_id = p_business_id;
$$;
revoke all on function public.plus_switch(uuid) from public, anon, authenticated;

-- The one question every Plus feature asks. The team's switch comes first.
create or replace function public.has_plus(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.is_member(p_business_id) and coalesce(
    public.plus_switch(p_business_id),
    not public.billing_payments_on(p_business_id)
    or exists (
      select 1 from public.business_entitlements e
      where e.business_id = p_business_id and e.plus_until + public.billing_grace() > now()
    )
  );
$$;

-- The shop's own status says the same, and says when the team set it, so the screen can explain.
do $$
declare
  v_def text;
  v_old constant text := '''has_plus'', not v_on or coalesce(v_until + public.billing_grace() > now(), false),';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_billing_status';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'plus switch: the billing status has changed shape';
  end if;
  if position('plus_switch' in v_def) = 0 then
    execute replace(v_def, v_old, '''has_plus'', coalesce(public.plus_switch(p_business_id), not v_on or coalesce(v_until + public.billing_grace() > now(), false)),
    ''plus_set'', case public.plus_switch(p_business_id) when true then ''on'' when false then ''off'' end,');
  end if;
end $$;

-- The new right. A superadmin has every right; anyone else gets it from a superadmin.
alter table public.platform_admins drop constraint if exists platform_admins_rights_check;
alter table public.platform_admins
  add constraint platform_admins_rights_check
  check (rights <@ array['view_shops', 'edit_shops', 'suspend_shops', 'billing', 'plus']::text[]);

do $$
declare
  v_def text;
  v_old text;
begin
  v_old := 'array[''view_shops'', ''edit_shops'', ''suspend_shops'', ''billing'']::text[]';
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_admin_save_admin';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'plus switch: the function that saves an admin has changed shape';
  end if;
  execute replace(v_def, v_old, 'array[''view_shops'', ''edit_shops'', ''suspend_shops'', ''billing'', ''plus'']::text[]');

  v_old := '''["view_shops","edit_shops","suspend_shops","billing"]''::jsonb';
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'rpc_admin_whoami';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'plus switch: the function that tells an admin their rights has changed shape';
  end if;
  execute replace(v_def, v_old, '''["view_shops","edit_shops","suspend_shops","billing","plus"]''::jsonb');
end $$;

-- Setting it. A reason is needed to switch on or off; going back to the usual rule needs none.
create or replace function public.rpc_admin_set_business_plus(p_business_id uuid, p_mode text, p_reason text default null)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
begin
  perform public.assert_platform_admin('plus');
  if p_mode is null or p_mode not in ('on', 'off', 'default')
     or (p_mode <> 'default' and char_length(v_reason) not between 3 and 500) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if not exists (select 1 from public.businesses where id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if p_mode = 'default' then
    delete from public.business_plus_switches where business_id = p_business_id;
  else
    insert into public.business_plus_switches (business_id, plus_on, reason, updated_by)
    values (p_business_id, p_mode = 'on', v_reason, auth.uid())
    on conflict (business_id) do update
      set plus_on = excluded.plus_on, reason = excluded.reason, updated_at = now(), updated_by = excluded.updated_by;
  end if;
  perform public.audit(p_business_id, 'billing.shop_plus_set', 'business', p_business_id,
    jsonb_build_object('mode', p_mode, 'reason', nullif(v_reason, '')));
  return jsonb_build_object('id', p_business_id, 'plus_mode', p_mode);
end $$;
revoke all on function public.rpc_admin_set_business_plus(uuid, text, text) from public, anon;
grant execute on function public.rpc_admin_set_business_plus(uuid, text, text) to authenticated;

-- The shop lists say how each shop is set: 'on', 'off', or 'default'.
do $$
declare
  v_fn text;
  v_def text;
  v_old constant text := 'u.email as owner_email,';
begin
  foreach v_fn in array array['rpc_admin_list_businesses', 'rpc_admin_search_businesses']
  loop
    select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_fn;
    if v_def is null or position(v_old in v_def) = 0 then
      raise exception 'plus switch: % has no owner_email column to extend', v_fn;
    end if;
    if position('plus_mode' in v_def) = 0 then
      execute replace(v_def, v_old, v_old || '
      coalesce((select case when ps.plus_on then ''on'' else ''off'' end
                from public.business_plus_switches ps where ps.business_id = b.id), ''default'') as plus_mode,');
    end if;
  end loop;
end $$;
