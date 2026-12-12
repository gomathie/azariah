-- Platform integrations managed by superadmins (starting with Google Cloud Vision for `paper-read`).
-- Secrets stay in this locked table; list/save RPCs never echo the raw API key back to browsers.

create table if not exists public.platform_integrations (
  provider text primary key check (provider in ('google_vision')),
  enabled boolean not null default false,
  api_key text,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);

alter table public.platform_integrations enable row level security;
revoke all on public.platform_integrations from public, anon, authenticated;

insert into public.platform_integrations (provider, enabled)
values ('google_vision', false)
on conflict (provider) do nothing;

create or replace function public.rpc_admin_list_integrations()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_super_admin();
  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'provider', i.provider,
        'enabled', i.enabled,
        'has_key', (i.api_key is not null and i.api_key <> ''),
        'key_hint', case
          when i.api_key is not null and length(i.api_key) >= 4 then '...' || right(i.api_key, 4)
          else null
        end,
        'updated_at', i.updated_at
      )
      order by i.provider
    )
    from public.platform_integrations i
  ), '[]'::jsonb);
end $$;
revoke all on function public.rpc_admin_list_integrations() from public, anon;
grant execute on function public.rpc_admin_list_integrations() to authenticated;

create or replace function public.rpc_admin_set_integration(
  p_provider text,
  p_enabled boolean,
  p_api_key text default null,
  p_clear_key boolean default false
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing public.platform_integrations;
  v_trimmed text;
  v_next_key text;
  v_next_enabled boolean;
  v_row public.platform_integrations;
begin
  perform public.assert_super_admin();
  if p_provider is null or p_provider not in ('google_vision') or p_enabled is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  v_trimmed := nullif(trim(coalesce(p_api_key, '')), '');
  if v_trimmed is not null and length(v_trimmed) > 512 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_existing
  from public.platform_integrations
  where provider = p_provider
  for update;

  if coalesce(p_clear_key, false) then
    v_next_key := null;
    v_next_enabled := false;
  else
    v_next_key := coalesce(v_trimmed, v_existing.api_key);
    v_next_enabled := p_enabled;
    if v_next_enabled and v_next_key is null then
      raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
    end if;
  end if;

  insert into public.platform_integrations (provider, enabled, api_key, updated_at, updated_by)
  values (p_provider, v_next_enabled, v_next_key, now(), auth.uid())
  on conflict (provider) do update set
    enabled = excluded.enabled,
    api_key = excluded.api_key,
    updated_at = excluded.updated_at,
    updated_by = excluded.updated_by
  returning * into v_row;

  perform public.audit(
    null,
    'integration.updated',
    'platform_integrations',
    null,
    jsonb_build_object(
      'provider', v_row.provider,
      'enabled', v_row.enabled,
      'has_key', (v_row.api_key is not null and v_row.api_key <> '')
    )
  );

  return jsonb_build_object(
    'provider', v_row.provider,
    'enabled', v_row.enabled,
    'has_key', (v_row.api_key is not null and v_row.api_key <> ''),
    'key_hint', case
      when v_row.api_key is not null and length(v_row.api_key) >= 4 then '...' || right(v_row.api_key, 4)
      else null
    end,
    'updated_at', v_row.updated_at
  );
end $$;
revoke all on function public.rpc_admin_set_integration(text, boolean, text, boolean) from public, anon;
grant execute on function public.rpc_admin_set_integration(text, boolean, text, boolean) to authenticated;

create or replace function public.integration_secret(p_provider text)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_row public.platform_integrations;
begin
  select * into v_row from public.platform_integrations where provider = p_provider;
  if not found then
    return jsonb_build_object('enabled', false, 'api_key', null);
  end if;
  return jsonb_build_object('enabled', v_row.enabled, 'api_key', v_row.api_key);
end $$;
revoke all on function public.integration_secret(text) from public, anon, authenticated;
grant execute on function public.integration_secret(text) to service_role;
