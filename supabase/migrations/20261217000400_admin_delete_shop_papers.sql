-- Shop deletion must remove paper photos. Direct deletes from storage.objects are refused
-- unless storage.allow_delete_query is true for that statement. The first version of
-- rpc_admin_delete_shop (20261217000100) missed that, so this file replaces the function.
-- Same rules: superadmin, name typed again, reason, one operation id, books cascade,
-- people keep their accounts, audit with no shop id.

create or replace function public.rpc_admin_delete_shop(
  p_business_id uuid,
  p_name text,
  p_reason text,
  p_client_operation_id uuid
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_name text;
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
  v_typed text := btrim(public.clean_text(coalesce(p_name, '')));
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
  if p_business_id is null or char_length(v_reason) not between 3 and 240 or v_typed = '' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select b.name into v_name from public.businesses b where b.id = p_business_id for update;
  if not found then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_typed is distinct from v_name then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  delete from public.commissions where business_id = p_business_id;

  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects
   where bucket_id = 'papers'
     and name like p_business_id::text || '/%';

  delete from public.businesses where id = p_business_id;

  perform public.audit(null, 'shop.deleted', 'business', p_business_id,
    jsonb_build_object('name', v_name, 'reason', v_reason));
  v_result := jsonb_build_object('id', p_business_id, 'deleted', true);
  return public.sync_record(null, p_client_operation_id, 'admin_delete_shop', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_admin_delete_shop(uuid, text, text, uuid) from public, anon;
grant execute on function public.rpc_admin_delete_shop(uuid, text, text, uuid) to authenticated;
