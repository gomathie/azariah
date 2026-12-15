# Azaria — Architecture Decision Records

Compact ADRs for the decisions that shape the codebase. Each one answers: what we chose, why, and what it rules out. Spec: `Azaria_Master_Development_Prompt.md`.

## ADR-001 Money is stored as `bigint` minor units

- Every monetary column is `amount_minor bigint` (e.g. GHS 12.50 = 1250). The business row carries `currency_code char(3)` and `minor_unit smallint` (2 for GHS, 0 for XOF).
- Formatting to a display string happens only in the UI through `formatMoney(minor, currency)`; parsing from user input goes through `parseMoney(text, minorUnit)`.
- Ruled out: `numeric`/float arithmetic in the client; multi-currency rows in MVP (one base currency per business, enforced by check).

## ADR-002 All financial mutations go through PostgreSQL RPC functions

- Functions live in `public` with an `rpc_` prefix (`rpc_create_sale`, `rpc_record_collection`, …), are `SECURITY DEFINER`, pin `search_path = public, pg_temp`, and start by calling `assert_member(business_id, allowed_roles)`.
- `EXECUTE` is revoked from `public`/`anon` and granted only to `authenticated`.
- Every mutation takes `p_client_operation_id uuid`. The function inserts into `sync_operations (business_id, client_operation_id)` first; on unique violation it returns the stored result instead of re-posting. This is the idempotency guarantee for offline replays.
- Ruled out: multi-step browser writes for one business event; a generic update endpoint.

## ADR-003 Event + movement model, balances derived, never stored

- `transactions` is the source business event (kind, business_date, amounts, status, reversal link).
- `money_movements` holds one signed `amount_minor` row per account touched. Account balance = `sum(amount_minor)` over that account (view `v_account_balances`).
- `receivables` is one row per credit sale; `credit_allocations` records each collection applied. Outstanding = `receivable.amount_minor - sum(allocations)`.
- Transaction kinds: `sale`, `collection`, `expense`, `stock_purchase`, `transfer`, `owner_contribution`, `owner_withdrawal`, `opening_balance`, `reversal`.
- A reversal creates a new `reversal` transaction with mirrored movements and marks the original `status = 'reversed'`; nothing is deleted.
- Ruled out: stored running balances in MVP (reconsider with reconciliation tests if dashboards get slow).

## ADR-004 Tenant isolation: RLS on every table, explicit grants, membership helper

- `supabase/config.toml` sets `auto_expose_new_tables = false`; every exposed table gets explicit `GRANT`s.
- Helper `is_member(p_business_id uuid, p_roles business_role[] default null) returns boolean` is `STABLE SECURITY DEFINER` and reads `business_memberships` for `auth.uid()` with `status = 'active'`.
- Select policies: `is_member(business_id)`. Insert/update/delete policies on financial tables: none for `authenticated` (writes only via RPC). Settings tables (categories, contacts, money_accounts) allow owner/manager writes directly with `with check (is_member(business_id, '{owner,manager}'))`.
- Views use `security_invoker = true`.
- Ruled out: trusting the client's selected `business_id`; policies that call non-pinned functions.

## ADR-005 Business-local date is stored on the row

- `transactions.business_date date` is computed server-side inside the RPC as `(p_occurred_at at time zone business.timezone)::date` and indexed with `(business_id, business_date)`.
- Reports and daily totals group by `business_date`; `occurred_at timestamptz` keeps the exact instant.

## ADR-006 Offline queue in Dexie, foreground sync only

- Dexie DB `azaria` with table `pending_operations {id (client_operation_id), business_id, kind, payload, created_at, status, attempts, last_error}` and `cache_*` tables for read-model snapshots.
- Supported offline kinds for MVP: `sale`, `expense`. Others are online-only and the UI says so when offline.
- Sync runs on app open, on `online` event, and on a manual button, in insertion order, with exponential backoff per operation. A record is removed only after the RPC returns success or a "duplicate" result.
- Ruled out: Background Sync API as the primary mechanism (unreliable on mobile browsers).

## ADR-007 Stack versions (locked by `package-lock.json`)

Scaffolded with `create-vue` so the Vite/Vue/Vitest/Playwright versions are mutually compatible. Added: Tailwind CSS 4 via `@tailwindcss/vite`, Vue I18n, Dexie, `@supabase/supabase-js`, Zod, `vite-plugin-pwa`, `@vueuse/core`. The Supabase CLI runs through `npx supabase` (devDependency), with Docker for the local stack.

## ADR-008 Environments and hosting

- Local: Supabase CLI + Docker, `supabase/migrations` applied by `supabase db reset` (local only).
- Staging and production: two separate Supabase cloud projects; frontend is a static Vite build on Cloudflare Pages or equivalent.
- Ruled out: any shared infrastructure with DEKA ERP; service-role keys in the browser.

## ADR-009 Platform support access is consent-based and read-only

**Replaced in part by ADR-011 on 2026-11-23.** Consent and read-only no longer hold. The audit trail, the directory and the rule that nobody signs in as another person still do.

- A platform admin (the Azaria support team) is a row in `platform_admins`, added only with SQL by whoever holds the database. No API creates one.
- Without the owner's consent an admin sees a directory only: shop name, country, currency, status, owner email, member count, last entry date. No sales, balances, customers or entries.
- An owner grants access for 1 hour to 7 days with `rpc_grant_support_access` and can revoke it at any time. One live grant per shop.
- While a grant is live the admin can read that one shop. `is_member(business_id)` returns true for them only when no role is requested, which is how every read policy and read function calls it. Every write names its roles, so support access cannot satisfy a write.
- An admin can suspend or reactivate a shop with a reason. A suspended shop is closed to its members.
- Every grant, revoke, look, search and status change is written to `audit_events` and shown to the owner.
- Why: spec principle 5 says administrators do not automatically get access to an entrepreneur's finances, and §6.1 says platform support does not bypass business-level privacy. Support still has to be possible when something breaks.
- Ruled out: a role that reads every shop; support writes of any kind; a service-role key in a support tool; impersonating the owner.
- Rule for later work: a new function that only reads may call `is_member(p_business_id)` or `assert_member(p_business_id)` without roles. A function or policy that writes must name roles. `supabase/tests/0016_support_access.test.sql` fails if a write opens to support.

## ADR-010 Azaria Plus is prepaid time, paid through Paystack, and never granted by the browser

- A shop buys 1, 3 or 12 months of Azaria Plus. `business_entitlements.plus_until` holds the date. Plus is on while that date plus 7 days of grace is in the future. No "is paid" flag is stored.
- One switch, `billing_settings.payments_on`, covers every shop and starts off. While it is off nobody can start a trial or a payment and every shop counts as having Plus. Only a platform admin can change it or a plan's price, through `rpc_admin_set_payments_on` and `rpc_admin_update_billing_product`; both are audited. Why: the owner wants shops to use Azaria free at first and to start charging everyone on a day of his choosing.
- Why prepaid and not a subscription: in Ghana, Paystack cannot charge Mobile Money again without the customer approving each payment, and most shops pay by Mobile Money.
- The browser can open a payment (`rpc_billing_start_payment`, owner only) but cannot mark one paid. Only `billing_apply_payment` does that, and only the service role may call it, from the Edge Functions `paystack-webhook` and `billing-verify`, after Paystack's verify call confirms the amount and currency.
- The price and any discount are worked out in the database from `billing_products` and `discount_codes`. Nothing about the amount is read from the request.
- A payment counts once: `billing_payments.reference` is unique and a paid row is never applied again.
- The browser goes to Paystack's hosted page by redirect. No Paystack script or frame is loaded, so the Content Security Policy is unchanged.
- Discount codes are made by a platform admin: a percentage off, valid for a number of days or for ever, with an optional limit on how many payments may use it. A 100% code turns Plus on with no payment. Codes cannot be listed through the API; a wrong, ended, used-up or switched-off code all give the same answer.
- Making a discount code is a write by a platform admin. It does not touch any shop's books, so ADR-009 still holds: support cannot write to a shop, cannot start a trial or a payment for one, and cannot read a shop's payments.
- Plus features are aids, not locks. No bookkeeping action is refused because a shop has not paid.
- The Paystack secret key lives only in Edge Function secrets.
- Ruled out: Paystack's pop-up script; trusting the return address or the webhook body without the verify call; a boolean entitlement; letting support grant Plus by hand.
- **Amended 2026-12-05 by the owner: the team can switch Plus for one shop.** A platform admin who holds the right `plus` (given by a superadmin, ADR-011) can set a shop to **on** (it has Plus whatever it paid: a gift, a demo, a shop being helped), **off** (it has no Plus whatever it paid, even while payments are off for everyone: abuse, a refund), or back to the usual rule. On and off need a reason; every change is audited (`billing.shop_plus_set`). `has_plus` and `rpc_billing_status` read the switch first (`business_plus_switches`). What has not changed: a shop's own browser can never give itself Plus, a payment still becomes paid only in `billing_apply_payment`, and the switch records no payment and earns no account manager a share.

- **Amended 2026-12-14 by the owner: new shops start on the free plan.** While payments are off, only the shops that existed on 2026-12-14 (listed in `business_free_plus`) and a shop the team set not to pay (its own payments switch off) count as having Plus. A shop made later has Plus only when it pays once payments are on, or when the team switches Plus on for it. A shop on the free plan while payments are off sees nothing about Plus: no Plus group in Settings, no easy mode or read-aloud switch, no customer-link panel, no "hide the footer" switch, no speaker screen in the tour, and the one-shop note says to ask the team. The free plan keeps the shop's logo and colour on invoices and receipts (ADR-016). When payments are switched on for everyone, a listed shop needs to pay like any other.
- **Amended again on 2026-12-14 by the owner: Plus off for current shops too.** Every shop on the kept-Plus list lost it except the ones the team had switched Plus on for (migration `20261221000100`; on the cloud that left Trace365 and HiTrace Solutions). Books, logos and records are untouched. A free-plan shop's Settings now shows the Azaria Plus group with one line, "Speak to your Azaria account manager to turn on Azaria Plus for you.", and ten short lines on what Plus does; there is still nothing to buy or tap there while payments are off.
- **Amended 2026-12-14 by the owner: the paid plan is called Azaria Premium.** Owner's words: "let rename Plus to Premuim". Every word a person sees (screens in English, French and Twi, guides, About, emails, the Admin console) says **Premium** / **Azaria Premium**. Internal names stay as they are (`has_plus`, `shop_has_plus`, `plus_until`, the right `plus`, `/settings/plus`, i18n keys), so no migration and no address changes; older entries in this file keep the word Plus and mean the same plan.

## ADR-011 The support team opens any shop, with rights set by a superadmin

- Decided by the owner on 2026-11-23, replacing the consent and read-only rules of ADR-009. The spec's principle 5 and §6.1 say otherwise; the owner's decision stands and the app tells traders so on the Privacy screen.
- Admins hold rights in `platform_admins.rights`: `view_shops`, `edit_shops`, `suspend_shops`, `billing`. A superadmin (`is_super`) holds all of them and is the only one who adds, changes or removes admins. A superadmin cannot change their own entry, so one always remains. The first superadmins are the admins that existed before this change.
- To read or write a shop an admin first opens it with `rpc_admin_open_business(p_business_id, p_edit)`. That writes a `support_sessions` row for two hours and an audit event against the admin. `is_member` then passes reads for that admin and, when the shop was opened for changes and the admin holds `edit_shops`, also every check that names roles.
- Rights are read live inside `has_support_access` and `has_support_edit`, so taking a right away works at once.
- Nobody signs in as someone else. What an admin writes carries the admin's user id in `created_by` and in the audit trail. No service-role key is used in the browser.
- Admins also see every created account (`rpc_admin_list_accounts`): email, sign-up date, last sign-in, shops and roles. No password data.
- Payments can be set per shop (`business_payment_switches`) as well as for everyone.
- Why: the owner will employ a support team to serve shops and wants them able to fix a shop's records directly, with himself deciding who may do what.
- Cost accepted: one stolen admin password with `edit_shops` exposes and can alter every shop. Two-step sign-in for admins should come before the team grows.
- Rule for later work: a new admin function names the right it needs with `assert_platform_admin('<right>')`, or `assert_super_admin()`. A new table that holds rights is closed to the API. `supabase/tests/0016_support_access.test.sql` pins who can do what.
- **Amended 2026-12-06 by the owner: a superadmin can delete an account** ("we should be able to delete accounts as superadmins"). Superadmin only, with the email typed again and a reason, audited. It never deletes a shop's books and never leaves a shop without an owner: an account that owns a shop, has anything in a shop's books, is an account manager or is on the team is refused.
- **Amended 2026-12-12 by the owner: a superadmin can delete a shop** ("admins should be able to delete shops"). Superadmin only, with the shop name typed again and a reason, audited as `shop.deleted` with no shop id so the trail stays after the shop is gone. The books, memberships and paper photos go with the shop. The people keep their accounts. A repeated `p_client_operation_id` returns the first answer.
- **Amended 2026-12-12 by the owner: an admin can change a shop's kind** ("admin should also be able to change business type for a shop"). An admin with the right `edit_shops`, for a shop they may see, sets one of the five set-up kinds and gives a reason. Only the kind on the shop changes; starter categories and saved entries stay. Audited as `shop.type_changed`. A repeated `p_client_operation_id` returns the first answer.

- **Amended 2026-12-13 (owner's word: "allow admin to select multiple stores to delete, and trigger duplicate shops for admins to see").** A superadmin may delete up to 50 shops in one action (`rpc_admin_delete_shops`), confirming with the number of shops and a reason; each shop goes through `rpc_admin_delete_shop` and has its own audit row; one operation id covers the batch. `rpc_admin_duplicate_shops` lists shops with the same owner and the same name (case and spaces ignored) for any admin who sees the whole platform. A shop whose stored name has spaces at either end can now be deleted (the name check compares both names cleaned the same way).

## ADR-012 Loans are money owed, not sales or spending

- Decided on 2026-12-05 after shop feedback: there was no way to record a loan, so shops booked it as a sale or as owner money, and booked each payment back as an expense.
- Two kinds of entry, `loan_received` and `loan_repayment`, move money without counting as a sale or as spending. `loans` holds who lent and how much; `loan_repayments` ties each payment to its loan. What is still owed comes from `v_loan_balances` (ADR-003), never from a stored balance.
- Interest and charges are a real cost. The person says how much of a payment was interest; that part is saved as an ordinary `expense` in the category "Loan interest", so every report counts it with no change to the report functions. The rest reduces the loan.
- A loan taken before the shop used Azaria is recorded with no money account: the loan exists, no balance changes.
- Owner and manager only, as for undoing an entry. A payment may not take off more than is owed (`AZ_EXCEEDS_LOAN`). A loan with payments cannot be undone until its payments are (`AZ_LOAN_HAS_REPAYMENTS`); the check is a trigger on `transactions`, so `rpc_reverse_transaction` is unchanged.
- Ruled out: a generic "other money in" entry (nothing would show what is left to pay); storing an outstanding amount on the loan; interest as a separate kind of entry (reports would each need to learn it).
- Not covered: money the shop lends to others, due dates and reminders.

## ADR-013 Account managers earn a share of what their shops pay, and are not admins

- Decided on 2026-12-05 from the owner's requests of 2026-12-01 and 2026-12-05: people who bring shops to Azaria are paid a share of each Azaria Plus payment those shops make.
- **Not admins.** Account managers live in `account_managers`, outside `platform_admins`. They cannot open a shop or read its books. They see their code, their rate, and for each shop they brought: its name and kind, whether it is in use (from the day of the last entry only), until when it has Plus, and what they earned from it. No shop id leaves the database for them.
- **The rate.** The shop's own rate if a superadmin set one, else the manager's rate, else the default: 5%. Rates are between 0 and 50 with two decimals. The rate is copied onto each share when the payment is made, so a later change never rewrites money already owed.
- **What earns.** Every paid Plus payment from a linked shop, for as long as the shop stays linked and the manager is active. The share is counted on what the shop actually paid, after any discount, rounded down to whole minor units. A free trial, a 100% code, a shop with no manager and a manager who was turned off earn nothing. Sign-ups alone earn nothing, which removes the reason to register fake shops.
- **Where it is written.** One line added to `billing_mark_paid`, the only place a payment becomes paid (ADR-010). `commissions.payment_id` is unique, so a payment reported twice makes one share.
- **Linking a shop.** At set-up, from the code of a link the person opened (kept on the phone for 60 days; the first link wins) or from what they type under "Who told you about Azaria?". Text that is not a live code is kept as a hint, never an error. Afterwards only a superadmin can assign, move or unlink a shop, with a reason, audited, for future payments only. A manager earns nothing from a shop they belong to.
- **Paying managers.** By hand (Mobile Money or bank), outside Azaria. A share can be paid 14 days after the payment (`hold_days`), so a refund inside that time never needs money back; a superadmin records the payout with the transaction number, or cancels a share for a refunded payment. Payouts below GHS 50.00 (`min_payout_minor`) are marked, not blocked.
- **Who manages this.** Superadmin only: managers, rates, the rules, assignments and payouts (ADR-011: rights and money are set by a superadmin).
- **Shop set-up is unchanged inside.** The function that makes a shop was renamed to `create_business_core` and closed to the browser; a new `rpc_create_business_and_owner` with three optional values calls it. A phone still running the older site sends six values and lands on the same function.
- Ruled out: making account managers platform admins (the admin lists admit any admin); paying on list price or on sign-up; automatic payouts through Paystack; tiers and bonuses; letting a shop owner or a manager change the link.
- **A limit on earning months (added 2026-12-05).** `account_manager_settings.earning_months` is empty by default, which means no limit, as before. When a superadmin sets it (1 to 120), a shop's payments earn its manager a share only until that many months after the day the shop became theirs (`shop_referrals.assigned_at`). It is one number for everyone and it covers every shop, including shops linked before it was set: a rule that differs by link date would be hard to explain to a manager, and no share had been earned on the live site when this was built. A payment after the last day earns nothing; shares already earned are never touched. Moving a shop to another manager starts the count again for the new manager. The manager's page states the rule and the last earning day of each shop.
- The QR code of the link and the PDF statement were added on 2026-12-05.
- **Amended 2026-12-05 by the owner: an account manager can be given admin rights.** Being an account manager still gives no admin power by itself. A superadmin may add the same person to the support team with chosen rights (for example `view_shops` and `plus`), exactly as for anyone else (ADR-011). The two roles sit in two tables and are given and taken away separately.
- **Amended again on 2026-12-05 by the owner: "managers see only shops under them or tagged to them".** An admin who is also an account manager, and is not a superadmin, is limited to the shops whose referral names them (`admin_own_shops_only`, `admin_sees_shop`; migration `20261212000100`). The shop lists hold only those shops; opening a shop and every per-shop switch refuse any other; a shop moved to someone else closes to them at once, open session or not. The dashboard and the accounts list cover the whole platform, so they are refused. The rule follows from the two roles and has no switch of its own: to give a person the whole platform, do not make them an account manager, or make them a superadmin.

## ADR-014 Money a customer pays ahead is a deposit, kept apart from sales and debts

- Decided on 2026-12-05 from the owner's request "deposits paid ahead". Until now a payment above what a customer owed was refused, and the extra could not be recorded at all.
- **What a deposit is.** Money a customer hands over before they owe anything. It is cash the shop holds, so it raises the account balance and counts in "Money received"; it is not a sale, so sales do not move until the customer actually buys.
- **Derived, like every balance (ADR-003).** `customer_deposits` holds one row per deposit entry and `deposit_uses` one row each time part of a deposit pays a debt. What a customer has paid ahead is worked out in `v_customer_deposits` from entries that still stand. Nothing is stored as a running total.
- **A deposit and a debt do not sit side by side.** `rpc_record_deposit` refuses while the customer owes (`AZ_PAY_DEBT_FIRST`); the payment screen pays the debt first and keeps only the extra. When a customer with a deposit buys on credit, a trigger on `receivables` pays the new debt from the deposit at once, oldest deposit first, and writes a "Paid from deposit" entry (`deposit_used`) that moves no money, because the cash arrived with the deposit. The trigger is why a sale sent later from a phone that was offline behaves the same way as one saved online.
- **The one case where both exist** is after an entry is undone (a payment taken back while a deposit stands). The customer's page then offers "Use the deposit to pay what they owe" (`rpc_use_deposit`).
- **Undo in order.** A deposit that has been used, and a sale that a deposit paid for, cannot be undone first (`AZ_DEPOSIT_USED`); the "Paid from deposit" entry is undone first, which puts both the debt and the deposit back.
- **A fix that came with it.** Undoing a payment used to return the money but leave the debt marked paid. `rpc_reverse_transaction` now takes back what the undone entry paid and reopens the debt. This changes the result of undoing a payment for every shop, in the direction the books always intended.
- **Mutations through functions only (ADR-002), RLS and explicit grants (ADR-004).** Members read the two tables and the view; only the functions write. Staff may record a deposit, as they may record a payment. A shop a support admin opened to look takes no deposit.
- Ruled out: saving the extra as a negative debt (it would hide a liability inside "Customer debts"); a separate "customer wallet" screen; applying a deposit to a sale paid in cash; refunds of a deposit as their own entry (undo the deposit, or record the money going out as an expense).
- Not built: a receipt for a deposit, deposits in "Download all my data", and recording a deposit while offline (payments are also online only).

## ADR-015 Early features are switched on for one shop at a time by the team

- Decided on 2026-12-05 by the agent while the owner was away, from the owner's words: "build 1-8 and hide for now. we will activate for some business only". The owner should confirm or change it.
- **What an early feature is.** A tool that is built and tested but shown to chosen shops only. There are nine: `collect` (Get your money back), `branding` (Your name on your receipts), `oversight` (Your shop's day), `weekly_summary` (Your week in words), `stock` (Stock), `loan_record` (Record for a lender), `branches` (All your shops), `tax` (Tax helper) and `paper` (Scan a paper).
- **Two conditions.** A shop has an early feature when the team has switched it on for that shop (`business_features`) and the shop has Azaria Plus (`has_plus`, ADR-010). The switch alone never gives a paid feature for free, and Plus alone never shows an unfinished one. While payments are off every shop has Plus, so today the switch alone decides.
- **The database decides.** Every function of a tool begins with `assert_feature`, which raises `AZ_FEATURE_OFF`. The app hides the tool, its route and its links, but hiding is for tidiness only.
- **Who switches.** An admin with the right `plus`, for a shop they may see (ADR-011, ADR-013), through `rpc_admin_set_business_feature`. Each change is audited as `feature.set`. No reason is asked: the switch gives nothing of money value by itself.
- **Public pages follow the switch only.** What a customer owes (`/c/<code>`) and a statement for a lender (`/s/<code>`) keep working if the shop's Plus lapses, like customer links to a receipt, and stop when the team switches the feature off or the shop stops the link.
- **Choices inside the tools, each made for the simplest thing that is honest:**
  - Reminders are sent by the person from their own WhatsApp. Azaria sends no message itself, so there is no sender to pay for and no message a shop did not mean to send.
  - A logo is kept as a small picture inside the database row (PNG or JPEG, shrunk on the phone). No file storage is used.
  - Staff count the money without being shown what the book expects; the owner and manager see both figures.
  - Stock is kept with its own buttons. (Amended 2026-12-06, owner's word "make stock move with a sale": a sale may also name the items sold, in an optional, closed section of the sale form that only a shop with the Stock tool sees. The items leave the shelf in the same step as the sale is saved, and undoing the sale puts them back. A sale is never refused because of stock: if the book holds fewer than were sold, the shelf stops at zero, and the owner corrects it with Count. Items carry no price; the amount of the sale is still typed.)
  - A lender's link shows the figures as they were on the day it was made, kept in the row. The shop cannot change them, and a new link stops the old one.
  - Figures of several shops are shown side by side and never added together: shops may differ in currency and the sum would mean little.
  - The tax helper holds no tax rate. The owner types the rate they were given; the screen says it is an estimate and that Azaria files nothing.
  - **Scan a paper (`paper`, amended 2026-12-11, 2026-12-12).** A shop may attach a private photo to a sale or expense, or scan a photo into a draft. On the phone, Azaria prepares the photo (larger side, grey, contrast) and reads print with the phone’s own detector when it has one, then with `tesseract.js` (English and French; several page layouts). Unless the phone already found one amount together with sale or spending words, the signed-in browser may send the same JPEG/PNG to Edge Function `paper-read`, which calls Google Cloud Vision `DOCUMENT_TEXT_DETECTION`. The Vision key lives only as the function secret `GOOGLE_VISION_API_KEY`; if it is missing, cloud reading stays off and the shop types the figures. The function checks the caller’s JWT, membership via `rpc_my_features`, and that `paper` is on. No service-role key in the client. OCR never posts money: the person always reviews amounts and taps Save, which uses the existing sale and spend RPCs (ADR-002). Photos live in the private Storage bucket `papers` under `{business_id}/{attachment_id}.jpg|png`; metadata is in `attachments` and is written only through `rpc_create_attachment` / `rpc_link_attachment` (JPEG/PNG, max 5 MB after the client shrinks). Attach and scan need a connection in this build. Reversing an entry does not delete the Storage object (evidence stays readable by members). Branding logos stay as small data URLs in the database; paper photos are larger and many, so they use Storage. Owner decision 2026-12-12: “BUILD BOTH” (stronger on-phone reading, and cloud reading for handwriting).
- **Never "Sales − Spending = Profit".** The week in words and the lender's statement give each figure in its own sentence or column and work out no difference.
- Ruled out: one switch for all nine (the owner wants to choose per shop); a per-feature price; a self-service "try this" button for shops; automatic WhatsApp or SMS sending; a built-in tax rate; making `paper` a normal Plus benefit without the team switch; cloud or paid vision APIs; automatic WhatsApp of scanned papers.
- Not built: prices on stock items, a PDF of the lender's statement, staff-level limits on spending, Twi checked by a speaker, offline attach/scan queue, multi-page daybook batch import.

- **Amended 2026-12-13 (owner's word: "when a shop has plus ... it should automatically reflect ... no need to go to plus before using plus feature"; option chosen: everything on for Plus).** `has_feature` is now `has_plus` alone, so every Plus shop has every tool, shown in a row on Home; reading aloud is on with Plus until a person switches it off. Exceptions: `pharmacy` is on by itself only for a shop of kind `pharmacy`, and the one-shop rule (ADR-017) still reads the team's explicit `branches` switch. While payments are off every shop has Plus, so every shop has the tools; switching Plus off for one shop removes them. Migration `20261219000100_plus_tools_automatic.sql`.
- **Confirmed and amended 2026-12-14 by the owner (questions answered).** Staff still count the cash without seeing what the book expects. The tax helper keeps no built-in rate; the owner types it. **Reminders by SMS:** WhatsApp from the person's own phone stays, and a Premium shop may also send a reminder by SMS. The person taps Send for each message; Azaria never sends one on a schedule or by itself. Each Premium shop gets 50 SMS a month; when they are used up the screen offers WhatsApp until the next month. Messages go through mNotify, and through Arkesel if mNotify fails; one sender name is registered with both, and both API keys stay in Edge Function secrets. The send is idempotent (rule 10): one tap, one operation id, at most one message and one count against the allowance. Not built yet. (The sentence above "While payments are off every shop has Plus" is no longer true since ADR-010's 2026-12-14 amendments.)

## ADR-016 Shop logos are Basic; Pharmacy template and gated batch/expiry management

- **Basic receipt logo & colour (owner's 2026-12-06 change).** Every shop owner or manager can upload a small PNG/JPEG logo and pick a receipt colour under **Shop details** without needing Azaria Plus or an admin feature switch (`rpc_get_branding`, `rpc_save_branding`, `document_branding`). Hiding the `"Made with Azaria"` footer (`hide_footer`) stays gated behind `has_plus`.
- **Amended 2026-12-14 (owner: "only plus member can hide the made with azariabooks.com").** The rule stands and is now kept on customer links too: invoices, receipts and links ask `shop_has_plus` (the Plus rule without the reader's membership, closed to the API), so a customer opening a Plus shop's link sees the line hidden, and when Plus ends the line comes back everywhere without anyone changing the setting. Migration `20261223000100_footer_choice_on_links.sql`, test `0049_footer_needs_plus`.
- **Confirmed 2026-12-14 by the owner:** the pharmacy tools (batches, expiry, pack-to-unit receiving, expired write-offs) stay for a pharmacy shop with Premium only; the free plan keeps the pharmacy kind and its starting categories.
- **Pharmacy business type (`pharmacy`).** Selecting **Pharmacy / chemist** at set-up seeds pharmacy categories (`Prescriptions`, `Over-the-counter (OTC)`, `Supplements and vitamins`, `Medical supplies`, `Cold chain and storage`, `Licensing and regulatory`, `Medicines and pharmaceuticals`) directly inside `create_business_core`.
- **Gated pharmacy management (`pharmacy` early feature, ADR-015).** Deeper pharmacy workflows (batch & expiry tracking in `stock_batches`, pack-to-unit receiving, generic-name search, FEFO auto-deduction in `rpc_create_sale_with_items`, expired write-offs via `kind = 'expired'`, and optional `prescription_ref` on sales) stay gated by `has_feature(p_business_id, 'pharmacy')`.
- **Core bookkeeping untouched.** Balances on batches and shelf items remain derived from `stock_movements` (ADR-003). A sale is never blocked by batch/stock counts, and reversing a sale restores exact batches. Clinical medical records, EMR charts, and per-item selling prices are ruled out to stay focused on small-business bookkeeping.

## ADR-017 One shop per account unless Plus or the team allows more

- **Decision (owner, 2026-12-13):** "when someone creates an account they should be able to create only one shop. They can create an additional shop or branch only when they are on subscribed Plus, or it has been turned on for them by an admin."
- **Rule:** `create_business_core` refuses a new shop with `AZ_SHOP_LIMIT` when the person already owns an active shop, unless one of their owned shops has a running paid Plus period (`plus_until + billing_grace()`), the team Plus switch on (`plus_switch`), or the early feature `branches` on. `may_add_shop` is closed to API roles; the app asks `rpc_shop_allowance()`.
- **Payments-off Plus does not count.** While payments are off every shop has Plus (ADR-010); counting that would make the rule empty.
- **Existing shops are untouched.** People who own two or more shops today keep them; they only cannot add another without the allowance.
- **Replays are safe:** the check sits after the operation-id replay, so repeating the first shop's request returns that shop.

## ADR-018 Sale lines: a price on every item, for every shop

- **Decision (owner, 2026-12-14):** of two mock-ups for listing what was sold, the owner chose "Items B: price on every line" and said "every shop", then approved the design (`docs/superpowers/specs/2026-12-14-sale-lines-design.md`) with "yes approved, build it".
- **What a line is:** a name (1 to 80 characters), how many (above 0, at most 1,000,000, two decimals at most) and the price of one (minor units, ADR-001). At most 50 lines. The line amount is `round(quantity x price)`, half away from zero, worked out in the database and stored in `sale_lines`; the app shows the same figure (`lineMinor` in `src/features/sales/lines.ts`).
- **The lines are the amount.** `rpc_create_sale_with_items` takes `p_lines` and refuses lines that do not add up to the sale amount (`AZ_LINES_TOTAL`). On screen, while there is a line the amount field gives way to the total; removing the last line gives back an empty amount field. With no description typed, the item names become the description, so the daybook and reports read as before.
- **Written once (rule 10).** Lines are written only inside `rpc_create_sale_with_items`, after the sale, and only when the sale has none yet, so a retried or offline-replayed save stores them once. `sale_lines` has RLS on and no API grants; invoices and receipts read them through `document_payload` (`'lines'`), for the shop and for a customer link.
- **For every shop.** Typed lines need no Plus. A shop with the Stock tool can also pick an item from its stock; the item's selling price (`stock_items.price_minor`, set with `rpc_set_stock_price` by an owner or manager) fills in, and the line takes the quantity off the shelf like `p_items` (amends ADR-015 "Items carry no price" and "Not built: prices on stock items", and the line of ADR-016 that ruled out per-item selling prices). A line from another shop's item, or from a shop without Stock, is saved without a link and moves nothing.
- **Documents.** The phone slip lists each item with "2 x price" under the name and the line amount on the right, then Total; the PDF has columns Item, Qty, Price, Amount, wraps long names in their column and carries on to a new page with a slim band, the totals and the footer on every page. WhatsApp text lists the lines.
- **Changing a saved sale (owner, 2026-12-14: "any change, total too", then "yes approved, build it"; design `docs/superpowers/specs/2026-12-14-change-sale-design.md`):** the owner or a manager opens **Change this sale** on a sale's page; the full form opens filled in, and **Save changes** calls `rpc_correct_sale`, which undoes the old sale exactly like an undo (reason "Changed", its invoices and receipts cancelled, stock put back) and records the corrected one, in one database transaction (ADR-003: nothing is deleted). Refused while a later payment or deposit is applied to the sale (`AZ_SALE_HAS_PAYMENTS`); never queued offline.
- **Not built:** lines on expenses or from Scan a paper, discounts and tax lines. Old sales are unchanged and show no lines.
- **Owner's word 2026-12-14 on what comes next:** all four parts left out are wanted, in this order: discounts first, then lines in easy mode, editing lines after saving, and lines on spending. Each gets its own design before it is built.
- **Discounts (owner, 2026-12-14: "yes approved, build it should be under premuim"; design `docs/superpowers/specs/2026-12-14-discounts-design.md`):** one discount on the whole sale, as money off or a percent, with or without items, on the sale, invoice and paid-now receipt forms. Premium only: `rpc_create_sale_with_items` refuses a discount from a shop without Premium (`AZ_PLUS_REQUIRED`); discounts already given stay on documents and in Reports if Premium ends. The sale amount is what the customer pays; the subtotal, the discount and a percent are kept in `sale_discounts` (RLS on, no API grants), written once with the sale. A percent must give the same money figure in the app and the database (`round(subtotal x percent / 100)`), otherwise `AZ_DISCOUNT`; the discount must be above 0 and below the subtotal. Items must add up to amount plus discount. Documents show Subtotal, Discount (with the percent) and Total; Reports show one line **Discounts given** under Sales.
- **Lines in easy mode (owner, 2026-12-14: "Stock, plus Other item", then "yes approved, build it"; design `docs/superpowers/specs/2026-12-14-easy-mode-lines-design.md`):** the easy sale lists items by tapping + beside stock items (`EasySaleLines.vue`, replacing `SaleItems.vue`); the stock price fills in and the amount becomes the total, typed by nobody. An item with no price asks for the price of one on the number pad, for that sale only (setting prices stays in Stock, owner or manager). **Other item** takes a typed name and a price from the pad and moves no stock. The lines are the same `p_lines` as the full form, so easy mode no longer sends `p_items`; switching to the full form keeps them. No database change.
