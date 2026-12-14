-- Only a shop with Azaria Plus may hide "Made with azariabooks.com" (owner, 2026-12-14; ADR-016).
-- Fix: document_branding asked has_plus, which also requires the reader to be a member of the shop.
-- A customer opening a share link (/r/<token>) is never a member, so a Plus shop that hid the line still
-- showed it there. shop_has_plus is the same Plus rule without the membership check; it is internal
-- (closed to every API role) and only answers for a shop the caller has already reached through a
-- member-checked function or a share token. has_plus keeps its meaning: member AND shop has Plus.

create or replace function public.shop_has_plus(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    public.plus_switch(p_business_id),
    (not public.billing_payments_on(p_business_id) and public.free_plus(p_business_id))
    or exists (
      select 1 from public.business_entitlements e
      where e.business_id = p_business_id and e.plus_until + public.billing_grace() > now()
    )
  );
$$;
revoke all on function public.shop_has_plus(uuid) from public, anon, authenticated;

create or replace function public.has_plus(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.is_member(p_business_id) and public.shop_has_plus(p_business_id);
$$;

create or replace function public.document_branding(p_business_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'logo', r.logo,
    'colour', r.colour,
    'hide_footer', (r.hide_footer and public.shop_has_plus(p_business_id))
  )
  from public.business_branding r
  where r.business_id = p_business_id
    and (r.logo is not null or r.colour is not null or (r.hide_footer and public.shop_has_plus(p_business_id)));
$$;
revoke all on function public.document_branding(uuid) from public, anon, authenticated;
