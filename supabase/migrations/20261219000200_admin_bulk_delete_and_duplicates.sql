-- Admin console (owner's word, 2026-12-13): "allow admin to select multiple stores to delete, and trigger duplicate
-- shops for admins to see". ADR-011 amended.
--
-- 1. rpc_admin_delete_shops: a superadmin deletes up to 50 shops at once. Instead of typing every name, the admin
--    types how many shops they chose; each shop then goes through rpc_admin_delete_shop (same order of deletes, same
--    audit row per shop). One operation id covers the whole batch; each shop gets an id derived from it, so a retry
--    or a second tap deletes nothing twice and returns the first answer.
-- 2. rpc_admin_duplicate_shops: shops with the same owner and the same name (case and spaces ignored), with their
--    entry count, so the admin can keep the one in use and delete the empty copies. Whole-platform view: an admin
--    limited to their own tagged shops (ADR-013) is refused, as for the Overview.

-- 0. A shop whose stored name has spaces at either end (old sign-ups, duplicate copies) could never be deleted: the
--    typed name is trimmed and cleaned, the stored one was compared raw. Compare both the same way.
do $$
declare
  v_def text := pg_get_functiondef('public.rpc_admin_delete_shop(uuid, text, text, uuid)'::regprocedure);
  v_old text := 'if v_typed is distinct from v_name then';
  v_new text := 'if v_typed is distinct from btrim(public.clean_text(v_name)) then';
begin
  if position(v_old in v_def) = 0 then
    raise exception 'rpc_admin_delete_shop: name check not found';
  end if;
  execute replace(v_def, v_old, v_new);
end $$;

create or replace function public.rpc_admin_delete_shops(
  p_business_ids uuid[],
  p_count integer,
  p_reason text,
  p_client_operation_id uuid
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_ids uuid[];
  v_id uuid;
  v_name text;
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
  v_deleted integer := 0;
  v_missing integer := 0;
  v_result jsonb;
begin
  perform public.assert_super_admin();
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  select array_agg(distinct x) into v_ids from unnest(coalesce(p_business_ids, '{}'::uuid[])) x where x is not null;
  if v_ids is null or cardinality(v_ids) = 0 or cardinality(v_ids) > 50
     or p_count is distinct from cardinality(v_ids)
     or char_length(v_reason) not between 3 and 240 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  foreach v_id in array v_ids loop
    select b.name into v_name from public.businesses b where b.id = v_id;
    if not found then
      v_missing := v_missing + 1;
      continue;
    end if;
    perform public.rpc_admin_delete_shop(v_id, v_name, v_reason,
      md5(p_client_operation_id::text || ':' || v_id::text)::uuid);
    v_deleted := v_deleted + 1;
  end loop;

  v_result := jsonb_build_object('deleted', v_deleted, 'missing', v_missing);
  return public.sync_record(null, p_client_operation_id, 'admin_delete_shops', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_admin_delete_shops(uuid[], integer, text, uuid) from public, anon;
grant execute on function public.rpc_admin_delete_shops(uuid[], integer, text, uuid) to authenticated;

create or replace function public.rpc_admin_duplicate_shops()
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_platform_admin();
  perform public.assert_admin_sees_all();
  return coalesce((
    with keyed as (
      select b.id, b.name, b.business_type, b.status, b.created_at, b.created_by,
             lower(regexp_replace(btrim(b.name), '\s+', ' ', 'g')) as name_key
        from public.businesses b
       where b.created_by is not null
    ), groups as (
      select created_by, name_key
        from keyed
       group by created_by, name_key
      having count(*) > 1
       order by max(created_at) desc
       limit 100
    )
    select jsonb_agg(jsonb_build_object(
             'owner_email', (select u.email from auth.users u where u.id = g.created_by),
             'shops', (select jsonb_agg(jsonb_build_object(
                          'id', k.id, 'name', k.name, 'business_type', k.business_type, 'status', k.status,
                          'created_at', k.created_at,
                          'entries', (select count(*) from public.transactions t where t.business_id = k.id),
                          'last_entry_date', (select max(t.occurred_at) from public.transactions t where t.business_id = k.id))
                        order by k.created_at)
                         from keyed k where k.created_by = g.created_by and k.name_key = g.name_key)))
      from groups g
  ), '[]'::jsonb);
end $$;
revoke all on function public.rpc_admin_duplicate_shops() from public, anon;
grant execute on function public.rpc_admin_duplicate_shops() to authenticated;
