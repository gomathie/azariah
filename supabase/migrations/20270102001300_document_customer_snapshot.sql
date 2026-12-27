-- Snapshot a customer on a document when the entry already exists without one.
-- The contact is always checked against this shop before its name is copied.
create or replace function public.rpc_issue_document(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_transaction_id uuid,
  p_kind text,
  p_contact_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_replay jsonb;
  v_result jsonb;
  v_inner_operation_id uuid := md5(p_client_operation_id::text || ':document-contact')::uuid;
  v_document_id uuid;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_replay := public.sync_replay(p_client_operation_id);
  if v_replay is not null then return v_replay; end if;

  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if p_contact_id is not null and not exists (
    select 1 from public.contacts c
    where c.id = p_contact_id and c.business_id = p_business_id
      and c.kind in ('customer', 'both') and c.is_active
  ) then
    raise exception 'AZ_CONTACT_INVALID' using errcode = '22023';
  end if;

  v_result := public.rpc_issue_document(
    v_inner_operation_id, p_business_id, p_transaction_id, p_kind
  );
  v_document_id := (v_result->>'document_id')::uuid;

  if p_contact_id is not null then
    update public.documents d
    set contact_name = c.name
    from public.contacts c
    where d.id = v_document_id and d.business_id = p_business_id
      and d.contact_name is null and c.id = p_contact_id and c.business_id = p_business_id;
  end if;

  v_result := public.document_payload(v_document_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'issue_document_with_contact', v_result);
exception
  when unique_violation then
    v_replay := public.sync_replay(p_client_operation_id);
    if v_replay is not null then return v_replay; end if;
    raise;
end $$;

revoke all on function public.rpc_issue_document(uuid, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.rpc_issue_document(uuid, uuid, uuid, text, uuid) to authenticated;