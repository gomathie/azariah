-- Fixes from the Supabase security and performance advisors (run 2026-12-01).
-- Nothing here changes data or what any person can do in the app.

-- 1. handle_new_user() is the sign-up trigger. Revoking from PUBLIC (20261116000100) does not undo
--    Supabase's own grants to anon and authenticated, so it was still reachable at
--    /rest/v1/rpc/handle_new_user. Triggers do not need EXECUTE; take it away from both.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- 2. Foreign keys used in joins without an index that starts with them. The tenant-first
--    composite indexes stay; these serve the joins that go by the key alone.
--    money_movements → money_accounts: every balance (v_account_balances) and "Paid into".
create index if not exists money_movements_money_account_idx on public.money_movements (money_account_id);
--    documents → transactions: issuing a receipt or invoice, and reversals cancelling documents.
create index if not exists documents_transaction_idx on public.documents (transaction_id);
--    transactions → transactions: finding what a reversal reverses.
create index if not exists transactions_reverses_idx on public.transactions (reverses_transaction_id)
  where reverses_transaction_id is not null;
--    transactions → categories: spending by category in reports.
create index if not exists transactions_category_idx on public.transactions (category_id)
  where category_id is not null;

-- 3. Ask for the signed-in user once per query, not once per row (Supabase's advice for RLS).
alter policy profiles_select_own on public.profiles
  using (id = (select auth.uid()));
alter policy profiles_update_own on public.profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));
