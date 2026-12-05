-- Security review of 2026-12-05. Nothing here changes what a screen does; each part closes a
-- way round the functions that the app itself never used. See docs/SECURITY.md, "Review of 2026-12-05".

-- 1. Helper and trigger functions were executable by everyone (the Postgres default), visitors
--    included. None could do harm when called, but nothing outside the database needs them.
revoke all on function public.billing_grace() from public, anon;
revoke all on function public.clean_discount_codes() from public, anon, authenticated;
revoke all on function public.clean_loans() from public, anon, authenticated;
revoke all on function public.guard_deposit_reversal() from public, anon, authenticated;
revoke all on function public.guard_loan_reversal() from public, anon, authenticated;
revoke all on function public.set_updated_at() from public, anon, authenticated;
revoke all on function public.currency_minor_unit(text) from public, anon;
grant execute on function public.billing_grace() to authenticated;
grant execute on function public.currency_minor_unit(text) to authenticated;

-- 2. A shop's row could be changed directly by its owner (name, kind, country, time zone), past
--    the function that checks and audits a rename, and with a time zone nobody checked. The app
--    only ever used the functions (ADR-002), so the direct way is closed.
revoke update on public.businesses from authenticated;
revoke update (business_type, country_code, name, timezone) on public.businesses from authenticated;
drop policy if exists businesses_update_owner on public.businesses;

-- 3. Limits on two values a signed-in person can write directly.
--    "not valid" leaves rows already there alone and checks every new write.
alter table public.profiles
  add constraint profiles_display_name_length
  check (display_name is null or char_length(display_name) <= 120) not valid;
alter table public.business_preferences
  add constraint business_preferences_settings_size
  check (pg_column_size(settings) <= 8192) not valid;

-- 4. Typed text is data: the four tables that hold typed text but had no cleaning trigger get
--    one, so invisible control characters are removed whichever function writes the row.
create or replace function public.clean_text_columns() returns trigger
language plpgsql set search_path = public, pg_temp as $$
declare
  v_col text;
  v_row jsonb := to_jsonb(new);
  v_patch jsonb := '{}'::jsonb;
begin
  foreach v_col in array tg_argv loop
    if v_row ->> v_col is not null then
      v_patch := v_patch || jsonb_build_object(v_col, btrim(public.clean_text(v_row ->> v_col)));
    end if;
  end loop;
  if v_patch <> '{}'::jsonb then
    new := jsonb_populate_record(new, v_patch);
  end if;
  return new;
end $$;
revoke all on function public.clean_text_columns() from public, anon, authenticated;

create trigger account_managers_clean before insert or update on public.account_managers
  for each row execute function public.clean_text_columns('note');
create trigger commissions_clean before insert or update on public.commissions
  for each row execute function public.clean_text_columns('cancel_reason', 'payout_reference');
create trigger shop_referrals_clean before insert or update on public.shop_referrals
  for each row execute function public.clean_text_columns('heard_from');
create trigger platform_admins_clean before insert or update on public.platform_admins
  for each row execute function public.clean_text_columns('note');
