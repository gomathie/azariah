# Account Managers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Load `.claude/skills/vue-supabase-offline-pwa/SKILL.md` before any task.

**Goal:** A superadmin can make someone an account manager. The account manager shares a personal code or link, every shop that signs up through it is assigned to them, and each time an assigned shop pays for Azaria Plus they earn a commission: 5% by default, or the rate the superadmin set for that shop or for that manager (amended 2026-12-05, see "Amendment").

**Architecture:** Account managers live in their own table, outside `platform_admins`. Reason: `rpc_admin_list_accounts`, `rpc_admin_list_businesses` and `rpc_admin_overview` admit *any* platform admin without a named right, so an account manager added as an admin would see every account and every shop. A shop is linked to at most one manager in `shop_referrals`. The link is written when the shop is created (from a typed code or a remembered link) or later by a superadmin. A commission row is written inside `billing_mark_paid`, which is the one place a payment becomes paid (ADR-010). The rate is copied onto the row at that moment, so a later rate change never rewrites history. Account managers see their own shops' names, Plus status and payments, never the shops' books.

**Tech Stack:** Supabase Postgres (SECURITY DEFINER `rpc_*`, pgTAP), Vue 3 + TS, Pinia, vue-i18n (en, fr, tw), Vitest, Playwright.

**Spec:** the owner's request of 2026-12-01 (quoted under "Owner's request" below), plus ADR-010 and ADR-011 in `docs/architecture/ADR.md`. The new ADR-013 written in Task 1 records the decisions (ADR-012 is loans).

## Owner's request (2026-12-01)

> In the superadmins, I want a user called the account manager. The account manager onboards users of the app, and when a user makes payment they get either 10% by default or the percentage set for them by the superadmin. They onboard new clients/shops with their referral code, and these shop accounts are assigned to them. If a user signs up without any referral code, we can still find out who shared with them so they can be assigned. Account managers can share their own links for people to sign up.

## Amendment (2026-12-05)

The owner's message of 2026-12-05 changes two things and asks how to make the role work better. Where this section and the text below disagree, this section wins.

> Any payment made by a customer/shop should allocate a set percentage to the account manager, and by default it is 5% and may differ for each client/shop they bring.

**Changed**

| # | Was | Now |
|---|---|---|
| D12 | Default 10%. | Default **5%**. |
| D13 | One rate per manager. | A rate can be set **per shop**. Order: the shop's rate, else the manager's rate, else the default. `shop_referrals` gains `percent numeric(5,2) null check (percent between 0 and 50)`; `rpc_admin_assign_shop` gains `p_percent numeric default null`; new `rpc_admin_set_shop_commission(p_business_id uuid, p_percent numeric /* null = follow the manager */)` (superadmin, audited as `commission.shop_rate_set`). `record_commission` uses `coalesce(shop_referrals.percent, account_manager_percent(manager))`. The manager's shop list and the console's shop drawer show each shop's rate. |

New tests in Task 3: `shop_rate_beats_manager_rate` (shop 8, manager 12.5, payment 8000 → 640), `shop_rate_null_follows_manager`, `shop_rate_change_does_not_touch_old_rows`.

**Numbering.** Loans took ADR-012, test `0024` and the first December migrations. This plan now uses ADR-013, tests `0026_account_managers` and `0027_commissions`, and migration names dated on the day the work starts.

**Live data.** Shops already exist, all without a manager. They stay unassigned until a superadmin assigns them; no commission is created for payments made before a shop was assigned. `rpc_create_business_and_owner` must keep accepting the six-argument call for one release (give the three new parameters defaults and keep the old signature as a thin wrapper), because a phone may still run the old site when the database changes. This replaces "drop the 6-argument version" in Task 2; drop it in a later migration.

**Improvements from research (2026-12-05)**

What programmes that pay people to bring in customers have learned, and what this plan does about it. The sources are vendor guides and trade press, so the figures are rough guides, not rules.

| Finding | What it means here | In this plan |
|---|---|---|
| Pay on money collected, never on sign-ups. | Already the design (D1, D2). A sign-up alone earns nothing, which removes the reason to register fake shops. | Kept. |
| Refunds and reversed payments must take the commission back, usually by setting it against the next payout. | `rpc_admin_cancel_commission` exists for a refund. | **Add:** a commission is "owed" but only *payable* 14 days after the payment (`payable_at`), so a refund inside two weeks never needs money back from a manager. The console's payout list shows payable rows only. Owner can set the days in `account_manager_settings.hold_days` (default 14). |
| Programmes write down how long a customer keeps earning for the partner: 12 months, 24 months or for life. An unwritten rule causes disputes. | D1 says "for as long as the shop stays assigned". The owner's 2026-12-05 words ("any payment made") match that. | **Kept as for life**, written in ADR-013. `account_manager_settings.earning_months` (null = no limit) is added so the owner can limit it later without a migration; a limit applies only to shops linked after it is set. |
| A minimum payout avoids many tiny transfers. | Manual MoMo payouts cost time and fees. | **Add:** `min_payout_minor` setting (default GHS 50.00 = 5000). The payout list groups by manager and marks who is above the line. |
| The best agent networks recruit trusted local people and keep helping the merchant after sign-up; engagement that ends at onboarding is the common failure. | A manager should see which of their shops are stuck, not only which paid. | **Add to the manager's page:** for each shop, a state from facts already allowed by D9 plus one new one: "Not started" (no entry yet), "Using it" (entry in the last 7 days), "Gone quiet" (none for 14 days), and "Plus ends in N days". No money or entry details. Sort so shops that need a visit are first. |
| Renewals are where recurring commission is won or lost. | Managers earn on every renewal, so they are the cheapest reminder there is. | **Add:** "Ends soon" list at the top of the manager's page with a WhatsApp button that opens a ready message with the shop's upgrade link. |
| A person trusts a link more when it names who sent it. | `/join/<CODE>` currently shows the normal sign-up. | **Add:** the join page says "Invited by <manager's display name>" (name only, via `rpc_check_referral_code`). |
| Sharing must be one tap. | Code and link exist. | **Add:** a QR code of the link on the manager's page (drawn in the browser, no service), and "Share on WhatsApp". |
| Partners need to check their own earnings. | D9 lists commissions. | **Add:** a monthly statement on the manager's page (earned, payable, paid to you, with the payout reference), downloadable as PDF with the existing `pdf-lib` helper. |

**Not added, on purpose:** tiers and bonuses (too early to tune), automatic payouts (D4 stands), commission on sign-up or on activation alone (invites fake shops).

## Decisions taken (owner can overturn before Task 1 starts)

| # | Question | Decision in this plan | Why |
|---|---|---|---|
| D1 | What earns commission | Every paid Plus payment from an assigned shop, for as long as the shop stays assigned and the manager is active. | Simplest rule that matches "when a user makes payment, they get…". |
| D2 | Commission base | What the shop actually paid (`billing_payments.amount_minor`, after any discount). A 100% discount or a free trial earns nothing. | You cannot pay out a share of money that never came in. |
| D3 | Rate change | The new rate applies only to payments after the change; each commission row keeps the rate it was earned at. | No surprise changes to money already owed. |
| D4 | Paying managers | Azaria pays managers by hand (Mobile Money or bank). A superadmin marks commissions "paid out" with a reference. No automatic transfers. | Paystack transfers need a separate account setup; manual payout is enough for a small team. |
| D5 | "Signed up without a code, but someone shared with them" | Three routes, in this order: (a) **the link remembers itself**: opening `azariabooks.com/join/<CODE>` stores the code in the browser for 60 days, so a person who signs up days later is still linked; (b) set-up asks **"Who told you about Azaria?"** (optional) and accepts a code, a name or a phone number; (c) a superadmin sees **unassigned shops with that answer** and assigns them by hand. | Covers a link opened earlier, word of mouth and a WhatsApp forward, with a person deciding the unclear cases. |
| D6 | Who manages account managers | Superadmin only: add, set the rate, change the code, deactivate, assign shops, mark payouts. | ADR-011 already makes the superadmin the only person who changes who may do what. Rates are money. |
| D7 | Changing a shop's manager | Once linked, only a superadmin can move or unlink a shop. The move is audited and affects future payments only. | Stops managers or shop owners from rewriting earnings. |
| D8 | Self-referral | A manager earns nothing from a shop they are a member of. The link is refused at set-up and in manual assignment. | Prevents a manager from paying themselves a discount. |
| D9 | What a manager sees | Their code and link, their rate, their shops (name, kind, sign-up date, Plus until, last payment date, total paid) and their commissions. Not sales, customers, balances or entries. | Commission needs payment facts only. ADR-011 keeps shop books to admins who open the shop. |
| D10 | Code format | 6 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (no 0/O/1/I/L), generated; a superadmin may set a custom one of 4–12 letters and digits. Stored upper case, matched case-insensitively. | Easy to read out over the phone. |
| D11 | Can a manager also be a shop owner or support admin | Yes: the three roles are independent tables. | A field agent may run their own shop. |

Payments are off for everyone until a platform admin turns them on (ADR-010). Until then shops are assigned but no commission is earned. This is expected; the manager's page says so.

## Global Constraints

- Money is `bigint` minor units in the database and TS (ADR-001); commission = `floor(amount_minor * percent / 100)`, `percent` is `numeric(5,2)` between 0 and 50.
- Default rate: **5**, stored in `account_manager_settings.default_percent`. The rate for a payment is the shop's own rate if set, else the manager's, else the default.
- Every new table: RLS on, `revoke all … from anon, authenticated`, no policies; only functions touch it (ADR-004, ADR-011 rule "a new table that holds rights is closed to the API").
- Every new function: `security definer`, `set search_path = public, pg_temp`, `revoke all … from public, anon`, then `grant execute … to authenticated` only for `rpc_*` functions the browser calls.
- Superadmin functions start with `perform public.assert_super_admin();`. Manager functions start with `perform public.assert_account_manager();`.
- Every superadmin write and every link made at set-up calls `public.audit(...)`.
- Errors use existing codes: `AZ_FORBIDDEN`, `AZ_INVALID_INPUT`, `AZ_NOT_FOUND`. New: `AZ_CODE_TAKEN` (custom code already used).
- Customer-facing copy in `src/i18n/en.json`, `fr.json`, `tw.json` (Twi stays machine-translated, marked unreviewed). Plain words: "Account manager", "Your code", "Shops you brought", "Earned", "Paid to you". Never "commission ledger", "referral attribution".
- Migrations are local until the owner says to push (dry run first).
- Do not commit; the owner commits.

## Review Focus

1. **A payment applied twice** (webhook and verify both arrive) must make exactly one commission row. Test in Task 3 (`commission_once_per_payment`).
2. **An account manager calling admin functions** (`rpc_admin_list_accounts`, `rpc_admin_list_businesses`, `rpc_admin_open_business`) must get `AZ_FORBIDDEN`. Test in Task 1 (`manager_is_not_admin`).
3. **A code typed in lower case, with spaces or a dash** (`" az-k7p2q "`) must still match. Test in Task 2 (`code_matching_is_forgiving`).
4. **A deactivated manager's link opened after deactivation** must create the shop unlinked, keep what the person typed as the "who told you" answer, and show no error. Test in Task 2 (`inactive_code_is_kept_as_hint`).
5. **The remembered link must not override a code the person typed themselves**, and must expire after 60 days. Test in Task 5 (`typed_code_wins`, `remembered_code_expires`).

---

## File Structure

| File | Responsibility |
|---|---|
| `supabase/migrations/20261202000100_account_managers.sql` | Tables, helpers, superadmin management RPCs (Task 1) |
| `supabase/migrations/20261202000200_shop_referrals.sql` | Linking a shop at set-up and by hand (Task 2) |
| `supabase/migrations/20261202000300_commissions.sql` | Commission on payment, manager dashboard, payouts (Tasks 3–4) |
| `supabase/tests/0024_account_managers.test.sql` | Tasks 1–2 |
| `supabase/tests/0025_commissions.test.sql` | Tasks 3–4 |
| `src/features/referrals/referral.ts` | Remember, read and clear a code in the browser; normalise a code (Task 5) |
| `src/features/referrals/JoinView.vue` | `/join/:code`: remembers the code, sends the person to sign up (Task 5) |
| `src/features/referrals/api.ts` | Browser calls for the manager page (Task 6) |
| `src/features/referrals/AccountManagerView.vue` | `/partner`: the manager's own page (Task 6) |
| `src/features/support/AccountManagersPanel.vue` | Superadmin tab in the support console (Task 7) |
| `src/features/support/api.ts` | Add the superadmin calls (Task 7) |
| `src/features/onboarding/CreateBusinessView.vue` | Code field and "Who told you about Azaria?" (Task 5) |
| `src/stores/business.ts` | Pass referral to `rpc_create_business_and_owner`; `accountManager` flag (Tasks 5–6) |
| `src/router/index.ts` | `/join/:code`, `/partner` with `meta.requiresAccountManager` (Tasks 5–6) |
| `e2e/account-manager.spec.ts` | End-to-end check (Task 8) |
| `docs/architecture/ADR.md` (ADR-013), `docs/SECURITY.md`, `docs/ADMIN_GUIDE.md` (+`.fr.md`), `docs/HANDOFF.md`, `docs/CHANGELOG.md`, `AGENTS.md` | Docs, in the task that changes the behaviour |

---

### Task 1: Account managers, the default rate and superadmin management

**Files:**
- Create: `supabase/migrations/20261202000100_account_managers.sql`
- Create: `supabase/tests/0024_account_managers.test.sql`
- Modify: `docs/architecture/ADR.md` (add ADR-013 from the Decisions table), `docs/SECURITY.md` (section "Account managers")

**Interfaces:**
- Produces tables:
  - `account_managers(user_id uuid pk → auth.users on delete cascade, code text unique not null check (code ~ '^[A-Z0-9]{4,12}$'), percent numeric(5,2) null check (percent between 0 and 50), active boolean not null default true, note text check (length ≤ 200), added_by uuid, created_at, updated_at)`. A null `percent` means "use the default".
  - `account_manager_settings(id boolean pk default true check (id), default_percent numeric(5,2) not null default 5 check between 0 and 50, updated_at)`, seeded with one row.
- Produces helpers (not granted to the browser): `is_account_manager() returns boolean` (active row for `auth.uid()`), `assert_account_manager() returns void` (raises `AZ_FORBIDDEN`), `account_manager_percent(p_user_id uuid) returns numeric` (`coalesce(percent, default_percent)`), `normalise_referral_code(p_code text) returns text` (upper case, strips everything except A–Z and 0–9; empty → null), `new_referral_code() returns text` (D10 alphabet, retries on clash).
- Produces RPCs (superadmin):
  - `rpc_admin_save_account_manager(p_email text, p_percent numeric default null, p_code text default null, p_note text default null) returns jsonb`: creates or updates by email; the account must already exist (`AZ_NOT_FOUND`); a custom code that is taken raises `AZ_CODE_TAKEN`; a new manager without a code gets `new_referral_code()`; reactivates if inactive. Returns `{user_id, email, code, percent, effective_percent, active}`.
  - `rpc_admin_set_account_manager_active(p_user_id uuid, p_active boolean) returns jsonb`: deactivating keeps the row, shops and commissions.
  - `rpc_admin_list_account_managers() returns jsonb`: array of `{user_id, email, code, percent, effective_percent, active, note, shop_count, owed_minor, paid_out_minor, created_at}`. The money columns are 0 until Task 3 exists; write them in Task 3.
  - `rpc_admin_set_default_commission(p_percent numeric) returns jsonb`: returns `{default_percent}`.
- Produces for the browser: `rpc_my_account_manager() returns jsonb`: `null` if the caller is not an active manager, else `{code, effective_percent, payments_on}`.

- [ ] **Step 1: Write the failing tests** in `0024_account_managers.test.sql` (copy the helper block from `_helpers.inc`):
  - `superadmin_adds_manager`: superadmin calls `rpc_admin_save_account_manager('am@test', null)`; the result has `effective_percent = 10` and a 6-character code matching `^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$`.
  - `custom_rate_and_code`: save with `p_percent => 15, p_code => 'kofi-7'`; the stored code is `KOFI7` and `effective_percent = 15`.
  - `code_taken`: a second manager with code `KOFI7` → `throws_ok(..., 'AZ_CODE_TAKEN')`.
  - `default_rate_changes`: `rpc_admin_set_default_commission(12)`; a manager with a null percent now shows 12, and one with 15 still shows 15.
  - `only_superadmin`: a non-super admin holding every right, an ordinary user and a manager each get `AZ_FORBIDDEN` from all four `rpc_admin_*` functions above.
  - `manager_is_not_admin`: a manager calling `rpc_admin_list_accounts`, `rpc_admin_list_businesses`, `rpc_admin_overview` and `rpc_admin_open_business` gets `AZ_FORBIDDEN`; `is_platform_admin()` is false for them.
  - `tables_closed`: `anon` and `authenticated` have no SELECT on `account_managers` or `account_manager_settings` (`table_privs_are`).
  - `my_account_manager`: returns `null` for an ordinary user and `{code, effective_percent: 10, payments_on: false}` for a manager; returns `null` after `rpc_admin_set_account_manager_active(id, false)`.
  - `audited`: each save, (de)activation and default change writes one `audit_events` row with action `account_manager.saved`, `account_manager.activated` / `.deactivated`, `account_manager.default_rate_set`.

- [ ] **Step 2: Run** `npx supabase test db`. Expected: `0024` FAIL (functions missing); every other file PASS.

- [ ] **Step 3: Write the migration** with the tables, helpers and RPCs above. Each superadmin RPC starts with `perform public.assert_super_admin();`. Input checks (`AZ_INVALID_INPUT`): email 3–320 characters, percent 0–50 with at most 2 decimals, note ≤ 200, custom code 4–12 characters after normalising.

- [ ] **Step 4: Run** `npx supabase migration up` and then `npx supabase test db`. Expected: all files PASS, 0024 included.

- [ ] **Step 5: Write ADR-013** from the Decisions table (one bullet per decision, plus "Ruled out: making account managers platform admins; paying commission on list price; automatic payouts"). In `SECURITY.md`, add the "Account managers" section: what they can see (D9) and that the tables are closed to the API. Run `npm run lint` and `npm run type-check`. Expected: PASS.

- [ ] **Step 6: Commit** (owner): `feat(db): account managers and commission rates`

---

### Task 2: Linking a shop to an account manager

**Files:**
- Create: `supabase/migrations/20261202000200_shop_referrals.sql`
- Modify: `supabase/tests/0024_account_managers.test.sql` (append)

**Interfaces:**
- Consumes: Task 1 helpers.
- Produces table `shop_referrals(business_id uuid pk → businesses on delete cascade, account_manager_id uuid null → account_managers(user_id), source text not null check (source in ('code','link','admin')) , heard_from text null check (length ≤ 120), assigned_by uuid, assigned_at timestamptz not null default now())`, with an index on `(account_manager_id, assigned_at desc)`. A row with a null manager holds only the "who told you" answer. Closed to the API.
- Changes `rpc_create_business_and_owner`: **drop** the 6-argument version, then create `rpc_create_business_and_owner(p_client_operation_id uuid, p_name text, p_business_type text, p_country_code text, p_timezone text, p_currency_code text, p_referral_code text default null, p_referral_source text default 'code', p_heard_from text default null) returns jsonb`. Copy the body from `20261123000200_salon_business_type.sql` unchanged and add, after the shop is created:
  - normalise `p_referral_code`; if it is an active manager's code and the caller is not that manager (D8), insert `shop_referrals` with `source = p_referral_source` (`'code'` or `'link'`; anything else → `'code'`);
  - otherwise, if `p_referral_code` or `p_heard_from` is non-empty, insert a row with a null manager and `heard_from = left(coalesce(nullif(p_heard_from,''), p_referral_code), 120)`;
  - audit `shop.referred` when a manager is linked.
  - Keep the idempotent replay: a replayed call returns the first result and writes no second referral row.
  - Old browsers that send 6 named arguments must keep working; the defaults guarantee this.
- Produces `rpc_check_referral_code(p_code text) returns boolean`: authenticated only; true only for an active manager's code. It returns no name, so codes cannot be used to look people up.
- Produces superadmin RPCs:
  - `rpc_admin_assign_shop(p_business_id uuid, p_account_manager_id uuid, p_reason text) returns jsonb`: a null manager unlinks; refuses a manager who is a member of the shop (`AZ_INVALID_INPUT`); `p_reason` is required (1–200 characters); sets `source = 'admin'`; keeps `heard_from`; audits `shop.referral_changed` with the old and new manager.
  - `rpc_admin_list_unassigned_shops(p_before timestamptz default null, p_limit int default 25) returns jsonb`: shops with no manager, newest first, keyset on `created_at`: `{business_id, name, business_type, created_at, owner_email, owner_phone, heard_from}`.

- [ ] **Step 1: Append the failing tests:**
  - `code_links_shop`: a user creates a shop with `p_referral_code => 'KOFI7'`; `shop_referrals` has the manager with `source = 'code'`.
  - `link_source_kept`: with `p_referral_source => 'link'` the source is `'link'`.
  - `code_matching_is_forgiving`: `' kofi-7 '` links the same manager.
  - `inactive_code_is_kept_as_hint`: after deactivating, `'KOFI7'` creates the shop with a null manager, `heard_from = 'KOFI7'`, and no error.
  - `heard_from_only`: no code and `p_heard_from => 'Ama at Makola, 024 555 0101'` → a null-manager row with that text, which appears in `rpc_admin_list_unassigned_shops`.
  - `no_self_referral`: a manager who creates a shop with their own code gets no manager link.
  - `replay_once`: the same `p_client_operation_id` twice → one shop and one referral row.
  - `six_args_still_work`: a call with only the six original named arguments succeeds.
  - `check_code`: true for an active code, false for unknown, inactive and empty codes; `anon` cannot execute it.
  - `assign_by_hand`: a superadmin assigns an unassigned shop, then moves it, then unlinks it; each step writes `shop.referral_changed`; a non-super admin gets `AZ_FORBIDDEN`; assigning a manager who is a member of the shop gets `AZ_INVALID_INPUT`.

- [ ] **Step 2: Run** `npx supabase test db`. Expected: the new tests FAIL.
- [ ] **Step 3: Write the migration** as described above.
- [ ] **Step 4: Run** `npx supabase migration up`, `npx supabase test db`, then `npx supabase gen types typescript --local > src/types/database.ts` and `npm run type-check`. Expected: all PASS. `business.ts` still compiles because the new arguments are optional.
- [ ] **Step 5: Commit** (owner): `feat(db): link shops to account managers at set-up and by hand`

---

### Task 3: Commission on every paid payment

**Files:**
- Create: `supabase/migrations/20261202000300_commissions.sql`
- Create: `supabase/tests/0025_commissions.test.sql`

**Interfaces:**
- Consumes: `billing_mark_paid(p_payment_id uuid, p_channel text, p_paid_at timestamptz)` from `20261123000100_billing.sql:246`, `account_manager_percent()`, `shop_referrals`.
- Produces table `commissions(id uuid pk, payment_id uuid unique not null → billing_payments, account_manager_id uuid not null → account_managers(user_id), business_id uuid not null → businesses, base_amount_minor bigint not null check > 0, percent numeric(5,2) not null, amount_minor bigint not null check ≥ 0, currency_code char(3) not null, status text not null default 'owed' check in ('owed','paid_out','cancelled'), paid_out_at timestamptz, paid_out_by uuid, payout_reference text check (length ≤ 80), created_at)`, with indexes `(account_manager_id, created_at desc)` and `(status) where status = 'owed'`. Closed to the API.
- Changes `billing_mark_paid`: same signature and same return value. After the entitlement update, on the first application only (the `already_paid` path returns earlier, as now), call `public.record_commission(v_payment.id)`.
- Produces `record_commission(p_payment_id uuid) returns void` (not granted): does nothing when `amount_minor = 0`, the shop has no manager, or the manager is inactive; otherwise inserts with `percent = account_manager_percent(manager)` and `amount_minor = floor(base * percent / 100)` using `on conflict (payment_id) do nothing`, then audits `commission.earned`.

- [ ] **Step 1: Write the failing tests** in `0025_commissions.test.sql`. Set up a paid payment by calling `rpc_billing_start_payment` and then `billing_apply_payment` as `service_role`, the way `0018_billing.test.sql` does.
  - `default_five_percent`: a GHS 80.00 payment (`8000`) by a linked shop gives a commission of `400`, `percent = 5`, `status = 'owed'`.
  - `custom_rate`: a manager at 12.5 on `8000` gives `1000`.
  - `rounds_down`: a 7.5% rate on `3333` gives `249`.
  - `discount_base`: a 25% discount code on `8000` gives a base of `6000` and a commission of `600`.
  - `free_earns_nothing`: a 100% discount (applied inside `rpc_billing_start_payment`) and a trial each make no commission row.
  - `commission_once_per_payment`: `billing_apply_payment` called twice gives one row.
  - `unassigned_earns_nothing` and `inactive_manager_earns_nothing`.
  - `rate_snapshot`: change the rate after a payment; the old row keeps its rate and a new payment uses the new one.
  - `reassignment_future_only`: move the shop to manager B; the earlier row stays with A and the next payment goes to B.
  - `table_closed`: no privileges for `anon` or `authenticated` on `commissions`.

- [ ] **Step 2: Run** `npx supabase test db`. Expected: `0025` FAIL.
- [ ] **Step 3: Write the migration.** To change `billing_mark_paid`, use the `pg_get_functiondef` + `replace` pattern from `20261123000400_admin_rights.sql:69-90`, which inserts one line before the final `return` and raises if the anchor is missing. Then update the money columns of `rpc_admin_list_account_managers` (Task 1) to sum `commissions`.
- [ ] **Step 4: Run** `npx supabase migration up` and `npx supabase test db`. Expected: all PASS, and `0018_billing` still PASSES unchanged.
- [ ] **Step 5: Commit** (owner): `feat(db): account managers earn commission on paid Plus payments`

---

### Task 4: The manager's own figures and superadmin payouts

**Files:**
- Modify: `supabase/migrations/20261202000300_commissions.sql` (append; still local, so editing it is fine)
- Modify: `supabase/tests/0025_commissions.test.sql` (append)

**Interfaces:**
- Produces RPCs for the manager (each starts with `assert_account_manager()`):
  - `rpc_my_referred_shops(p_before timestamptz default null, p_limit int default 25) returns jsonb`: the caller's shops, keyset on `assigned_at`: `{name, business_type, joined_at, plus_until, has_plus, last_paid_at, paid_total_minor, earned_minor, currency_code}`. No `business_id`, so the result cannot be used to call shop functions.
  - `rpc_my_commissions(p_before timestamptz default null, p_limit int default 25) returns jsonb`: `{totals: {owed_minor, paid_out_minor, currency_code}, rows: [{shop_name, base_amount_minor, percent, amount_minor, status, created_at, paid_out_at}]}`.
- Produces superadmin RPCs:
  - `rpc_admin_list_commissions(p_account_manager_id uuid default null, p_status text default 'owed', p_before timestamptz default null, p_limit int default 50) returns jsonb`.
  - `rpc_admin_mark_commissions_paid(p_ids uuid[], p_reference text) returns jsonb`: changes only rows in `'owed'`, sets `paid_out_at`, `paid_out_by` and `payout_reference` (1–80 characters, required), returns `{updated}`, and audits `commission.paid_out` once with the ids and total.
  - `rpc_admin_cancel_commission(p_id uuid, p_reason text) returns jsonb`: for a refunded payment; changes only `'owed'` rows; audits.

- [ ] **Step 1: Append the failing tests:**
  - `manager_sees_own_only`: manager A sees their 2 shops and not B's; the shop rows have no `business_id` key.
  - `manager_cannot_read_books`: as a manager, `rpc_get_dashboard_summary(shop_id, …)` and a select on `transactions` for a referred shop give `AZ_FORBIDDEN` or 0 rows.
  - `totals`: owed and paid-out totals match the rows.
  - `mark_paid`: a superadmin marks 2 of 3 as paid with `'MOMO-123'`, giving `updated = 2` and totals that move; marking the same ids again gives `updated = 0`.
  - `cancel`: an owed row becomes cancelled; a paid-out row stays the same.
  - `only_superadmin_pays`: a manager or non-super admin gets `AZ_FORBIDDEN`.

- [ ] **Step 2: Run** the tests. Expected: FAIL.
- [ ] **Step 3: Implement** the RPCs.
- [ ] **Step 4: Run** `npx supabase test db`, regenerate the types and run `npm run type-check`. Expected: PASS.
- [ ] **Step 5: Commit** (owner): `feat(db): account manager figures and commission payouts`

---

### Task 5: Sharing links and the code at set-up

**Files:**
- Create: `src/features/referrals/referral.ts`, `src/features/referrals/__tests__/referral.spec.ts`, `src/features/referrals/JoinView.vue`
- Modify: `src/router/index.ts` (route `/join/:code`, public, name `join`), `src/features/onboarding/CreateBusinessView.vue`, `src/stores/business.ts:124-131`, `src/i18n/{en,fr,tw}.json`, `public/_headers` (`/join/*` gets `X-Robots-Tag: noindex`)

**Interfaces:**
- Produces in `referral.ts`:
  - `normaliseCode(raw: string): string | null`: the same rule as the SQL `normalise_referral_code`.
  - `rememberCode(code: string, now?: Date): void`: stores `{code, savedAt}` under `localStorage['azaria.referral']` inside try/catch. **A code already remembered is not replaced** (the first link wins).
  - `rememberedCode(now?: Date): string | null`: null after 60 days or when nothing is stored.
  - `forgetCode(): void`: called after the shop is created.
  - `REMEMBER_DAYS = 60`.
- Consumes: Task 2 `rpc_create_business_and_owner` arguments and `rpc_check_referral_code`.
- `business.createBusiness(input)` gains `referralCode?: string | null`, `referralSource?: 'code' | 'link'` and `heardFrom?: string | null`, passed as `p_referral_code`, `p_referral_source` and `p_heard_from`.

- [ ] **Step 1: Write the failing unit tests** in `referral.spec.ts`:
  - `normalises`: `' az-k7p2q '` gives `'AZK7P2Q'`; `'!!'` gives `null`.
  - `remembers_and_reads`: `rememberCode('KOFI7')` then `rememberedCode()` gives `'KOFI7'`.
  - `remembered_code_expires`: saved 61 days before `now` gives `null`.
  - `first_link_wins`: remembering `'AAAA'` then `'BBBB'` keeps `'AAAA'`.
  - `storage_blocked`: with `localStorage.setItem` throwing, nothing throws and `rememberedCode()` returns `null`.
- [ ] **Step 2: Run** `npm run test:unit -- referral`. Expected: FAIL.
- [ ] **Step 3: Implement `referral.ts`**, then `JoinView.vue`. `JoinView` normalises `route.params.code`, calls `rememberCode`, and replaces the route with `/signup`, or with `/onboarding` if the person is signed in without a shop, or `/` if they already have one. It shows "Invited to Azaria" while it redirects.
- [ ] **Step 4: Change set-up.** `CreateBusinessView` gets a collapsed "Have a code?" field, prefilled from `rememberedCode()`, and an optional "Who told you about Azaria?" text field (max 120). The rules for what is sent:
  - **`typed_code_wins`:** if the person edits the code field, send that code with source `'code'`.
  - If the code came from the remembered link and was not edited, send source `'link'`.
  - On blur, a non-empty code is checked with `rpc_check_referral_code`. If it is not valid, show "We don't know this code. You can still continue." This message never blocks set-up.
  - After success, call `forgetCode()`.
  - Add a unit test, `typed_code_wins`, for the small pure helper `referralToSend(typed: string | null, remembered: string | null, edited: boolean)` that makes this choice.
- [ ] **Step 5: Run** `npm run test:unit`, `npm run lint`, `npm run type-check`, `npx playwright test onboarding`. Expected: PASS. Existing onboarding has no code, so nothing changes for it.
- [ ] **Step 6: Commit** (owner): `feat: account manager links and the code at shop set-up`

---

### Task 6: The account manager's page

**Files:**
- Create: `src/features/referrals/api.ts`, `src/features/referrals/AccountManagerView.vue`
- Modify: `src/stores/business.ts` (add `accountManager = ref<{code: string; effectivePercent: number; paymentsOn: boolean} | null>(null)`, loaded with `rpc_my_account_manager` next to `rpc_admin_whoami` at `business.ts:92`, and cleared on sign-out), `src/router/index.ts` (`/partner`, `meta.requiresAccountManager`, guarded like `requiresPlatformAdmin` at `index.ts:271`), the profile menu (an "Account manager" entry when the flag is set), `src/i18n/*.json`
- Test: `src/features/referrals/__tests__/AccountManagerView.spec.ts`

**Interfaces:**
- Consumes: `rpc_my_account_manager`, `rpc_my_referred_shops` and `rpc_my_commissions` from Tasks 1 and 4.
- Produces `joinLink(code: string): string` in `api.ts`, which returns `${window.location.origin}/join/${code}`.

What the page shows, top to bottom:
1. **Your code** in large letters, with buttons Copy link, Share on WhatsApp (`https://wa.me/?text=` with the message "Keep your shop's books on your phone with Azaria: <link>") and Copy code.
2. **Your rate:** "You earn 5% of what your shops pay." (the default; a shop with its own rate shows that rate on its row)
3. If payments are off: "Shops do not pay yet, so nothing is earned yet."
4. **Earned:** owed and paid-out totals.
5. **Shops you brought:** name, kind, joined date, Plus until and paid total; "Show more" uses keyset paging.
6. **Recent earnings.**

Money is formatted with `src/utils/money.ts`.

- [ ] **Step 1: Write the failing component test**, mocking `api.ts`:
  - `shows_code_and_link`: the code `KOFI7` and a link ending `/join/KOFI7` are shown.
  - `payments_off_note`: with `paymentsOn: false` the note is shown.
  - `formats_money`: an owed amount of `800` in GHS shows `GHS 8.00`.
- [ ] **Step 2: Run** it. Expected: FAIL.
- [ ] **Step 3: Implement** the view, the store flag, the route guard and the menu entry.
- [ ] **Step 4: Run** `npm run test:unit`, `npm run lint`, `npm run type-check`, and `src/i18n/__tests__/parity.spec.ts`. Expected: PASS.
- [ ] **Step 5: Commit** (owner): `feat: account manager page with code, link, shops and earnings`

---

### Task 7: Superadmin tab in the support console

**Files:**
- Create: `src/features/support/AccountManagersPanel.vue`
- Modify: `src/features/support/api.ts`, `src/features/support/SupportConsoleView.vue` (a new tab "Account managers", shown only when `rpc_admin_whoami` says `is_super`, next to the Admins tab), `src/i18n/*.json`, `docs/ADMIN_GUIDE.md` and `docs/ADMIN_GUIDE.fr.md` (section "Account managers")
- Test: `src/features/support/__tests__/AccountManagersPanel.spec.ts`

**Interfaces:**
- Consumes the superadmin RPCs from Tasks 1, 2 and 4.

The panel has four parts:
1. **Default rate:** a number field and Save (asks first: "Change the rate for every manager without their own rate? Payments already made keep their rate.").
2. **Managers:** a list with code, rate, shops, owed and paid out; Add by email (rate and custom code optional); Edit; Deactivate. Deactivate asks first and reuses `AppSwitch.vue`.
3. **Shops without a manager:** the "who told you" answer shown in bold, with an Assign picker that requires a reason.
4. **To pay:** owed commissions grouped by manager, with tick boxes, "Mark as paid" and a required payment reference (for example the MoMo transaction id).

- [ ] **Step 1: Write the failing component tests**, mocking `api.ts`:
  - `lists_managers_with_effective_rate`: a row with a null rate shows the default.
  - `assign_needs_reason`: Assign is disabled until a reason is typed.
  - `mark_paid_needs_reference`: the button is disabled without a reference, and the call sends the ticked ids.
- [ ] **Step 2: Run** them. Expected: FAIL.
- [ ] **Step 3: Implement** the panel and the tab, and write the admin guide sections (en and fr).
- [ ] **Step 4: Run** `npm run test:unit`, `npm run lint`, `npm run type-check`. Expected: PASS.
- [ ] **Step 5: Commit** (owner): `feat(support): manage account managers, assign shops and record payouts`

---

### Task 8: Browser test, checks and handover

**Files:**
- Create: `e2e/account-manager.spec.ts`
- Modify: `e2e/helpers.ts` (a helper `makeAccountManager(email)` that runs SQL against the **local** database, the same way the test setup already reaches local Supabase; never the cloud), `docs/HANDOFF.md`, `docs/CHANGELOG.md`, `AGENTS.md` checkpoint, `docs/superpowers/plans/2026-11-16-azaria-mvp.md` "Where we are"

How the helper is set up is the owner's call, the same open question as the support-console test noted in `AGENTS.md`. If it is not decided by then, write the spec with `test.skip` and a reason, and say so in the report.

- [ ] **Step 1: Write the e2e spec:**
  - `link_assigns_new_shop`: a manager exists with code `E2EAM1`; a new browser opens `/join/E2EAM1`, signs up and creates a shop without touching the code field; the manager signs in, opens `/partner` and sees the shop's name under "Shops you brought".
  - `heard_from_reaches_admin`: a new shop typed "Ama, 024 555 0101" in "Who told you"; a superadmin sees that text under "Shops without a manager".
  - Phone size (390×844) for the manager page, plus an axe check with the `seriousProblems` helper from `e2e/accessibility.spec.ts`.
- [ ] **Step 2: Run** `npx playwright test`. Expected: all PASS, with the earlier 44 included.
- [ ] **Step 3: Run the full set:** `npx supabase test db`, `npm run test:unit`, `npm run lint`, `npm run type-check`, `npm run build`. Expected: all PASS. Record the counts.
- [ ] **Step 4: Update the docs:** `HANDOFF.md` (why it was built this way: the D1–D11 summary), `CHANGELOG.md`, and the `AGENTS.md` checkpoint (the three migrations are local only and need a dry run and the owner's word before `db push`).
- [ ] **Step 5: Commit** (owner): `test: account manager flow end to end`

---

## Order and what can ship alone

Tasks 1 → 2 → 3 → 4 are the database and must go in order. Task 5 needs Task 2. Task 6 needs Task 4. Task 7 needs Tasks 2 and 4. Tasks 5, 6 and 7 can be built in parallel once the database is done.

Shippable stopping points:
- **After Task 5:** shops are linked from day one, even before anyone can see the figures. This is the most valuable early cut, because shops that sign up before linking exists can only be assigned by hand.
- **After Task 7:** the full feature.

Pushing the migrations to the cloud is a separate step, done with a dry run and the owner's go-ahead.

## What was built (2026-12-05)

Tasks 1 to 8 are built and checked. Where the build differs from the text above, the build wins:

- **One migration**, `20261208000100_account_managers.sql`, and tests `0027_account_managers.test.sql` and `0028_commissions.test.sql`.
- **Shop set-up:** the old function was renamed to `create_business_core` (body untouched, closed to the browser) and a new nine-value `rpc_create_business_and_owner` calls it. Keeping a six-value function beside a nine-value one, as the amendment said, would have made six-value calls ambiguous.
- **One field at set-up**, "Who told you about Azaria? (optional)", instead of a code field plus a question. The text is sent as both code and answer; the database links the shop when it is a live code and keeps it as a hint otherwise. No check on blur.
- **`public_referral_inviter(code)`** replaces `rpc_check_referral_code`. It is open to visitors, because the join page is read before sign-up, and returns `{valid, name}` with a first name only.
- **Settings in one function:** `rpc_admin_save_commission_settings(default_percent, hold_days, min_payout_minor)` instead of `rpc_admin_set_default_commission`.
- **Manager's shops:** `rpc_my_referred_shops(p_limit)` returns up to 200 shops sorted by need, with `state` and `plus_days_left`, not a keyset page. `rpc_my_commissions` also returns totals per currency and the last six months.
- **Payouts:** `rpc_admin_list_payouts()` groups what is past its hold by manager; the console pays a whole group with one transaction number. `rpc_admin_list_commissions` was not needed.
- **Shop panel:** `rpc_admin_shop_referral(business_id)` feeds an Account manager block where a superadmin assigns, moves, unlinks and sets a shop's rate.
- **Not built:** `earning_months`, the QR code, the PDF statement, an account manager column in the shops table. The browser test is local only and skipped in CI.

## Added later on 2026-12-05

- **QR code.** `src/features/referrals/qr.ts` (library `qrcode-generator`, drawn on the phone as an SVG; **Save the picture** makes a PNG with the link under it).
- **PDF statement.** `src/features/referrals/statementPdf.ts`: totals, month by month, and up to 500 earnings, read again at the moment of download. Amounts carry the currency code because the PDF font has no cedi sign.
- Still not built: a limit on earning months.
