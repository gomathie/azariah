-- How customers pay you (owner, 2026-12-14): a shop's bank and Mobile Money details, printed on invoices.
-- Design: docs/superpowers/specs/2026-12-14-invoice-pay-details-design.md
--
-- 1. business_pay_details: one row per shop, RLS on, no API grants. Read through rpc_get_pay_details
--    (any member) and document_payload; written only by rpc_set_pay_details (owner or manager).
-- 2. rpc_set_pay_details: idempotent (rule 10), audited without the numbers, all blank deletes the row.
-- 3. document_payload gains 'pay_to': the details for an invoice, null for a receipt or when there are none.
--    Read when the invoice is shown, so invoices already issued show the current details.
-- Free for every shop: no Premium check.

create table public.business_pay_details (
  business_id uuid primary key references public.businesses (id) on delete cascade,
  bank_name text check (bank_name is null or char_length(bank_name) between 1 and 60),
  account_name text check (account_name is null or char_length(account_name) between 1 and 80),
  account_number text check (account_number is null or account_number ~ '^[0-9A-Za-z][0-9A-Za-z -]{2,32}[0-9A-Za-z]$'),
  bank_branch text check (bank_branch is null or char_length(bank_branch) between 1 and 60),
  momo_number text check (momo_number is null
    or (length(momo_number) <= 32 and momo_number ~ '^[0-9+() .-]+$' and momo_number ~ '[0-9]')),
  momo_name text check (momo_name is null or char_length(momo_name) between 1 and 80),
  updated_at timestamptz not null default now(),
  -- A bank needs its name, the account name and the number together; a branch alone means nothing.
  constraint pay_details_bank_whole check (
    (bank_name is null and account_name is null and account_number is null and bank_branch is null)
    or (bank_name is not null and account_name is not null and account_number is not null)),
  constraint pay_details_momo_needs_number check (momo_name is null or momo_number is not null),
  constraint pay_details_not_empty check (bank_name is not null or momo_number is not null)
);

alter table public.business_pay_details enable row level security;
revoke all on public.business_pay_details from public, anon, authenticated;

create trigger business_pay_details_clean before insert or update on public.business_pay_details
  for each row execute function public.clean_text_columns('bank_name', 'account_name', 'bank_branch', 'momo_name');

-- What the shop has saved, as one object; every field null when nothing is saved.
create or replace function public.pay_details_json(p_business_id uuid)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'bank_name', pd.bank_name,
    'account_name', pd.account_name,
    'account_number', pd.account_number,
    'bank_branch', pd.bank_branch,
    'momo_number', pd.momo_number,
    'momo_name', pd.momo_name)
  from (select 1) one
  left join public.business_pay_details pd on pd.business_id = p_business_id;
$$;
revoke all on function public.pay_details_json(uuid) from public, anon, authenticated;

create or replace function public.rpc_get_pay_details(p_business_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public, pg_temp
as $$
begin
  perform public.assert_member(p_business_id, '{owner,manager,staff}');
  return public.pay_details_json(p_business_id);
end $$;
revoke all on function public.rpc_get_pay_details(uuid) from public, anon;
grant execute on function public.rpc_get_pay_details(uuid) to authenticated;

create or replace function public.rpc_set_pay_details(
  p_client_operation_id uuid,
  p_business_id uuid,
  p_bank_name text,
  p_account_name text,
  p_account_number text,
  p_bank_branch text,
  p_momo_number text,
  p_momo_name text
) returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_existing jsonb;
  v_bank text := nullif(btrim(public.clean_text(coalesce(p_bank_name, ''))), '');
  v_account_name text := nullif(btrim(public.clean_text(coalesce(p_account_name, ''))), '');
  -- Spaces inside a number are how people write it; runs of spaces become one.
  v_account_number text := nullif(regexp_replace(btrim(coalesce(p_account_number, '')), '\s+', ' ', 'g'), '');
  v_branch text := nullif(btrim(public.clean_text(coalesce(p_bank_branch, ''))), '');
  v_momo text := nullif(btrim(coalesce(p_momo_number, '')), '');
  v_momo_name text := nullif(btrim(public.clean_text(coalesce(p_momo_name, ''))), '');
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

  if (v_bank is not null and char_length(v_bank) > 60)
     or (v_account_name is not null and char_length(v_account_name) > 80)
     or (v_branch is not null and char_length(v_branch) > 60)
     or (v_momo_name is not null and char_length(v_momo_name) > 80)
     or (v_account_number is not null and v_account_number !~ '^[0-9A-Za-z][0-9A-Za-z -]{2,32}[0-9A-Za-z]$')
     or (v_momo is not null and not (length(v_momo) <= 32 and v_momo ~ '^[0-9+() .-]+$' and v_momo ~ '[0-9]'))
     or ((v_bank is not null or v_account_name is not null or v_account_number is not null or v_branch is not null)
         and (v_bank is null or v_account_name is null or v_account_number is null))
     or (v_momo_name is not null and v_momo is null) then
    raise exception 'AZ_INVALID_INPUT' using errcode = '22023';
  end if;

  if v_bank is null and v_momo is null then
    delete from public.business_pay_details where business_id = p_business_id;
  else
    insert into public.business_pay_details as pd
      (business_id, bank_name, account_name, account_number, bank_branch, momo_number, momo_name, updated_at)
    values (p_business_id, v_bank, v_account_name, v_account_number, v_branch, v_momo, v_momo_name, now())
    on conflict (business_id) do update set
      bank_name = excluded.bank_name, account_name = excluded.account_name,
      account_number = excluded.account_number, bank_branch = excluded.bank_branch,
      momo_number = excluded.momo_number, momo_name = excluded.momo_name, updated_at = now();
  end if;

  perform public.audit(p_business_id, 'business.pay_details_changed', 'business', p_business_id,
    jsonb_build_object('has_bank', v_bank is not null, 'has_momo', v_momo is not null));
  v_result := public.pay_details_json(p_business_id);
  return public.sync_record(p_business_id, p_client_operation_id, 'set_pay_details', v_result);
exception
  when unique_violation then
    v_existing := public.sync_replay(p_client_operation_id);
    if v_existing is not null then
      return v_existing;
    end if;
    raise;
end $$;
revoke all on function public.rpc_set_pay_details(uuid, uuid, text, text, text, text, text, text) from public, anon;
grant execute on function public.rpc_set_pay_details(uuid, uuid, text, text, text, text, text, text) to authenticated;

-- Where to pay, for an invoice only.
create or replace function public.document_pay_to(p_business_id uuid, p_kind text)
returns jsonb
language sql stable security definer
set search_path = public, pg_temp
as $$
  select case when p_kind = 'invoice'
              and exists (select 1 from public.business_pay_details where business_id = p_business_id)
         then public.pay_details_json(p_business_id) end;
$$;
revoke all on function public.document_pay_to(uuid, text) from public, anon, authenticated;

do $$
declare
  v_def text;
  v_old text := '''paid_into'', (';
begin
  select replace(pg_get_functiondef(p.oid), E'\r', '') into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'document_payload';
  if v_def is null or position(v_old in v_def) = 0 then
    raise exception 'pay details: the document payload has changed shape';
  end if;
  if position('document_pay_to' in v_def) = 0 then
    execute replace(v_def, v_old, '''pay_to'', public.document_pay_to(d.business_id, d.kind),' || E'\n    ' || v_old);
  end if;
end $$;
