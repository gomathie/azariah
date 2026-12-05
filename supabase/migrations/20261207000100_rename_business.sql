-- A shop's name can be corrected by its owner (a spelling mistake at set-up used to be permanent).
--
-- Only the name on the shop changes. Invoices and receipts already issued keep the name they were
-- issued with (documents.business_name is a copy taken at that moment), so a paper already sent to
-- a customer is never rewritten. Additive: one new function, no table or row is changed by this file.

create or replace function public.rpc_update_business_name(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_name text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_name text;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  v_name := btrim(public.clean_text(coalesce(p_name, '')));
  if length(v_name) < 1 or length(v_name) > 120 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  update public.businesses set name = v_name where id = p_business_id;

  perform public.audit(p_business_id, 'business.renamed', 'business', p_business_id, jsonb_build_object('name', v_name));
  v_result := jsonb_build_object('name', v_name);
  return public.sync_record(p_business_id, p_client_operation_id, 'update_business_name', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;

revoke all on function public.rpc_update_business_name(uuid, uuid, text) from public, anon;
grant execute on function public.rpc_update_business_name(uuid, uuid, text) to authenticated;
