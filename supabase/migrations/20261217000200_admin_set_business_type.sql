-- An admin with the right edit_shops can correct a shop's kind (owner's word of 2026-12-12:
-- "admin should also be able to change business type for a shop").
--
-- * The owner still cannot change it in the shop's own screens. Support does it from the shop panel.
-- * Allowed kinds are the same five set-up choices: retail, food, services, salon, other.
-- * Only the kind on the shop changes. Starter categories already made, and every entry already
--   saved, stay as they are. A later change of kind never rewrites the books.
-- * A reason is kept in the audit trail. An admin who is also an account manager may do this
--   only for a shop tagged to them.
-- * A repeated p_client_operation_id returns the first answer, so a second tap saves once.

create or replace function public.rpc_admin_set_business_type(
  p_business_id uuid,
  p_business_type text,
  p_reason text,
  p_client_operation_id uuid
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_type text := btrim(coalesce(p_business_type, ''));
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
  v_from text;
  v_result jsonb;
begin
  perform public.assert_platform_admin('edit_shops');
  perform public.assert_admin_sees_shop(p_business_id);
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_business_id is null
     or v_type not in ('retail', 'food', 'services', 'salon', 'other')
     or char_length(v_reason) not between 3 and 240 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select b.business_type into v_from from public.businesses b where b.id = p_business_id for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  if v_from is distinct from v_type then
    update public.businesses set business_type = v_type where id = p_business_id;
    perform public.audit(p_business_id, 'shop.type_changed', 'business', p_business_id,
      jsonb_build_object('from', v_from, 'to', v_type, 'reason', v_reason));
  end if;

  v_result := jsonb_build_object('id', p_business_id, 'business_type', v_type);
  return public.sync_record(p_business_id, p_client_operation_id, 'admin_set_business_type', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_admin_set_business_type(uuid, text, text, uuid) from public, anon;
grant execute on function public.rpc_admin_set_business_type(uuid, text, text, uuid) to authenticated;
