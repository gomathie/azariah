-- Aggregate product feature visits and game starts without keeping user ids, names, or raw events.
create table public.product_usage_daily (
  business_id uuid not null references public.businesses (id) on delete cascade,
  usage_date date not null,
  usage_kind text not null check (usage_kind in ('feature', 'game')),
  usage_key text not null,
  event_count bigint not null default 0 check (event_count >= 0),
  primary key (business_id, usage_date, usage_kind, usage_key),
  check (
    (usage_kind = 'feature' and usage_key in (
      'home', 'daybook', 'sale', 'expense', 'invoice', 'receipt', 'customers', 'reports', 'accounts',
      'suppliers', 'loans', 'settings', 'games', 'collect', 'oversight', 'weekly_summary', 'stock',
      'loan_record', 'branches', 'tax', 'paper', 'pharmacy'
    )) or
    (usage_kind = 'game' and usage_key in ('ludo', 'block_drop', 'tic_tac_toe'))
  )
);

create index product_usage_daily_date_idx on public.product_usage_daily (usage_date, usage_kind, usage_key, business_id);
alter table public.product_usage_daily enable row level security;
revoke all on public.product_usage_daily from public, anon, authenticated;

create or replace function public.rpc_track_product_usage(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_usage_kind text,
  p_usage_key text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_replay jsonb;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff,viewer}');
  v_replay := public.sync_replay(p_client_operation_id);
  if v_replay is not null then return v_replay; end if;

  if p_client_operation_id is null or p_usage_kind is null or p_usage_key is null
    or not ((p_usage_kind, p_usage_key) in (
      ('feature', 'home'), ('feature', 'daybook'), ('feature', 'sale'), ('feature', 'expense'),
      ('feature', 'invoice'), ('feature', 'receipt'), ('feature', 'customers'), ('feature', 'reports'),
      ('feature', 'accounts'), ('feature', 'suppliers'), ('feature', 'loans'), ('feature', 'settings'),
      ('feature', 'games'), ('feature', 'collect'), ('feature', 'oversight'),
      ('feature', 'weekly_summary'), ('feature', 'stock'), ('feature', 'loan_record'),
      ('feature', 'branches'), ('feature', 'tax'), ('feature', 'paper'), ('feature', 'pharmacy'),
      ('game', 'ludo'), ('game', 'block_drop'), ('game', 'tic_tac_toe')
    )) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  insert into public.product_usage_daily (business_id, usage_date, usage_kind, usage_key, event_count)
  values (p_business_id, (now() at time zone 'UTC')::date, p_usage_kind, p_usage_key, 1)
  on conflict (business_id, usage_date, usage_kind, usage_key)
  do update set event_count = public.product_usage_daily.event_count + 1;

  delete from public.product_usage_daily
  where usage_date < (now() at time zone 'UTC')::date - 180;

  v_result := jsonb_build_object('recorded', true);
  return public.sync_record(p_business_id, p_client_operation_id, 'product_usage', v_result);
exception
  when unique_violation then
    v_replay := public.sync_replay(p_client_operation_id);
    if v_replay is not null then return v_replay; end if;
    raise;
end $$;
revoke all on function public.rpc_track_product_usage(uuid, uuid, text, text) from public, anon;
grant execute on function public.rpc_track_product_usage(uuid, uuid, text, text) to authenticated;

create or replace function public.rpc_admin_usage_summary(p_days integer default 30)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_days integer := coalesce(p_days, 30);
  v_result jsonb;
begin
  perform public.assert_platform_admin('view_shops');
  perform public.assert_admin_sees_all();
  if v_days < 1 or v_days > 90 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  with recent as (
    select business_id, usage_kind, usage_key, event_count
    from public.product_usage_daily
    where usage_date >= (now() at time zone 'UTC')::date - (v_days - 1)
      and usage_date <= (now() at time zone 'UTC')::date
  ), features as (
    select usage_key, sum(event_count) as uses, count(distinct business_id) as shops
    from recent where usage_kind = 'feature'
    group by usage_key
  ), games as (
    select usage_key, sum(event_count) as plays, count(distinct business_id) as shops
    from recent where usage_kind = 'game'
    group by usage_key
  )
  select jsonb_build_object(
    'days', v_days,
    'active_shops', (select count(distinct business_id) from recent),
    'feature_uses', (select coalesce(sum(event_count), 0) from recent where usage_kind = 'feature'),
    'game_plays', (select coalesce(sum(event_count), 0) from recent where usage_kind = 'game'),
    'top_feature', (select jsonb_build_object('key', usage_key, 'uses', uses, 'shops', shops)
                    from features order by uses desc, usage_key limit 1),
    'top_game', (select jsonb_build_object('key', usage_key, 'plays', plays, 'shops', shops)
                 from games order by plays desc, usage_key limit 1),
    'features', coalesce((select jsonb_agg(jsonb_build_object('key', usage_key, 'uses', uses, 'shops', shops)
                                           order by uses desc, usage_key) from features), '[]'::jsonb),
    'games', coalesce((select jsonb_agg(jsonb_build_object('key', usage_key, 'plays', plays, 'shops', shops)
                                        order by plays desc, usage_key) from games), '[]'::jsonb)
  ) into v_result;
  return v_result;
end $$;
revoke all on function public.rpc_admin_usage_summary(integer) from public, anon;
grant execute on function public.rpc_admin_usage_summary(integer) to authenticated;
