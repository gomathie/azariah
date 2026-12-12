-- 1. Shop logo and receipt colour move to Basic (owner's 2026-12-06 change): every shop can put its
--    logo and colour on invoices, receipts and statements without needing Plus or an admin switch.
--    Hiding the "Made with Azaria" footer stays a Plus perk.
-- 2. Add `pharmacy` as a kind of shop with its own starting categories (template at sign-up).

create or replace function public.document_branding(p_business_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'logo', r.logo,
    'colour', r.colour,
    'hide_footer', (r.hide_footer and public.has_plus(p_business_id))
  )
  from public.business_branding r
  where r.business_id = p_business_id
    and (r.logo is not null or r.colour is not null or (r.hide_footer and public.has_plus(p_business_id)));
$$;
revoke all on function public.document_branding(uuid) from public, anon, authenticated;

create or replace function public.rpc_get_branding(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id);
  return coalesce(
    (select jsonb_build_object(
       'logo', r.logo,
       'colour', r.colour,
       'hide_footer', (r.hide_footer and public.has_plus(p_business_id))
     )
     from public.business_branding r where r.business_id = p_business_id),
    jsonb_build_object('logo', null, 'colour', null, 'hide_footer', false));
end $$;
revoke all on function public.rpc_get_branding(uuid) from public, anon;
grant execute on function public.rpc_get_branding(uuid) to authenticated;

create or replace function public.rpc_save_branding(
  p_client_operation_id uuid, p_business_id uuid, p_logo text, p_colour text, p_hide_footer boolean
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_colour text := nullif(lower(btrim(coalesce(p_colour, ''))), '');
  v_logo text := nullif(p_logo, '');
  v_hide boolean := coalesce(p_hide_footer, false) and public.has_plus(p_business_id);
  v_result jsonb;
begin
  perform public.assert_member(p_business_id, '{owner,manager}');
  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then return v_existing; end if;
  if p_client_operation_id is null
     or (v_colour is not null and v_colour !~ '^#[0-9a-f]{6}$')
     or (v_logo is not null and (char_length(v_logo) > 120000
                                 or v_logo !~ '^data:image/(png|jpeg);base64,[A-Za-z0-9+/=]+$')) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;
  insert into public.business_branding (business_id, logo, colour, hide_footer, updated_by)
  values (p_business_id, v_logo, v_colour, v_hide, auth.uid())
  on conflict (business_id) do update
    set logo = excluded.logo, colour = excluded.colour, hide_footer = excluded.hide_footer,
        updated_at = now(), updated_by = excluded.updated_by;
  perform public.audit(p_business_id, 'branding.saved', 'business', p_business_id,
    jsonb_build_object('has_logo', v_logo is not null, 'colour', v_colour, 'hide_footer', v_hide));
  v_result := jsonb_build_object('saved', true);
  return public.sync_record(p_business_id, p_client_operation_id, 'save_branding', v_result);
end $$;
revoke all on function public.rpc_save_branding(uuid, uuid, text, text, boolean) from public, anon;
grant execute on function public.rpc_save_branding(uuid, uuid, text, text, boolean) to authenticated;

-- Pharmacy as a kind of shop with its own starting categories on creation.
alter table public.businesses drop constraint businesses_business_type_check;
alter table public.businesses add constraint businesses_business_type_check
  check (business_type in ('retail', 'food', 'services', 'salon', 'pharmacy', 'other'));

create or replace function public.create_business_core(
  p_client_operation_id uuid,
  p_name text,
  p_business_type text,
  p_country_code text,
  p_timezone text,
  p_currency_code text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_business_id uuid;
  v_result jsonb;
  v_type text := lower(coalesce(p_business_type, 'other'));
begin
  if v_uid is null then
    raise exception 'AZ_FORBIDDEN' using errcode = '42501';
  end if;

  v_existing := public.sync_replay(p_client_operation_id);
  if v_existing is not null then
    return v_existing;
  end if;

  if p_client_operation_id is null
     or p_name is null or length(btrim(p_name)) not between 1 and 120
     or v_type not in ('retail', 'food', 'services', 'salon', 'pharmacy', 'other')
     or p_country_code !~ '^[A-Z]{2}$'
     or p_currency_code !~ '^[A-Z]{3}$'
     or p_timezone is null or not exists (select 1 from pg_timezone_names where name = p_timezone) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)
  values (btrim(p_name), v_type, p_country_code, p_timezone, p_currency_code,
          public.currency_minor_unit(p_currency_code), v_uid)
  returning id into v_business_id;

  insert into public.business_memberships (business_id, user_id, role, status)
  values (v_business_id, v_uid, 'owner', 'active');

  insert into public.business_preferences (business_id) values (v_business_id);

  insert into public.money_accounts (business_id, name, type, currency_code, is_default, sort_order) values
    (v_business_id, 'Cash', 'cash', p_currency_code, true, 0),
    (v_business_id, 'Mobile Money', 'mobile_money', p_currency_code, false, 1);

  -- sale categories
  insert into public.categories (business_id, kind, name, sort_order)
  select v_business_id, 'sale', n, ord from (values
    ('Sales', 0)
  ) as t(n, ord);
  insert into public.categories (business_id, kind, name, sort_order)
  select v_business_id, 'sale', n, ord from (
    select * from (values
      ('retail', 'Goods sold', 1),
      ('food', 'Meals', 1), ('food', 'Drinks', 2), ('food', 'Event orders', 3),
      ('services', 'Jobs', 1), ('services', 'Advance payments', 2),
      ('salon', 'Hair', 1), ('salon', 'Nails and beauty', 2), ('salon', 'Products sold', 3),
      ('pharmacy', 'Prescriptions', 1), ('pharmacy', 'Over-the-counter (OTC)', 2),
      ('pharmacy', 'Supplements and vitamins', 3), ('pharmacy', 'Medical supplies', 4)
    ) as v(bt, n, ord) where bt = v_type
  ) as t(bt, n, ord);

  -- operating expense categories
  insert into public.categories (business_id, kind, name, sort_order)
  select v_business_id, 'operating_expense', n, ord from (values
    ('Rent', 0), ('Transport', 1), ('Airtime and data', 2), ('Packaging', 3),
    ('Electricity and water', 4), ('Wages', 5), ('Other expense', 9)
  ) as t(n, ord);
  insert into public.categories (business_id, kind, name, sort_order)
  select v_business_id, 'operating_expense', n, ord from (
    select * from (values
      ('food', 'Gas and fuel', 6), ('services', 'Tools and repairs', 6),
      ('salon', 'Tools and repairs', 6), ('salon', 'Towels and cleaning', 7),
      ('pharmacy', 'Cold chain and storage', 6), ('pharmacy', 'Licensing and regulatory', 7)
    ) as v(bt, n, ord) where bt = v_type
  ) as t(bt, n, ord);

  -- stock purchase categories
  insert into public.categories (business_id, kind, name, sort_order)
  select v_business_id, 'stock_purchase', n, 0 from (values (
    case v_type when 'retail' then 'Goods for resale'
                when 'food' then 'Ingredients'
                when 'services' then 'Materials'
                when 'salon' then 'Hair and beauty supplies'
                when 'pharmacy' then 'Medicines and pharmaceuticals'
                else 'Stock' end
  )) as t(n);

  perform public.audit(v_business_id, 'business.created', 'business', v_business_id,
                       jsonb_build_object('name', btrim(p_name), 'business_type', v_type));

  v_result := jsonb_build_object('business_id', v_business_id);
  return public.sync_record(v_business_id, p_client_operation_id, 'create_business', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.create_business_core(uuid, text, text, text, text, text) from public, anon, authenticated;
