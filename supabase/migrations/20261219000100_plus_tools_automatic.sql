-- Plus tools work as soon as a shop has Azaria Plus (owner's word, 2026-12-13: "when a shop has plus ... it should
-- automatically reflect ... no need to go to plus before using plus feature"; ADR-015 amended).
--
-- Before: a tool needed Plus AND the team's switch in business_features.
-- Now:    a tool needs Plus only. Two exceptions keep the switch meaningful:
--   * pharmacy: on by itself only for a shop of kind 'pharmacy'; any other shop still needs the team's switch.
--   * the one-shop rule (may_add_shop, ADR-017) still reads the team's explicit 'branches' switch, not this function,
--     so "All your shops" being on for every Plus shop does not let anyone add shops.
-- While payments are off every shop has Plus (ADR-010), so every shop gets the tools; switching Plus off for one shop
-- (business_plus_switches) takes them all away from that shop.

create or replace function public.has_feature(p_business_id uuid, p_feature text)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.has_plus(p_business_id)
     and p_feature = any (public.early_features())
     and (p_feature <> 'pharmacy'
          or exists (select 1 from public.businesses b where b.id = p_business_id and b.business_type = 'pharmacy')
          or public.feature_switched_on(p_business_id, 'pharmacy'));
$$;
revoke all on function public.has_feature(uuid, text) from public, anon;
grant execute on function public.has_feature(uuid, text) to authenticated;

-- What the app shows: every tool this shop has, by the same rule.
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
  return coalesce((select jsonb_agg(f order by f) from unnest(public.early_features()) f
                   where public.has_feature(p_business_id, f)), '[]'::jsonb);
end $$;
revoke all on function public.rpc_my_features(uuid) from public, anon;
grant execute on function public.rpc_my_features(uuid) to authenticated;
