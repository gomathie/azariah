-- Share links for invoices and receipts (Azaria Plus, owner's choice 2026-12-01).
--
-- A shop member can make a link for one document and send it to the customer. Anyone with the
-- link sees that one document, read-only, without signing in. The link is a random 22-character
-- code (128 bits): document numbers never work as links, so nobody can walk RCT-0001, RCT-0002...
--
-- * document_shares has no grants at all: it is reached only through the functions below.
-- * One active link per document. Stopping sets revoked_at; sharing again makes a NEW code, so a
--   stopped link never comes back.
-- * Making a link needs Plus (has_plus). While payments are off every shop has Plus (ADR-010).
--   Stopping a link never needs Plus, and a link keeps working if Plus later lapses, so a customer
--   is not cut off from a receipt they were sent.
-- * public_get_shared_document is the only function anon may call. It returns display fields
--   only (no ids), and gives the same empty answer for a code that never existed, was stopped,
--   or is malformed.

create table public.document_shares (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  document_id uuid not null references public.documents (id) on delete cascade,
  token text not null unique check (token ~ '^[A-Za-z0-9_-]{22}$'),
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users (id)
);

create unique index document_shares_one_active_idx
  on public.document_shares (document_id)
  where revoked_at is null;
create index document_shares_business_idx on public.document_shares (business_id, created_at desc);

alter table public.document_shares enable row level security;
revoke all on public.document_shares from public, anon, authenticated;

-- 16 random bytes, written with letters, digits, - and _ (URL safe), no padding: 22 characters.
create or replace function public.new_share_token() returns text
language sql volatile
set search_path = public, pg_temp
as $$
  select rtrim(translate(encode(extensions.gen_random_bytes(16), 'base64'), '+/', '-_'), '=');
$$;
revoke all on function public.new_share_token() from public, anon, authenticated;

-- The active link of a document, if any (members only).
create or replace function public.rpc_get_document_share(p_business_id uuid, p_document_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_token text;
begin
  perform public.assert_member(p_business_id);
  select token into v_token from public.document_shares
  where business_id = p_business_id and document_id = p_document_id and revoked_at is null;
  return jsonb_build_object('token', v_token);
end $$;
revoke all on function public.rpc_get_document_share(uuid, uuid) from public, anon;
grant execute on function public.rpc_get_document_share(uuid, uuid) to authenticated;

-- Make (or return) the active link of a document. Needs Plus.
create or replace function public.rpc_share_document(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_document_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_token text;
  v_share_id uuid;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null or p_document_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if not exists (select 1 from public.documents where id = p_document_id and business_id = p_business_id) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if not public.has_plus(p_business_id) then
    raise exception 'AZ_PLUS_REQUIRED' using errcode = '42501';
  end if;

  select id, token into v_share_id, v_token from public.document_shares
  where document_id = p_document_id and revoked_at is null
  for update;

  if v_token is null then
    v_token := public.new_share_token();
    insert into public.document_shares (business_id, document_id, token, created_by)
    values (p_business_id, p_document_id, v_token, auth.uid())
    returning id into v_share_id;
    perform public.audit(p_business_id, 'document.shared', 'document', p_document_id, null);
  end if;

  v_result := jsonb_build_object('token', v_token);
  return public.sync_record(p_business_id, p_client_operation_id, 'share_document', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_share_document(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_share_document(uuid, uuid, uuid) to authenticated;

-- Turn the link off. Never needs Plus.
create or replace function public.rpc_stop_sharing_document(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_document_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_count int;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null or p_document_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  update public.document_shares
  set revoked_at = now(), revoked_by = auth.uid()
  where business_id = p_business_id and document_id = p_document_id and revoked_at is null;
  get diagnostics v_count = row_count;
  if v_count > 0 then
    perform public.audit(p_business_id, 'document.share_stopped', 'document', p_document_id, null);
  end if;

  v_result := jsonb_build_object('stopped', v_count > 0);
  return public.sync_record(p_business_id, p_client_operation_id, 'stop_sharing_document', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_stop_sharing_document(uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_stop_sharing_document(uuid, uuid, uuid) to authenticated;

-- What a customer sees through a link: the document as it stands in the books now, display
-- fields only. Null for any code that is not an active link.
create or replace function public.public_get_shared_document(p_token text)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_document_id uuid;
  v_payload jsonb;
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{22}$' then
    return null;
  end if;
  select document_id into v_document_id from public.document_shares
  where token = p_token and revoked_at is null;
  if v_document_id is null then
    return null;
  end if;
  v_payload := public.document_payload(v_document_id);
  return v_payload - 'document_id' - 'transaction_id';
end $$;
revoke all on function public.public_get_shared_document(text) from public;
grant execute on function public.public_get_shared_document(text) to anon, authenticated;
