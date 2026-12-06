-- A superadmin can delete an account (owner's word of 2026-12-06: "we should be able to delete accounts as
-- superadmins").
--
-- * Only a superadmin. No right can be handed out for this.
-- * The admin types the account's email again and gives a reason; both are checked here, not only on the screen.
-- * A shop's books are never deleted or left without an owner by this function. An account is refused when it
--   owns a shop, or when anything in any shop's books carries its name (a shop it created, an entry, an invoice,
--   a loan, a deposit, a payment). Such an account is dealt with by suspending the shop.
-- * A team account is refused: take it off the team first. Nobody deletes their own account here.
-- * A staff member who never entered anything can be deleted; their place in the shop goes with them.
-- * The deletion is audited with the email and the reason.

create or replace function public.rpc_admin_delete_account(p_user_id uuid, p_email text, p_reason text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_email text;
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
begin
  perform public.assert_super_admin();
  if p_user_id is null or char_length(v_reason) not between 3 and 240 then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select u.email into v_email from auth.users u where u.id = p_user_id for update;
  if not found then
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
  return jsonb_build_object('id', p_user_id, 'deleted', true);
end $$;
revoke all on function public.rpc_admin_delete_account(uuid, text, text) from public, anon;
grant execute on function public.rpc_admin_delete_account(uuid, text, text) to authenticated;
