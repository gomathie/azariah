-- Invoices and receipts, new look (owner's choice, 2026-12-01): they show the shop's phone and the
-- account the money went into ("Paid into: Mobile Money").
--
-- 1. businesses.phone: optional, the same phone rule as contacts. Set by an owner or manager with
--    rpc_set_business_phone; there is no direct update grant on the column.
-- 2. document_payload adds business_phone and paid_into. Both are read when the document is shown,
--    not stored on it: documents already issued gain them too, and nothing already saved changes.
--    paid_into lists the accounts that money came INTO for that entry (Cash, Mobile Money, Bank,
--    Cheque); it is empty when nothing was paid.

alter table public.businesses
  add column phone text
  check (phone is null or (length(phone) <= 32 and phone ~ '^[0-9+() .-]+$' and phone ~ '[0-9]'));

create or replace function public.rpc_set_business_phone(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_phone text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_phone text;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  -- Blank clears it. Spaces around the number are dropped; inner spaces are how people write it.
  v_phone := nullif(btrim(coalesce(p_phone, '')), '');
  if v_phone is not null
     and not (length(v_phone) <= 32 and v_phone ~ '^[0-9+() .-]+$' and v_phone ~ '[0-9]') then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  update public.businesses set phone = v_phone where id = p_business_id;

  perform public.audit(p_business_id, 'business.phone_changed', 'business', p_business_id,
    jsonb_build_object('has_phone', v_phone is not null));
  v_result := jsonb_build_object('phone', v_phone);
  return public.sync_record(p_business_id, p_client_operation_id, 'set_business_phone', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;

revoke all on function public.rpc_set_business_phone(uuid, uuid, text) from public, anon;
grant execute on function public.rpc_set_business_phone(uuid, uuid, text) to authenticated;

create or replace function public.document_payload(p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'document_id', d.id,
    'kind', d.kind,
    'status', d.status,
    'display_number', d.display_number,
    'transaction_id', d.transaction_id,
    'business_name', d.business_name,
    'business_phone', b.phone,
    'contact_name', d.contact_name,
    'description', d.description,
    'total_minor', d.total_minor,
    'received_minor', d.received_minor,
    'outstanding_minor', d.outstanding_minor,
    'currency_code', d.currency_code,
    'business_date', d.business_date,
    'paid_into', (
      select string_agg(name, ', ' order by first_sort, name)
      from (
        select ma.name, min(ma.sort_order) as first_sort
        from public.money_movements mm
        join public.money_accounts ma on ma.id = mm.money_account_id
        where mm.transaction_id = d.transaction_id and mm.amount_minor > 0
        group by ma.name
      ) accounts
    )
  )
  from public.documents d
  join public.businesses b on b.id = d.business_id
  where d.id = p_id;
$$;

revoke all on function public.document_payload(uuid) from public, anon, authenticated;
