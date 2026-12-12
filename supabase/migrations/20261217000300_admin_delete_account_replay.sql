-- Deleting an account uses the same retry rule as deleting a shop (owner's word of 2026-12-12:
-- "also allow idenpotency on button to prevent duplications").
--
-- The live function still takes the same three values. A fourth, p_client_operation_id, is
-- optional so an older screen can still call it. When it is sent, a repeat of the same id
-- returns the first answer instead of trying to delete an account that is already gone.
-- The stored result has no shop id: deleting an account does not belong to one shop.

drop function if exists public.rpc_admin_delete_account(uuid, text, text);

create or replace function public.rpc_admin_delete_account(
  p_user_id uuid,
  p_email text,
  p_reason text,
  p_client_operation_id uuid default null
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_email text;
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
  v_result jsonb;
begin
  perform public.assert_super_admin();
  if p_client_operation_id is not null then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
  end if;
  if p_user_id is null or char_length(v_reason) not between 3 and 240 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select u.email into v_email from auth.users u where u.id = p_user_id for update;
  if not found then
    if p_client_operation_id is not null then
      v_existing := public.sync_replay(p_client_operation_id);
      if v_existing is not null then
        return v_existing;
      end if;
    end if;
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  -- The email typed again must be this account's.
  if lower(btrim(coalesce(p_email, ''))) is distinct from lower(coalesce(v_email, '')) or coalesce(v_email, '') = '' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  if p_user_id = auth.uid() or exists (select 1 from public.platform_admins a where a.user_id = p_user_id) then
    raise exception 'AZ_ACCOUNT_ON_TEAM' using errcode = '22023';
  end if;
  if exists (select 1 from public.business_memberships m where m.user_id = p_user_id and m.role = 'owner') then
    raise exception 'AZ_ACCOUNT_HAS_RECORDS' using errcode = '22023';
  end if;

  begin
    delete from auth.users where id = p_user_id;
  exception when foreign_key_violation then
    -- Something in a shop's books, or the account managers list, still carries this account.
    raise exception 'AZ_ACCOUNT_HAS_RECORDS' using errcode = '22023';
  end;

  perform public.audit(null, 'account.deleted', 'user', p_user_id,
    jsonb_build_object('email', v_email, 'reason', v_reason));
  v_result := jsonb_build_object('id', p_user_id, 'deleted', true);
  if p_client_operation_id is null then
    return v_result;
  end if;
  return public.sync_record(null, p_client_operation_id, 'admin_delete_account', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_admin_delete_account(uuid, text, text, uuid) from public, anon;
grant execute on function public.rpc_admin_delete_account(uuid, text, text, uuid) to authenticated;
