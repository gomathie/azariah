-- A superadmin can delete a shop and its books (owner's word of 2026-12-12: "admins should be able to
-- delete shops").
--
-- * Superadmin only, like deleting an account. No right can be handed out for this.
-- * The admin types the shop name again and gives a reason; both are checked here.
-- * The shop row is deleted. Almost every table that belongs to a shop is ON DELETE CASCADE.
--   `commissions` is ON DELETE RESTRICT, so those rows go first. Paper photos in Storage go too.
-- * People who belonged to the shop keep their accounts. An account that no longer owns a shop can
--   then be deleted with rpc_admin_delete_account, if nothing else in another shop's books names it.
-- * Audited as shop.deleted with the name and the reason. The audit row is not tied to the shop,
--   so it stays after the shop is gone.

create or replace function public.rpc_admin_delete_shop(p_business_id uuid, p_name text, p_reason text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_name text;
  v_reason text := btrim(public.clean_text(coalesce(p_reason, '')));
  v_typed text := btrim(public.clean_text(coalesce(p_name, '')));
begin
  perform public.assert_super_admin();
  if p_business_id is null or char_length(v_reason) not between 3 and 240 or v_typed = '' then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  select b.name into v_name from public.businesses b where b.id = p_business_id for update;
  if not found then
    raise exception 'AZ_NOT_FOUND' using errcode = '22023';
  end if;
  if v_typed is distinct from v_name then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  -- Shares owed to an account manager point at the shop and at the payment with RESTRICT.
  delete from public.commissions where business_id = p_business_id;

  -- Photos are in Storage, not in a table that cascades from the shop.
  delete from storage.objects
   where bucket_id = 'papers'
     and name like p_business_id::text || '/%';

  delete from public.businesses where id = p_business_id;

  perform public.audit(null, 'shop.deleted', 'business', p_business_id,
    jsonb_build_object('name', v_name, 'reason', v_reason));
  return jsonb_build_object('id', p_business_id, 'deleted', true);
end $$;
revoke all on function public.rpc_admin_delete_shop(uuid, text, text) from public, anon;
grant execute on function public.rpc_admin_delete_shop(uuid, text, text) to authenticated;
