-- New shops start on the free plan (owner's word, 2026-12-14; ADR-010 amended).
-- Until now, while payments were off, every shop counted as having Azaria Plus. From here on only the
-- shops that already existed keep that: they are listed in business_free_plus. A shop made later has
-- Plus only when it pays (once payments are on), when the team switches Plus on for it, or when the
-- team sets that one shop not to pay.
-- The basic plan keeps the shop's logo and colour on invoices and receipts (ADR-016).

create table if not exists public.business_free_plus (
  business_id uuid primary key references public.businesses(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.business_free_plus enable row level security;
revoke all on table public.business_free_plus from public, anon, authenticated;

-- Every shop that exists when this runs keeps what it has today. Run again, it adds nothing twice.
insert into public.business_free_plus (business_id)
select b.id from public.businesses b
on conflict (business_id) do nothing;

create or replace function public.free_plus(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  -- Listed above, or the team set this one shop not to pay (its payments switch is off): the team chose that.
  select exists (select 1 from public.business_free_plus f where f.business_id = p_business_id)
      or exists (select 1 from public.business_payment_switches s
                 where s.business_id = p_business_id and not s.payments_on);
$$;
revoke all on function public.free_plus(uuid) from public, anon, authenticated;

create or replace function public.has_plus(p_business_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.is_member(p_business_id) and coalesce(
    public.plus_switch(p_business_id),
    (not public.billing_payments_on(p_business_id) and public.free_plus(p_business_id))
    or exists (
      select 1 from public.business_entitlements e
      where e.business_id = p_business_id and e.plus_until + public.billing_grace() > now()
    )
  );
$$;

-- rpc_billing_status answers has_plus with the same rule. Only that one expression changes.
do $$
declare
  v_def text;
  v_old constant text := 'not v_on or coalesce(v_until + public.billing_grace() > now(), false)';
  v_new constant text := '(not v_on and public.free_plus(p_business_id)) or coalesce(v_until + public.billing_grace() > now(), false)';
begin
  select pg_get_functiondef('public.rpc_billing_status(uuid)'::regprocedure) into strict v_def;
  if position(v_new in v_def) > 0 then
    return; -- already changed
  end if;
  if position(v_old in v_def) = 0 then
    raise exception 'rpc_billing_status has changed; update this migration';
  end if;
  execute replace(v_def, v_old, v_new);
end $$;
