-- Optional ways of getting paid: Bank and Cheque.
--
-- Every shop starts with Cash and Mobile Money only, so the money choice stays short. An owner or
-- manager switches Bank or Cheque on in Business settings. Switching on adds a money account of that
-- type, or brings back the one switched off before (with its history). Switching off hides it from
-- every money choice, but only when nothing is left in it: hiding an account that still holds money
-- would take that money out of "money available".

create or replace function public.rpc_set_payment_method(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_method text,
  p_enabled boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_type public.account_type;
  v_account_id uuid;
  v_name text;
  v_currency char(3);
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;
  if p_client_operation_id is null or p_enabled is null or p_method is null
     or p_method not in ('bank', 'cheque') then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  v_type := p_method::public.account_type;

  if p_enabled then
    -- Already on: nothing to do.
    select id into v_account_id from public.money_accounts
    where business_id = p_business_id and type = v_type and is_active
    order by sort_order, created_at limit 1;

    if v_account_id is null then
      -- Switched off before: bring the same account back, so its history stays in one place.
      select id into v_account_id from public.money_accounts
      where business_id = p_business_id and type = v_type
      order by sort_order, created_at limit 1
      for update;

      if v_account_id is not null then
        update public.money_accounts set is_active = true where id = v_account_id;
      else
        select currency_code into v_currency from public.businesses where id = p_business_id;
        v_name := case p_method when 'bank' then 'Bank' else 'Cheque' end;
        -- Names are unique per shop. Keep the plain name unless another account already uses it.
        if exists (select 1 from public.money_accounts where business_id = p_business_id and name = v_name) then
          v_name := v_name || case p_method when 'bank' then ' account' else 's' end;
        end if;
        insert into public.money_accounts (business_id, name, type, currency_code, is_default, sort_order)
        select p_business_id, v_name, v_type, v_currency, false,
               coalesce(max(sort_order), 0) + 1
        from public.money_accounts where business_id = p_business_id
        returning id into v_account_id;
      end if;
    end if;
  else
    -- Refuse while any account of this type still holds money. The shop moves it first (a transfer).
    if exists (
      select 1 from public.money_accounts ma
      join public.money_movements mm on mm.money_account_id = ma.id
      where ma.business_id = p_business_id and ma.type = v_type and ma.is_active
      group by ma.id
      having sum(mm.amount_minor) <> 0
    ) then
      raise exception 'AZ_ACCOUNT_HAS_MONEY' using errcode = '22023';
    end if;
    update public.money_accounts set is_active = false
    where business_id = p_business_id and type = v_type and is_active;
  end if;

  perform public.audit(p_business_id, 'payment_method.changed', 'money_account', v_account_id,
    jsonb_build_object('method', p_method, 'enabled', p_enabled));
  v_result := jsonb_build_object('method', p_method, 'enabled', p_enabled, 'money_account_id', v_account_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'set_payment_method', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;

revoke all on function public.rpc_set_payment_method(uuid, uuid, text, boolean) from public, anon;
grant execute on function public.rpc_set_payment_method(uuid, uuid, text, boolean) to authenticated;
