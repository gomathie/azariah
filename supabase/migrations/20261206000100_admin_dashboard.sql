-- Admin console refresh: a dashboard that says what changed and what needs a person, and lists
-- that can be filtered.
--
-- Live data: this file only ADDS. Three new read functions and one index; no table, row or
-- existing function is changed, so the console that is live today keeps working before and after
-- this is pushed. rpc_admin_overview and the three-argument rpc_admin_list_businesses and
-- rpc_admin_list_accounts stay until a later migration drops them, after the new console is live.
--
-- Nothing here reads a shop's books (ADR-011): counts, dates and names from the directory only.
-- Money collected for Azaria Plus is returned only to an admin who holds the billing right.
--
-- One meaning of activity everywhere, counted by the shop's own day (transactions.business_date):
--   active = an entry in the last 7 days; quiet = has entries, none in the last 7 days;
--   never  = no entry at all.

-- "How many shops recorded something on each day" reads 30 days of entries across all shops.
-- Without this index that is a walk through the whole table.
create index if not exists transactions_day_business_idx on public.transactions (business_date, business_id);

create or replace function public.admin_shop_activity(p_last_entry date)
returns text
language sql stable
set search_path = public, pg_temp
as $$
  select case
    when p_last_entry is null then 'never'
    when p_last_entry >= current_date - 6 then 'active'
    else 'quiet'
  end;
$$;
revoke all on function public.admin_shop_activity(date) from public, anon, authenticated;

create or replace function public.rpc_admin_dashboard()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_result jsonb;
begin
  perform public.assert_platform_admin();

  with shop as (
    select b.id, b.name, b.business_type, b.status, b.created_at, b.created_by,
           (select max(t.business_date) from public.transactions t where t.business_id = b.id) as last_entry
    from public.businesses b
  ),
  day as (
    select d::date as day from generate_series(current_date - 29, current_date, interval '1 day') d
  ),
  no_shop as (
    select u.id from auth.users u
    where not exists (select 1 from public.business_memberships m where m.user_id = u.id and m.status = 'active')
      and not exists (select 1 from public.platform_admins a where a.user_id = u.id)
  ),
  not_started as (
    select s.id, s.name, s.created_at, s.created_by from shop s
    where s.last_entry is null and s.status = 'active'
      and s.created_at < now() - interval '3 days' and s.created_at > now() - interval '30 days'
  )
  select jsonb_build_object(
    'shops', jsonb_build_object(
      'total', (select count(*) from shop),
      'active', (select count(*) from shop where public.admin_shop_activity(last_entry) = 'active'),
      'quiet', (select count(*) from shop where public.admin_shop_activity(last_entry) = 'quiet'),
      'never', (select count(*) from shop where last_entry is null),
      'suspended', (select count(*) from shop where status = 'suspended'),
      'new_7d', (select count(*) from shop where created_at > now() - interval '7 days'),
      'new_prev_7d', (select count(*) from shop
                      where created_at <= now() - interval '7 days' and created_at > now() - interval '14 days')
    ),
    'accounts', jsonb_build_object(
      'total', (select count(*) from auth.users),
      'new_7d', (select count(*) from auth.users where created_at > now() - interval '7 days'),
      'new_prev_7d', (select count(*) from auth.users
                      where created_at <= now() - interval '7 days' and created_at > now() - interval '14 days'),
      'no_shop', (select count(*) from no_shop),
      'unconfirmed', (select count(*) from auth.users where email_confirmed_at is null)
    ),
    'series', jsonb_build_object(
      'days', (select jsonb_agg(day order by day) from day),
      'new_shops', (
        select jsonb_agg(coalesce(n.c, 0) order by d.day) from day d
        left join (select created_at::date as day, count(*) as c from shop
                   where created_at >= current_date - 29 group by 1) n on n.day = d.day
      ),
      'active_shops', (
        select jsonb_agg(coalesce(a.c, 0) order by d.day) from day d
        left join (select t.business_date as day, count(distinct t.business_id) as c from public.transactions t
                   where t.business_date >= current_date - 29 and t.business_date <= current_date
                   group by 1) a on a.day = d.day
      )
    ),
    'attention', jsonb_build_object(
      'not_started_count', (select count(*) from not_started),
      'not_started', coalesce((
        select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'owner_email', x.email, 'created_at', x.created_at)
                         order by x.created_at desc)
        from (select n.id, n.name, n.created_at, u.email from not_started n
              left join auth.users u on u.id = n.created_by
              order by n.created_at desc limit 5) x
      ), '[]'::jsonb),
      'no_shop_count', (select count(*) from no_shop)
    ),
    'recent_shops', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'business_type', x.business_type,
                                          'created_at', x.created_at, 'activity', public.admin_shop_activity(x.last_entry))
                       order by x.created_at desc)
      from (select * from shop order by created_at desc limit 5) x
    ), '[]'::jsonb),
    'payments_on', public.billing_payments_on(),
    'team', (select count(*) from public.platform_admins)
  ) into v_result;

  -- Money facts follow the money right. Without it the key is absent, not zero.
  if public.has_admin_right('billing') then
    v_result := v_result || jsonb_build_object('money', jsonb_build_object(
      'collected_30d', coalesce((
        select jsonb_agg(jsonb_build_object('currency_code', c.currency_code, 'amount_minor', c.total) order by c.total desc)
        from (select p.currency_code, sum(p.amount_minor) as total from public.billing_payments p
              where p.status = 'paid' and p.paid_at > now() - interval '30 days'
              group by p.currency_code) c
      ), '[]'::jsonb),
      'paid_30d', (select count(*) from public.billing_payments p
                   where p.status = 'paid' and p.paid_at > now() - interval '30 days'),
      'pending_over_1d', (select count(*) from public.billing_payments p
                          where p.status = 'pending' and p.created_at < now() - interval '1 day'
                            and p.created_at > now() - interval '30 days'),
      'plus_active', (select count(*) from public.business_entitlements e where e.plus_until > now()),
      'plus_ending_7d', (select count(*) from public.business_entitlements e
                         where e.plus_until > now() and e.plus_until <= now() + interval '7 days'),
      'ending', coalesce((
        select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'plus_until', x.plus_until) order by x.plus_until)
        from (select b.id, b.name, e.plus_until from public.business_entitlements e
              join public.businesses b on b.id = e.business_id
              where e.plus_until > now() and e.plus_until <= now() + interval '7 days'
              order by e.plus_until limit 5) x
      ), '[]'::jsonb)
    ));
  end if;

  return v_result;
end $$;
revoke all on function public.rpc_admin_dashboard() from public, anon;
grant execute on function public.rpc_admin_dashboard() to authenticated;

-- The shop directory with filters and a count. Same row as rpc_admin_list_businesses plus `activity`.
-- Newest first; pass the last created_at as p_before for the next page. `total` ignores p_before.
create or replace function public.rpc_admin_search_businesses(
  p_search text default null,
  p_limit integer default 25,
  p_before timestamptz default null,
  p_status text default null,     -- 'active' | 'suspended'
  p_plan text default null,       -- 'plus' | 'free'
  p_activity text default null,   -- 'active' | 'quiet' | 'never'
  p_kind text default null        -- a business_type
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 25), 1), 50);
  v_term text := nullif(btrim(coalesce(p_search, '')), '');
  v_like text;
  v_total bigint;
  v_rows jsonb;
begin
  perform public.assert_platform_admin();
  if (p_status is not null and p_status not in ('active', 'suspended'))
     or (p_plan is not null and p_plan not in ('plus', 'free'))
     or (p_activity is not null and p_activity not in ('active', 'quiet', 'never'))
     or (p_kind is not null and (length(p_kind) > 40 or p_kind !~ '^[a-z_]+$')) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_term is not null then
    if length(v_term) > 100 then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
    -- The search text is data, never a pattern: % and _ are matched literally.
    v_like := '%' || replace(replace(replace(v_term, '\', '\\'), '%', '\%'), '_', '\_') || '%';
    -- Audited once per search, not once per page.
    if p_before is null then
      perform public.audit(null, 'support.searched', 'business', null, jsonb_build_object('term', v_term));
    end if;
  end if;

  with matched as (
    select b.id, b.name, b.business_type, b.country_code, b.currency_code, b.status, b.created_at,
           u.email as owner_email,
           (select max(t.business_date) from public.transactions t where t.business_id = b.id) as last_entry_date,
           (select e.plus_until from public.business_entitlements e where e.business_id = b.id) as plus_until
    from public.businesses b
    left join auth.users u on u.id = b.created_by
    where (v_like is null or b.name ilike v_like escape '\' or u.email ilike v_like escape '\')
      and (p_status is null or b.status::text = p_status)
      and (p_kind is null or b.business_type = p_kind)
  ),
  filtered as (
    select m.*, public.admin_shop_activity(m.last_entry_date) as activity from matched m
    where (p_activity is null or public.admin_shop_activity(m.last_entry_date) = p_activity)
      and (p_plan is null
           or (p_plan = 'plus' and m.plus_until > now())
           or (p_plan = 'free' and (m.plus_until is null or m.plus_until <= now())))
  ),
  page as (
    select f.* from filtered f
    where p_before is null or f.created_at < p_before
    order by f.created_at desc
    limit v_limit
  )
  select (select count(*) from filtered),
         coalesce((
           select jsonb_agg(to_jsonb(x) order by x.created_at desc)
           from (
             select p.*,
                    coalesce((select case when s.payments_on then 'on' else 'off' end
                              from public.business_payment_switches s where s.business_id = p.id), 'default') as payments_mode,
                    (select count(*) from public.business_memberships bm
                      where bm.business_id = p.id and bm.status = 'active') as member_count,
                    (select max(g.expires_at) from public.support_grants g
                      where g.business_id = p.id and g.revoked_at is null and g.expires_at > now()) as support_expires_at
             from page p
           ) x
         ), '[]'::jsonb)
  into v_total, v_rows;

  return jsonb_build_object('total', v_total, 'rows', v_rows);
end $$;
revoke all on function public.rpc_admin_search_businesses(text, integer, timestamptz, text, text, text, text) from public, anon;
grant execute on function public.rpc_admin_search_businesses(text, integer, timestamptz, text, text, text, text) to authenticated;

-- Accounts with the two filters worth chasing: no shop yet, and email not confirmed.
create or replace function public.rpc_admin_search_accounts(
  p_search text default null,
  p_limit integer default 25,
  p_before timestamptz default null,
  p_filter text default null      -- 'no_shop' | 'unconfirmed'
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 25), 1), 50);
  v_term text := nullif(btrim(coalesce(p_search, '')), '');
  v_like text;
  v_total bigint;
  v_rows jsonb;
begin
  perform public.assert_platform_admin();
  if p_filter is not null and p_filter not in ('no_shop', 'unconfirmed') then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if v_term is not null then
    if length(v_term) > 100 then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
    v_like := '%' || replace(replace(replace(v_term, '\', '\\'), '%', '\%'), '_', '\_') || '%';
    if p_before is null then
      perform public.audit(null, 'support.accounts_searched', 'user', null, jsonb_build_object('term', v_term));
    end if;
  end if;

  with filtered as (
    select u.id, u.email, u.created_at, u.last_sign_in_at,
           u.email_confirmed_at is not null as confirmed,
           exists (select 1 from public.platform_admins a where a.user_id = u.id) as is_admin
    from auth.users u
    where (v_like is null or u.email ilike v_like escape '\')
      and (p_filter is distinct from 'unconfirmed' or u.email_confirmed_at is null)
      and (p_filter is distinct from 'no_shop' or (
            not exists (select 1 from public.business_memberships m where m.user_id = u.id and m.status = 'active')
            and not exists (select 1 from public.platform_admins a where a.user_id = u.id)))
  ),
  page as (
    select f.* from filtered f
    where p_before is null or f.created_at < p_before
    order by f.created_at desc
    limit v_limit
  )
  select (select count(*) from filtered),
         coalesce((
           select jsonb_agg(to_jsonb(x) order by x.created_at desc)
           from (
             select p.*,
                    coalesce((
                      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'role', m.role, 'status', b.status)
                                       order by b.created_at)
                      from public.business_memberships m
                      join public.businesses b on b.id = m.business_id
                      where m.user_id = p.id and m.status = 'active'
                    ), '[]'::jsonb) as shops
             from page p
           ) x
         ), '[]'::jsonb)
  into v_total, v_rows;

  return jsonb_build_object('total', v_total, 'rows', v_rows);
end $$;
revoke all on function public.rpc_admin_search_accounts(text, integer, timestamptz, text) from public, anon;
grant execute on function public.rpc_admin_search_accounts(text, integer, timestamptz, text) to authenticated;
