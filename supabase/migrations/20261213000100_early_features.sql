-- Early features (ADR-015): new Azaria Plus tools that stay hidden until the Azaria team switches one on for
-- one shop. Owner's word of 2026-12-05: "build 1-8 and hide for now. we will activate for some business only."
--
-- * business_features holds one row per (shop, feature) that is on. No row means off. No grants: only the
--   functions below touch it.
-- * A shop sees a feature when the team switched it on AND the shop has Plus (has_plus). While payments are
--   off every shop has Plus, so the team's switch alone decides.
-- * Only a platform admin with the right `plus` switches a feature, and an account manager with that right
--   only for shops tagged to them (20261212000100). Every change is audited.
-- * A shop's own browser can never switch a feature on.

create or replace function public.early_features() returns text[]
language sql immutable
set search_path = public, pg_temp
as $$
  select array['collect', 'branding', 'oversight', 'weekly_summary', 'stock', 'loan_record', 'branches', 'tax']::text[];
$$;
revoke all on function public.early_features() from public, anon, authenticated;

create table public.business_features (
  business_id uuid not null references public.businesses (id) on delete cascade,
  feature text not null check (feature = any (public.early_features())),
  enabled_at timestamptz not null default now(),
  enabled_by uuid references auth.users (id) on delete set null,
  primary key (business_id, feature)
);
alter table public.business_features enable row level security;
revoke all on public.business_features from public, anon, authenticated;

-- The team's switch alone, with no question of who is asking. For pages a customer or a lender opens by link.
create or replace function public.feature_switched_on(p_business_id uuid, p_feature text)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.business_features f where f.business_id = p_business_id and f.feature = p_feature);
$$;
revoke all on function public.feature_switched_on(uuid, text) from public, anon, authenticated;

-- What a member of the shop gets: the switch and Plus.
create or replace function public.has_feature(p_business_id uuid, p_feature text)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.has_plus(p_business_id) and public.feature_switched_on(p_business_id, p_feature);
$$;
revoke all on function public.has_feature(uuid, text) from public, anon;
grant execute on function public.has_feature(uuid, text) to authenticated;

create or replace function public.assert_feature(p_business_id uuid, p_feature text)
returns void
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  if not public.has_feature(p_business_id, p_feature) then
    raise exception 'AZ_FEATURE_OFF' using errcode = '42501';
  end if;
end $$;
revoke all on function public.assert_feature(uuid, text) from public, anon, authenticated;

-- The features this shop has, for the app to decide what to show.
create or replace function public.rpc_my_features(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  if not public.has_plus(p_business_id) then
    return '[]'::jsonb;
  end if;
  return coalesce((select jsonb_agg(f.feature order by f.feature) from public.business_features f
                   where f.business_id = p_business_id), '[]'::jsonb);
end $$;
revoke all on function public.rpc_my_features(uuid) from public, anon;
grant execute on function public.rpc_my_features(uuid) to authenticated;

-- Admin: which features a shop has.
create or replace function public.rpc_admin_business_features(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_platform_admin('plus');
  perform public.assert_admin_sees_shop(p_business_id);
  return jsonb_build_object(
    'all', to_jsonb(public.early_features()),
    'on', coalesce((select jsonb_agg(f.feature order by f.feature) from public.business_features f
                    where f.business_id = p_business_id), '[]'::jsonb));
end $$;
revoke all on function public.rpc_admin_business_features(uuid) from public, anon;
grant execute on function public.rpc_admin_business_features(uuid) to authenticated;

-- Admin: switch one feature on or off for one shop.
create or replace function public.rpc_admin_set_business_feature(p_business_id uuid, p_feature text, p_on boolean)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_platform_admin('plus');
  perform public.assert_admin_sees_shop(p_business_id);
  if p_on is null or p_feature is null or not (p_feature = any (public.early_features())) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if not exists (select 1 from public.businesses where id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if p_on then
    insert into public.business_features (business_id, feature, enabled_by)
    values (p_business_id, p_feature, auth.uid())
    on conflict (business_id, feature) do nothing;
  else
    delete from public.business_features where business_id = p_business_id and feature = p_feature;
  end if;
  perform public.audit(p_business_id, 'feature.set', 'business', p_business_id,
    jsonb_build_object('feature', p_feature, 'on', p_on));
  return jsonb_build_object('id', p_business_id, 'feature', p_feature, 'on', p_on);
end $$;
revoke all on function public.rpc_admin_set_business_feature(uuid, text, boolean) from public, anon;
grant execute on function public.rpc_admin_set_business_feature(uuid, text, boolean) to authenticated;

-- The shop's own day, in its own time zone.
create or replace function public.shop_today(p_business_id uuid)
returns date
language sql stable security definer
set search_path = public, pg_temp
as $$
  select (now() at time zone coalesce((select timezone from public.businesses where id = p_business_id), 'UTC'))::date;
$$;
revoke all on function public.shop_today(uuid) from public, anon, authenticated;
