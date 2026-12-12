-- One shop per account (owner's word of 2026-12-12: "when someone creates an account they should be able to
-- create only one shop. they can create an additional shop or branch only when they are on subscribed plus, or
-- it has been turned on for them by an admin").
--
-- * The first shop is always allowed.
-- * A further shop is allowed when one of the shops this person owns has
--     - a paid Azaria Plus period still running (with the usual grace days), or
--     - Azaria Plus switched on for it by the team (rpc_admin_set_business_plus), or
--     - the "All your shops" early feature (branches) switched on for it by the team.
-- * "Every shop counts as Plus while payments are off" does NOT count here: otherwise the rule would let
--   everyone through today, when nobody can subscribe. This is the agent's reading of "subscribed".
-- * Shops people already own are untouched; the rule only stops a new one.
-- * The database decides. A repeat of a call that already went through still returns its first answer.

create or replace function public.may_add_shop(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select not exists (
      select 1 from public.business_memberships m
      where m.user_id = p_user_id and m.role = 'owner' and m.status = 'active')
    or exists (
      select 1 from public.business_memberships m
      where m.user_id = p_user_id and m.role = 'owner' and m.status = 'active'
        and (
          coalesce(public.plus_switch(m.business_id), false)
          or public.feature_switched_on(m.business_id, 'branches')
          or exists (select 1 from public.business_entitlements e
                     where e.business_id = m.business_id and e.plus_until + public.billing_grace() > now())
        ));
$$;
revoke all on function public.may_add_shop(uuid) from public, anon, authenticated;

-- What the set-up screen needs to know before the person types anything.
create or replace function public.rpc_shop_allowance()
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'owned', (select count(*) from public.business_memberships m
              where m.user_id = auth.uid() and m.role = 'owner' and m.status = 'active'),
    'may_add', auth.uid() is not null and public.may_add_shop(auth.uid()));
$$;
revoke all on function public.rpc_shop_allowance() from public, anon;
grant execute on function public.rpc_shop_allowance() to authenticated;

-- The check goes into create_business_core, the one place a shop is made: after its own checks of the name,
-- kind and time zone (so a mistake there is still reported as such) and before anything is saved. A repeat of a
-- call that already went through is answered earlier, by rpc_create_business_and_owner, and never reaches it.
do $$
declare
  v_def text;
  v_anchor constant text := '  insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)';
  v_added constant text := E'  -- One shop per account, unless Plus or the team allows more (20261218000500).\n'
    || E'  if not public.may_add_shop(auth.uid()) then\n'
    || E'    raise exception ''AZ_SHOP_LIMIT'' using errcode = ''22023'';\n'
    || E'  end if;\n\n';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'create_business_core';
  if v_def is null or position(v_anchor in v_def) = 0 then
    raise exception 'one shop per account: create_business_core has changed shape';
  end if;
  if position('may_add_shop' in v_def) = 0 then
    execute replace(v_def, v_anchor, v_added || v_anchor);
  end if;
end $$;
