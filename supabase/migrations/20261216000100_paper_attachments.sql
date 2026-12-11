-- Early feature `paper` (ADR-015 amended): attach a private photo to a sale or expense, or scan a paper
-- into a draft that only posts after the person confirms. Photos live in the private Storage bucket
-- `papers`. Metadata is in `attachments`. Writes only through RPC. OCR runs on the phone, never here.

create or replace function public.early_features() returns text[]
language sql immutable
set search_path = public, pg_temp
as $$
  select array[
    'collect', 'branding', 'oversight', 'weekly_summary', 'stock', 'loan_record', 'branches', 'tax', 'paper'
  ]::text[];
$$;
revoke all on function public.early_features() from public, anon, authenticated;

-- Private bucket for paper photos. Path: {business_id}/{attachment_id}.jpg (or .png).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'papers',
  'papers',
  false,
  5242880,
  array['image/jpeg', 'image/png']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- First folder of the object name is the business id.
create or replace function public.papers_business_id(p_name text)
returns uuid
language plpgsql
immutable
set search_path = public, pg_temp
as $$
declare
  v_part text;
begin
  v_part := split_part(p_name, '/', 1);
  if v_part !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return null;
  end if;
  return v_part::uuid;
exception
  when others then
    return null;
end $$;
-- Policies on storage.objects call this as the signed-in person, so authenticated must execute it.
revoke all on function public.papers_business_id(text) from public, anon;
grant execute on function public.papers_business_id(text) to authenticated;

drop policy if exists papers_select_member on storage.objects;
create policy papers_select_member on storage.objects
  for select to authenticated
  using (
    bucket_id = 'papers'
    and public.is_member(public.papers_business_id(name))
  );

drop policy if exists papers_insert_member on storage.objects;
create policy papers_insert_member on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'papers'
    and public.is_member(public.papers_business_id(name), '{owner,manager,staff}')
    and public.has_feature(public.papers_business_id(name), 'paper')
  );

drop policy if exists papers_update_member on storage.objects;
create policy papers_update_member on storage.objects
  for update to authenticated
  using (
    bucket_id = 'papers'
    and public.is_member(public.papers_business_id(name), '{owner,manager,staff}')
    and public.has_feature(public.papers_business_id(name), 'paper')
  )
  with check (
    bucket_id = 'papers'
    and public.is_member(public.papers_business_id(name), '{owner,manager,staff}')
    and public.has_feature(public.papers_business_id(name), 'paper')
  );

drop policy if exists papers_delete_member on storage.objects;
create policy papers_delete_member on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'papers'
    and public.is_member(public.papers_business_id(name), '{owner,manager}')
    and public.has_feature(public.papers_business_id(name), 'paper')
  );

-- Attachments: members may read; only RPCs write.
revoke insert, update, delete on public.attachments from authenticated;

-- Create the metadata row and the Storage path. The client then uploads the file to that path.
create or replace function public.rpc_create_attachment(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_mime_type text,
  p_size_bytes integer,
  p_transaction_id uuid default null
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_id uuid := gen_random_uuid();
  v_ext text;
  v_path text;
  v_mime text := lower(btrim(coalesce(p_mime_type, '')));
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'paper');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null
     or p_size_bytes is null or p_size_bytes <= 0 or p_size_bytes > 5242880
     or v_mime not in ('image/jpeg', 'image/png') then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  if p_transaction_id is not null and not exists (
    select 1 from public.transactions
    where id = p_transaction_id and business_id = p_business_id
  ) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  v_ext := case when v_mime = 'image/png' then 'png' else 'jpg' end;
  v_path := p_business_id::text || '/' || v_id::text || '.' || v_ext;

  insert into public.attachments (
    id, business_id, transaction_id, storage_path, mime_type, size_bytes, created_by
  ) values (
    v_id, p_business_id, p_transaction_id, v_path, v_mime, p_size_bytes, auth.uid()
  );

  perform public.audit(p_business_id, 'attachment.created', 'attachment', v_id,
    jsonb_build_object(
      'mime_type', v_mime,
      'size_bytes', p_size_bytes,
      'linked', p_transaction_id is not null
    ));

  v_result := jsonb_build_object(
    'attachment_id', v_id,
    'storage_path', v_path,
    'bucket', 'papers',
    'mime_type', v_mime,
    'size_bytes', p_size_bytes,
    'transaction_id', p_transaction_id
  );
  return public.sync_record(p_business_id, p_client_operation_id, 'create_attachment', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;

revoke all on function public.rpc_create_attachment(uuid, uuid, text, integer, uuid) from public, anon;
grant execute on function public.rpc_create_attachment(uuid, uuid, text, integer, uuid) to authenticated;

-- Link a paper to a sale or expense after that entry is posted.
create or replace function public.rpc_link_attachment(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_attachment_id uuid,
  p_transaction_id uuid
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_row public.attachments%rowtype;
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  perform public.assert_feature(p_business_id, 'paper');

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null or p_attachment_id is null or p_transaction_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  select * into v_row from public.attachments
  where id = p_attachment_id and business_id = p_business_id
  for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.transactions
    where id = p_transaction_id and business_id = p_business_id
  ) then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;

  if v_row.transaction_id is not null and v_row.transaction_id <> p_transaction_id then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  update public.attachments
  set transaction_id = p_transaction_id
  where id = v_row.id;

  perform public.audit(p_business_id, 'attachment.linked', 'attachment', v_row.id,
    jsonb_build_object('transaction_id', p_transaction_id));

  v_result := jsonb_build_object(
    'attachment_id', v_row.id,
    'transaction_id', p_transaction_id,
    'storage_path', v_row.storage_path,
    'bucket', 'papers'
  );
  return public.sync_record(p_business_id, p_client_operation_id, 'link_attachment', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;

revoke all on function public.rpc_link_attachment(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.rpc_link_attachment(uuid, uuid, uuid, uuid) to authenticated;

-- Papers for one daybook entry (for the detail screen).
create or replace function public.rpc_list_attachments(
  p_business_id uuid,
  p_transaction_id uuid
) returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  -- Reading needs the feature so a shop without the switch does not see old papers after it is turned off.
  if not public.has_feature(p_business_id, 'paper') then
    return '[]'::jsonb;
  end if;
  if p_transaction_id is null then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'attachment_id', a.id,
      'storage_path', a.storage_path,
      'bucket', 'papers',
      'mime_type', a.mime_type,
      'size_bytes', a.size_bytes,
      'created_at', a.created_at
    ) order by a.created_at)
    from public.attachments a
    where a.business_id = p_business_id and a.transaction_id = p_transaction_id
  ), '[]'::jsonb);
end $$;

revoke all on function public.rpc_list_attachments(uuid, uuid) from public, anon;
grant execute on function public.rpc_list_attachments(uuid, uuid) to authenticated;
