# Handoff log

## 2026-12-29 — Board game removed completely

- Removed the board game from the Games menu and route and deleted its game view. Tic-Tac-Toe and Block Drop stay available.
- Removed its copy from English, French and Twi and updated both user guides.
- Removed its key from the product usage client and migration allow-list. The metrics migration had not been applied, so it has no historical counts to preserve. No database change.

## 2026-12-29 — Admin product usage metrics

- **Built locally:** allow-listed feature visit and game-start counters, stored as daily per-shop aggregates, and a global Admin Overview summary with the top feature, top game, active shops, and ranked totals for the last 30 days.
- **Privacy and access:** no actor id, raw event, shop name, customer, or transaction is retained in the metric. Table direct grants are revoked. Only an unrestricted platform admin can read the summary; shop-limited account managers are rejected. Offline visits are not counted. Rows older than 180 days are pruned during later writes.
- **Migration:** `supabase/migrations/20270102001400_product_usage_metrics.sql`. Local code only; no database changes were made. Counts begin once migration and app code are installed.
- **Validation:** type-check and production build passed. Build reported the existing `INEFFECTIVE_DYNAMIC_IMPORT` warning for `src/features/reports/build.ts`. No tests or local Supabase commands have been run for this change.

## 2026-12-27 — Customer names on invoices and receipts

- **Why:** the owner asked for customer names to appear on receipts and invoices.
- **How:** document cards and PDFs already render the saved customer name. Invoice and new-sale receipt creation now pass the selected customer into the document RPC. Receipt creation from a daybook entry passes its linked customer too. The database validates the customer belongs to the shop and snapshots the name on the document; an already issued nameless paper can gain the name when reissued from an entry linked to a customer.
- **Benefit:** the paper identifies its customer on screen and in its PDF.
- **Trade-off:** an entry with no linked or selected customer still has no name to print.
- **Verification:** not run; code implementation only.
- **Rollback:** revert this change and migration `20270102001300_document_customer_snapshot.sql` before applying it anywhere.

## 2026-12-27 — Customer and supplier names on entries

- **Why:** the owner asked to know who paid or bought, and where an expense came from, including informal purchases without receipts.
- **How:** paid-in-full sales show the customer picker, whose empty value is **Walk-in customer**. The picker orders the five most recently used customers first and keeps all active customers available. Expense forms, including easy mode, accept an optional supplier name; an existing supplier can be chosen, or a typed name creates a supplier contact. Paid-now expense and stock purchase RPCs save `contact_id`; credit spending keeps its existing supplier/payable path. The five latest distinct expense descriptions are suggested.
- **Benefit:** attribution is kept with the entry without requiring a receipt or changing the money amount.
- **Trade-off:** if a new supplier is added and the expense save later fails, the supplier contact remains available for next time. A retry cannot switch its supplier.
- **Verification:** not run yet; implementation requested before tests.
- **Rollback:** revert this change, including migration `20270102001200_entry_attribution.sql`, before applying it anywhere. Do not drop supplier contacts created by the app.

Change-rationale entries for guards, constraints, refusals and defaults that a later agent might
be tempted to undo. Format: Why / How / Benefit / Trade-off / Verification / Rollback. Newest first.

## 2026-12-24 — Account book: dated corrections, closing, charges, supplier debts

Design: `docs/superpowers/specs/2026-12-24-account-book-design.md`. ADR-020 and ADR-021. Branch `feat/edit-deposits`, not committed or deployed.

- **Why:** undoing an old entry rewrote nothing on its own day but shifted money into today, so past totals were wrong. Shops also had no day totals, no running balance, no record of what they owe suppliers, and no way to stop old figures changing.
- **How:** migrations `20270102000100` to `20270102001100` (reversal dates, account history, day totals, close books, charges, two entry kinds, supplier debts, count adjustment, free count, closed-day rights, supplier advances). Later ones patch live functions in place with `pg_get_functiondef` and `replace`. Screens: day totals, `EntryDate` on every entry form, account history, Close the books, Charges field, Suppliers with paying ahead, Count the money, Write it down.
- **Benefit:** a past day keeps its figures; the owner can lock it; debts to suppliers and fees are visible.
- **Trade-off:** an entry saved offline and dated in a closed day is refused when it syncs and shows on the Sync screen. Correcting a closed entry changes that day's figures, by the owner or someone the owner allows. Charges and buying on credit need a connection. Reversals made before this change keep their old dates.
- **Owner's answers, 2026-12-24:** the cash count is free; closed entries may be edited or undone by the owner and by people the owner allows; online-only charges and credit are fine for now; shops can pay suppliers ahead.
- **Verification:** see `docs/TEST_REPORT.md`, 2026-12-24.
- **Rollback:** revert the frontend. The migrations only add columns, tables, triggers and functions and change three function bodies; `update businesses set books_closed_on = null` lifts every closing. Enum values cannot be removed.

## 2026-12-22 — Username sign-in follow-up work

- Branch `feat/username-sign-in`, implementation commit `3fcb5f8`. ADR-019 is implemented in the branch:
  the sign-in field accepts an email or username, usernames are fixed once chosen in Profile, email
  reset remains email-only, and `username-sign-in` is the Edge Function that resolves a username and
  returns a session without returning the person's email.
- **Why one Edge Function:** usernames must map to a private email for Supabase password sign-in. The
  lookup and password check must stay on the server; only the resulting session is handed to the app.
  The database tables remain closed to `anon` and `authenticated`.
- Follow-up fixes in the merged commit: `e2e/username-sign-in.spec.ts` opens Profile at
  `/settings/profile`; `ProfileView.spec.ts` has a typed retry value for the double-tap test;
  `supabase/tests/0059_usernames.test.sql` has a psql result type fix; and
  `src/types/database.ts` includes the username tables and functions.
- **Local verification:** targeted auth, username utility and Profile unit tests passed (12 tests);
  type-check, lint (0 errors) and production build passed. The first full local unit run had 314
  passing tests and 18 worker startup timeouts under load; hosted CI later passed the complete unit
  suite. The first local Supabase startup stalled on Docker image downloads; hosted CI subsequently
  ran the SQL suite and Chromium browser suite successfully on the exact feature commit.
- **Production rollout (owner approved, 2026-12-22):** the dry run listed only
  `20270101000200_usernames.sql`; it was applied, and a second dry run reports the production
  database up to date. The required Supabase function secrets were present. `username-sign-in`
  deployed successfully and Supabase reports it `ACTIVE`, version 2, `verify_jwt=false`. Both
  `develop` and `main` now point to `3ac490cf62393a5fb531f8cbaba10dc75000f253`. GitHub CI passed
  on both branches (develop run `51098230802`, main run `51106886719`).
- **Still not verified:** no real credential was used to sign in through the live username function;
  the browser spec stubs the function response and verifies the app's `setSession` path. Cloudflare
  Pages deployment was not independently checked in this handoff.
- **Continue from here:** verify the Cloudflare Pages build for `main` completed. If the owner wants
  an end-to-end live sign-in, arrange an explicitly authorized test account and verify sign-in using
  its username without exposing credentials in logs or documentation. No further migration or
  function deployment is pending.
- **Rollback:** the SQL migration and function are now live; do not remove or reverse them without
  the owner's explicit direction. Branch commits contain the full implementation and handoff.

## 2026-12-19 — Four coloured tiles under +, and Invoices and Receipts beside Reports

- Owner sent two example pictures. For **+**: "Four tiles + short row" and the names "Sale and Expense". `AddTiles.vue` (Sale, Expense, Payment, Invoice) on the phone panel and the Add page; Receipt, Move money, Owner money and Loans in a short row below, always in view. "Money in / Money out" and "Other things" are gone.
- For Reports: tabs **Reports · Invoices · Receipts** (`?tab=` in the address, so Back returns to the tab), each list with a search, initials and a status label; invoices also have **All / Not paid / Paid**. Migration `20270101000100_document_list.sql` (`rpc_list_documents`, read only, keyset pages). Until now there was no way to find an old invoice except through its sale.
- **Why the list shows what is owed today, not the stamp on the document:** a document keeps the figures it was made with, so a customer who paid later would stay under "Not paid" and be chased. The list and an old invoice can therefore differ; the guide says so.
- **Why no "Overdue":** the example had it, but invoices have no due date. It needs a date on the invoice form first; owner's decision.
- A viewer does not see the two tabs, because the database does not open documents for a viewer. `StatusPill.vue` moved to `components/ui`.

## 2026-12-19 — Balances below zero are red on Home

- Owner: "when balances are negative, they should be red in the dashboard", "or something to indicate a warning"; picked "Red label only" from four options. `BalanceAmount.vue`: red figure on a white label with a warning sign, on the total and on each account, full and easy Home; summary figures below zero (net cash movement) are red text. **Why a white label:** red straight on the green card cannot be read. No database change.

## 2026-12-19 — What did you sell?, Other expense by default, and the contributor's three commits

- Owner: after the amount, ask what was sold before Add items, with suggestions; spending is Other expense if nobody chose a category. ADR-018 amended. Migration `20261231000100_sale_suggestions.sql` (`rpc_sale_suggestions`, read only), on the cloud since 2026-12-19.
- **Why the scan stops at 200 sales:** the form asks on every opening; a busy shop has thousands of sales in 90 days.
- **Why a tap fills only the words:** a price or a stock link belongs to the item lines; one tap must not move stock unseen.
- In easy mode the number pad now sits right under the amount, then the words, then the items.
- Scan a paper had the same fault (spending went under Rent) and uses the same rule (`defaultCategory.ts`).
- Merged `origin/fix/mobile-admin-tabs-scrollbar` (three commits by 404kernel): no speaker in page headers or on the Home balance, **Read aloud** off until switched on, About Azaria gone from the account dropdown (it stays in Menu, Settings and the welcome page). This reverses "reading aloud is on with Plus" of 2026-12-13; ADR-015 and the guides say so. People who had speakers lose them until they switch Read aloud on. `origin/receipt` has nothing new and stays unmerged.
- Next, decided by the owner on 2026-12-19: sign in with a username or an email. For everyone, offered at sign-up and in Profile, fixed once chosen; second step, staff accounts without email, made and reset by the owner.

## 2026-12-19 — "Edit" instead of "Change"

- Owner: "instead of saying change, the word edit is better for modifying an entry", then "same with expense". English copy now says **Edit this sale**, **Edit this expense** (spending and stock purchases) and **Edit this entry** for the other kinds; headings **Edit sale**, **Edit expense**, **Edit entry**; the reversal reason is "Edited". French already said *Modifier*; Twi gets matching expense lines. Code names (`change*`, `rpc_correct_*`, test ids) are unchanged. No database change.

## 2026-12-18 — Changing other entries, and staff fixing their own

- Owner: "user who want to edit recording cannot, unless they reverse", then "mostly staff, yes build it as you proposed". Design: `docs/superpowers/specs/2026-12-18-change-entries-design.md`. ADR-018 amended.
- Migration `20261230000100_change_entries.sql`: `may_change_entry`, `change_kind_group`, `rpc_get_entry_for_change`, `rpc_correct_entry`; `rpc_reverse_transaction`, `rpc_correct_sale` and `rpc_get_sale_for_change` extended in place (as `20261209000200` did), so later additions to them stay.
- **Why a transaction-local marker and not a new reversal function:** the reversal has been extended in place twice (deposits, loans); a copy would drift. The marker names one entry, is set only after `may_change_entry`, is cleared right after, and cannot be set through PostgREST. A SQL test shows a marker set by hand opens nothing.
- **Why staff only for their own entry of today:** most mistakes are found the same day; older entries may already be in a count or a report the owner relies on.
- **Why money received is not refused when it paid a debt:** undoing a payment reopens the debt since 2026-12-05, so the change is safe; the new amount is checked against the reopened debt in the same step.
- **Agent's calls:** the form keeps the entry's date when it has no date field (moving money, owner's money); Scan a paper is hidden while changing; the browser counts rows by link.
- Found while testing: Moving money and Owner's money first pushed to the entry page with the wrong route parameter; fixed, and a browser test now covers owner's money end to end.
- Verification: SQL `0056_change_entries` 32 of 32, full suite 56 files, 1,253 tests, PASS. Unit 386 of 386 (with two workers; the machine was too busy for more). Type-check PASS; lint 0 errors. Browser `change-entries` 3 of 3; `change-sale` and `spending-lines` 3 of 3.

## 2026-12-18 — SMS reminders for Premium

- Owner's request: "now build SMS reminders for Premium"; answer: "one tap counts as one". Rules from ADR-015 (2026-12-14). Design: `docs/superpowers/specs/2026-12-18-sms-reminders-design.md`; plan: `docs/superpowers/plans/2026-12-18-sms-reminders.md`.
- Migration `20261229000100_sms_reminders.sql`; Edge Function `sms-send` with `_shared/sms.ts` (providers) and `_shared/smsText.ts` (words, also used by the app's preview); screen `SmsReminder.vue` in Get your money back; "SMS this month" in the Admin console's shop panel.
- **Why the text is built on the server:** the sender name is the shop's (and Azaria's) good name with the networks; free text from any member would make it a spam channel.
- **Why `sending` counts and a timeout is not retried:** an SMS cannot be called back. If a provider does not answer, it may have sent; sending again could charge the customer's patience and the shop's allowance twice. The person is told to check with the customer.
- **Why Arkesel only on a sure refusal:** the same reason; mNotify timing out is not proof it failed.
- **Why `failed` may retry with the same operation id:** both providers refused, so nothing went; the person's retry should not need a new tap count.
- **Agent's calls:** owner, manager and staff may send (as for WhatsApp); English or French words, Twi falls back to English; the Mobile Money line is dropped first to stay in one SMS part; the button is hidden until the function reports the secrets are set.
- **Not checked:** a real send. The mNotify request shape comes from public examples, not from mNotify's own reference (none found online); check it against their documentation when the account is open. Arkesel's matches its own pages. `deno` is not installed here, so the function was checked by review only.
- Verification: SQL `0055_sms_reminders` 30 of 30, full suite 55 files, 1,221 tests, PASS. Unit 63 files, 380 tests, PASS (new `smsText.spec.ts`, `SmsReminder.spec.ts`). Type-check PASS; lint 0 errors. Browser: new SMS test (function answers played by the test) and plus-tools 12 of 12 (scan a paper passed with the storage container awake); admin console 6 of 6.
- Rollback: drop `sms-send`; the migration only adds a table and functions.
- Deployed 2026-12-18 at the owner's request: migration pushed after a dry run that listed only it; second dry run up to date; read-back as in AGENTS.md. `sms-send` is not deployed until the secrets exist; until then the screen hides SMS.

## 2026-12-17 — Lines on spending, and "What was it for?"

- Owner's requests: "now build lines on spending" ("stock purchase lines should add to the shelf"), then "there should be at least short description", "the category should be a drop down" and "normal expense selected by default and optional". Owner away for the evening, "push all to production", "all decisions are yours based on the best standards". Design: `docs/superpowers/specs/2026-12-15-spending-lines-design.md`; plan: `docs/superpowers/plans/2026-12-15-spending-lines.md`. ADR-018 amended.
- Migration `20261228000100_spending_lines.sql`: `expense_lines`, `stock_items.cost_minor`, movement kind `purchase_undone`, `p_lines` on both spending RPCs (8-argument versions dropped, default keeps old queued calls working), helpers `check_expense_lines` and `save_expense_lines` (closed), `rpc_expense_lines`, `rpc_recent_expense_descriptions`, `rpc_possible_double_expense`, the undo trigger and `rpc_stock_list` (adds `cost_minor`).
- **Why `purchase_undone` and not `undone`:** "sold in the last 30 days" sums `sold` and `undone`; a purchase undone would have counted as sold.
- **Why undo puts the old cost back only when nothing later changed it:** a typo (200.00 for 20.00) must not stick, but a real later purchase must not be overwritten.
- **Why pharmacies are refused in the database too:** a hidden picker is not enough; an old phone or a queued entry could add stock with no batch or expiry, which FEFO would then sell last.
- **Why the description rule is only in the app:** spending queued offline by an older app has no description; refusing it in the database would strand it. The database still names the lines when no description is sent.
- **Agent's calls (owner away):** the form uses `novalidate` so Azaria's own message shows instead of the browser's; the double check runs only online and never blocks a save if it gets no answer; **I bought stock to sell** became a tick box (owner: normal expense by default, stock optional); the category dropdown appears when the kind has more than one category, as the choice buttons did; easy mode keeps the picture choice for the kind.
- Checks: SQL 54 files, 1,191 tests, PASS (new `0054_spending_lines`, 34). Unit 61 files, 370 tests, PASS. Type-check PASS; lint 0 errors. Browser: new `e2e/spending-lines.spec.ts` 4 of 4 (computer and phone; double tap adds once; accessibility checked). Nearby specs 90 of 90 (four passed on a rerun: two waits under load, two needed the storage container awake); `money-and-account` and `plus-tools` now type a description.
- Deployed on 2026-12-17 at the owner's request: the migration was pushed after a dry run that listed only it; a second dry run reports the cloud up to date; read-back found one `rpc_record_expense` and one `rpc_record_stock_purchase` (with `p_lines`) open only to signed-in people, the three new read functions the same, both helpers closed, `expense_lines` with RLS on and no API reads, and `stock_items.cost_minor`.

## 2026-12-14 — Changing a saved sale

- Owner's request: "now build editing lines after saving"; choice "Any change, total too"; design approved: `docs/superpowers/specs/2026-12-14-change-sale-design.md`. ADR-018 amended.
- Migration `20261227000100_change_sale.sql`: `rpc_get_sale_for_change` (any member; lines, discount, what was paid and into which account, the description only when it was typed, `blocked`), `rpc_correct_sale` (owner or manager), helper `sale_paid_later` (closed). The change calls `rpc_reverse_transaction` and `rpc_create_sale_with_items` inside one transaction with operation ids `md5(op || ':undo')` and `md5(op || ':sale')`, and records the whole answer under the screen's id.
- **Why one function and not undo-then-save from the screen:** two calls could leave the sale undone if the second failed or the person left; one transaction gives both or neither.
- **Why a later payment blocks it:** undoing a sale closes its debt; a payment already applied to that debt would be left pointing at a closed debt, and the customer's money would no longer count anywhere. The person undoes the payment first (the message says so).
- **Why it is never queued offline:** the change must see the sale as the database has it now (paid since? already changed on another phone?).
- Screen: **Change this sale** on a posted sale's page (owner, manager); `AddSaleView` with `?change=<id>` opens the full form filled in (never easy mode), waits for the sale before showing the item list, keeps one operation id per open form, hides the paper scan, and opens the daybook on the corrected sale.
- Checks: SQL 53 files, 1,157 tests, PASS (new `0053_change_sale`, 28). Unit 60 files, 360 tests, PASS. Type-check PASS; lint 0 errors. Browser: new `e2e/change-sale.spec.ts` 2 of 2 (computer and phone; a double tap changes once; accessibility checked); add-sale, sale-lines, discounts, easy-lines, easy-mode, daybook, deposits, share-link, offline 60 of 60.
- Deployed on 2026-12-15 at the owner's request: the migration was pushed after a dry run that listed only it; a second dry run reports the cloud up to date; read-back found both functions open only to signed-in people (not visitors) and the helper closed.

## 2026-12-14 — Item lines in easy mode

- Owner's request: "now build lines in easy mode"; choice "Stock, plus Other item"; design approved ("yes approved, build it"): `docs/superpowers/specs/2026-12-14-easy-mode-lines-design.md`. ADR-018 amended.
- `EasySaleLines.vue` replaces `SaleItems.vue` (deleted) on the easy sale. Taps change the same `SaleLine[]` the full form uses (`easyLines.ts`: `addStockLine`, `addOtherLine`, `stepLine`, whole pieces, capped by the shelf and at 50 lines). A price is asked in a panel with its own number pad. While there is a line the amount box shows the total "from the items", the main pad is hidden unless it is typing "Paid now", and the amount cannot be typed.
- **Why a price given for an unpriced item is not saved on the item:** staff use easy mode too, and only an owner or manager may set a price (`rpc_set_stock_price`). It stays on the line, so the receipt is right.
- **Why easy mode stopped sending `p_items`:** every item now has a price, so stock moves through `p_lines` like the full form; one path, and the receipt lists what moved.
- `SaleLines.vue` now starts from the lines already on the sale, so switching from easy to the full form keeps them (before, it started empty).
- Checks: unit 60 files, 360 tests, PASS (new `easyLines.spec.ts`, 6). Type-check PASS; lint 0 errors. Browser: new `e2e/easy-lines.spec.ts` 4 of 4 (computer and phone, with an accessibility check); easy-mode, sale-lines, plus-tools, add-sale, discounts, pharmacy, accessibility, offline 79 of 80, the one failure (public pages, a wait under load) passed alone. Screens checked by eye. No database change.

## 2026-12-14 — Events as a kind of shop

- Owner shared a DJ's receipt and a photographer's invoice and asked for a kind of shop for such businesses; asked whether it should change only the label and starting categories or also the invoice (event details, due date, deposit), the owner answered "label and categories only for the events kind".
- Migration `20261226000100_events_business_type.sql`: kind `events` ("Events / DJ / photo and video"); a new events shop gets money-in categories Bookings, Show, Event covering, Equipment hire, Prints and albums (Show and Event covering added at the owner's word); spending Equipment and repairs, Crew and helpers; stock Event supplies. `create_business_core` and `rpc_admin_set_business_type` are patched from their current text (the migration stops if the text has changed), so nothing else in them moves; set-up stays idempotent. Existing shops are unchanged. Invoices and receipts are the same as for any shop.
- **Why no "Deposits" category:** deposits paid ahead already have their own path (ADR-014, "Keep ... as a deposit"); a sale category with that name would put a deposit in sales.
- Screens: the kind lists in set-up, Shop details, the Admin console (list, panel, change kind) and the account-manager page. Twi label is an unreviewed translation.
- Changed tests: `0044_set_business_type_pharmacy` looked for the exact old list of kinds; it now checks that pharmacy is in it. `e2e/admin-console.spec.ts` checked the shop's kind in a table row, which a phone does not have (the phone shows a list), so it failed on the phone profile before this change too; it now reads either.
- Checks: SQL 52 files, 1,129 tests, PASS (new `0052_events_business_type`, 10). Unit 59 files, 354 tests, PASS. Type-check PASS; lint 0 errors. Browser: onboarding (new events test) and the admin console shop test, 14 of 14 on computer and phone.
- Deployed on 2026-12-14 at the owner's request: migration pushed after a dry run that listed only it, cloud read back, `main` and `develop` at the same commit.

## 2026-12-14 — Discounts on a sale (Premium)

- Owner's request: "now build discounts"; answers: one discount on the whole sale, money or percent, with or without items, one line in Reports; then "yes approved, build it should be under premuim". Design: `docs/superpowers/specs/2026-12-14-discounts-design.md`; ADR-018 amended.
- Migration `20261225000100_sale_discounts.sql`: table `sale_discounts` (RLS on, no API grants); `rpc_create_sale_with_items` recreated with `p_discount_minor` and `p_discount_percent` (the 13-argument one dropped so PostgREST has one); refuses a discount without Premium (`AZ_PLUS_REQUIRED`) and a bad one (`AZ_DISCOUNT`); items must add up to amount plus discount; the row is written after the sale with `on conflict do nothing`, so a replay stores it once. `document_payload` gains `discount`; `rpc_report_sales` gains `discount_minor`.
- **Why the sale amount is what the customer pays:** balances, debts, daybook and every report already read `transactions.amount_minor`; keeping it as the money actually due means none of them change and a discount can never make a customer owe more than they were charged. The subtotal lives only in `sale_discounts`.
- **Why the percent is checked in both places:** the app works out the money from the percent (`percentOff` in `discount.ts`, half up) and sends both; the database refuses a pair that disagrees, so a document never prints "10%" next to a figure that is not 10%.
- Screen: `SaleDiscount.vue` on the sale, invoice and paid-now receipt forms, only when the shop has Premium (`usePlus`); payment, credit and the provisional receipt use the amount after the discount. Documents (slip, PDF, WhatsApp) show Subtotal, Discount (10%) and Total; Reports show **Discounts given** under Sales (screen, PDF, Excel).
- Changed an existing test: `0015_report_breakdowns` expected the old report shape without `discount_minor`.
- Checks: SQL 51 files, 1,119 tests, PASS (new `0051_sale_discounts`, 31). Unit 59 files, 354 tests, PASS. Type-check PASS; lint 0 errors; build PASS. Browser: new `e2e/discounts.spec.ts` 8 of 8 (computer and phone); sale-lines, add-sale, share-link, provisional-receipt, slow-connection, offline, easy-mode, plus-tools, pharmacy, settings-and-reports, accessibility, pay-details 51 of 53, the two failures (a wait under load) passed alone. Form, slip and PDF checked by eye.
- Deployed on 2026-12-14 at the owner's request: migration pushed after a dry run that listed only it, cloud read back, `main` and `develop` at the same commit.

## 2026-12-14 — How customers pay you: bank and Mobile Money on invoices

- Owner's request: "add a section in business settings where businesses can add their bank details that will appear on an invoice"; answers: bank and Mobile Money, invoices only, free. Design: `docs/superpowers/specs/2026-12-14-invoice-pay-details-design.md`.
- Migration `20261224000100_invoice_pay_details.sql` (local only): table `business_pay_details` (RLS on, no API grants), `rpc_get_pay_details`, `rpc_set_pay_details` (owner or manager, `sync_replay`/`sync_record`, audit `business.pay_details_changed` without the numbers, all blank deletes the row), `document_payload` gains `pay_to` for invoices.
- Screen: `ShopPayDetails.vue` in Shop details (owner and manager), checks in `payDetails.ts` matching the database; Save ignores a second tap. Invoices show **Pay to** under the stamp on the slip, in the PDF (new page if it would reach the footer) and in the WhatsApp text, only while money is owed (`showsPayTo`, `payToLines` in `documentText.ts`). Customer links show it too.
- Checks: SQL 50 files, 1,088 tests, PASS (new `0050_invoice_pay_details`, 28). Unit 58 files, 345 tests, PASS. Type-check PASS; lint 0 errors; build PASS. Browser: new `e2e/pay-details.spec.ts` 4 of 4 (computer and phone); share-link, settings-and-reports, accessibility, slow-connection, sale-lines 25 of 25. Slip and PDF checked by eye.
- Deployed on 2026-12-14 at the owner's request: migration pushed after a dry run that listed only it, cloud read back, `main` and `develop` at the same commit, live bundle checked.

## 2026-12-14 — Azaria Plus is called Azaria Premium; owner's decisions recorded

- **Decisions** (owner answered questions; written into ADR-010, ADR-015, ADR-016 and ADR-018): staff count the cash blind; the tax helper keeps no built-in rate; pharmacy tools stay Premium-only; SMS reminders for Premium shops, sent only when the person taps Send, 50 a month, through mNotify with Arkesel as backup (not built: needs both accounts, one registered sender name and the keys as function secrets); all four missing sale-line parts are wanted, discounts first.
- **Rename** (owner: "let rename Plus to Premuim"; option chosen: only words people see). `en`, `fr`, `tw` language files (73 each), the Premium label on the customer-link panel and in the Admin console's shop list and panel, and the user and admin guides in English and French. French "Plus" meaning "more" or "later" (Plus tard, Plus d’options, the easy-mode **Plus** button) is unchanged. Internal names stay (`has_plus`, `plus_until`, right `plus`, `/settings/plus`, i18n keys, file names), so no migration. Older docs, ADRs and plans keep the word Plus for history.
- Also fixed two lint errors already on `develop` (a `toThrow` without a message in `items.spec.ts`, an unused import in `e2e/pharmacy.spec.ts`).
- Checks: unit 55 files, 335 tests, PASS; type-check PASS; lint 0 errors; build PASS; browser 50 of 50 over pharmacy, settings-and-reports, plus-upgrade, onboarding, sale-lines, plus-tools, share-link, easy-mode and admin-console (one stock test timed out at sign-up under load and passed alone). No database change.

## 2026-12-14 — Phone bar: Menu replaces Customers; Customers is a button on the Daybook

- **What (owner's words):** "on mobile lets move customers tab at the bottom into the day book page as a button and bring Menu to replace it. the menu contains settings, reports etc".
- **Bar (`AppShell.vue`, `phoneTabs`):** Home · Daybook · + · Reports · Menu. Menu went to the far right, where people look for it, rather than into Customers' old fourth place; Reports stays in the bar and is also the first line of the Menu. A tab stays marked on screens reached from it: Daybook on Customers, Menu on Money accounts, Loans, Plus tools, Settings, Profile, Help and Sync. Computers keep the side menu unchanged, with Customers in it.
- **Menu (`/menu`, `MenuView.vue`):** Reports, Money accounts, Loans, Plus tools (only when the shop has tools), then Settings, Profile, Help, About Azaria. The profile menu at the top right is unchanged (shop switch, sign out).
- **Daybook:** a Customers row at the top, phone only (`daybook-customers`).
- **Checks:** unit 55 files, 335 tests, PASS. Type-check PASS; lint 0 errors. Browser on desktop and phone profiles: new `e2e/phone-menu.spec.ts` (with an accessibility check of the Menu), collection, deposits (now opens `/customers` directly; on a phone Home has no Customers link), accessibility, add-sale, daybook 24 of 24. Phone screenshots of Daybook and Menu checked by eye. No database change.
## 2026-12-14 — Only Plus hides "Made with azariabooks.com", on customer links too

- **What (owner's words):** "only plus member can hide the made with azariabooks.com", then "yes add the test".
- **Found by the new test:** saving and showing the choice already needed Plus, but `document_branding` asked `has_plus`, which also needs the reader to be a member of the shop. A customer opening a share link is not, so a Plus shop that hid the line still showed it on `/r/<token>`. No live shop had hidden the line on 2026-12-14, so nobody saw it.
- **Fix:** migration `20261223000100_footer_choice_on_links.sql` adds `shop_has_plus` (the same rule without membership; revoked from public, anon and authenticated), rewrites `has_plus` as `is_member and shop_has_plus` (same answer as before), and has `document_branding` use `shop_has_plus`. `document_branding` is reached only through `document_payload`, which is itself behind a member check or a share token.
- **Test:** `supabase/tests/0049_footer_needs_plus.test.sql`, 12 tests: without Plus the choice is not kept; with Plus it hides the line in settings, on the receipt and on the customer link; when Plus ends the line comes back in all three; a save without Plus stores it as shown; Plus again needs a new choice; `shop_has_plus` is closed to the API.
- **Checks:** SQL 49 files, 1,060 tests, PASS.

## 2026-12-14 — "Paid by cash", "Paid through Mobile Money"; the stamp sits low on the slip

- **What (owner's words):** "Paid by cash", "Paid through Mobile money", "the paid position should come down".
- **Wording:** `paidByKey` in `documentText.ts` turns the paid-into account names into one line: Cash gives "Paid by cash", Cheque gives "Paid by cheque", any other account (Mobile Money, Bank, a renamed account) gives "Paid through <name>". Several accounts are named together after "Paid through". Cash and Cheque are known by the names Azaria gives the default accounts (`create_business_core`), so a renamed cash account reads "Paid through <its name>". Used on the screen slip, the PDF (`paidBy` label), the WhatsApp text and the offline receipt.
- **Position:** on the screen slip the stamp moved from under the amount to a box near the bottom, beside how it was paid, as the PDF already had it. With nothing paid the box holds the stamp alone.
- **Checks:** documents, i18n and offline unit tests 32 of 32; type-check and lint PASS; browser sale-lines, share-link, provisional-receipt, accessibility 14 of 14; a phone screenshot checked by eye. No database change.

## 2026-12-14 — Sale lines: a price on every item, for every shop (ADR-018)

- **What (owner's words):** chose mock-up "Items B: price on every line", "every shop", then "yes approved, build it". Spec `docs/superpowers/specs/2026-12-14-sale-lines-design.md`, plan `docs/superpowers/plans/2026-12-14-sale-lines.md`.
- **Database:** migration `20261222000100_sale_lines.sql`: table `sale_lines` (RLS on, no API grants), `stock_items.price_minor`, `rpc_set_stock_price`, `rpc_stock_list` with the price, `rpc_create_sale_with_items` with `p_lines` (13 arguments; the 12-argument one is dropped so PostgREST has one), `document_lines` patched into `document_payload` before `'paid_into'`. The sum check runs before the sale is written, so refused lines save nothing; lines are inserted only when the sale has none, so a replay stores nothing twice.
- **Why the amount is locked to the lines:** a typed amount that differs from the items would make a receipt that does not add up. While there is a line the amount field is replaced by the total; removing the last line gives back an empty field rather than a stale figure.
- **App:** `SaleLines.vue` on the full sale form, the invoice form and the paid-now receipt. Easy mode keeps `SaleItems.vue` (its stock picker, no prices): the number pad has no room for lines and the design left easy mode out. The provisional (offline) receipt shows the item names as its description. Stock: **Set selling price** on each item.
- **Documents:** `DocumentCard.vue` lists the items and a Total; the PDF has an Item | Qty | Price | Amount table, a new page when rows reach the footer, and the footer on every page. A description that is only the item names is not repeated on the slip.
- **Checks:** SQL 48 files, 1,048 tests, PASS (new `0048_sale_lines`, 31). Unit 55 files, 333 tests, PASS. Type-check and lint PASS. Browser (local, Chromium): `sale-lines` 5 new tests and `plus-tools` (stock test moved to lines) 16 of 16 after fixing one wrong figure in a new test; then sale-lines, add-sale, share-link, accessibility, easy-mode, provisional-receipt, slow-connection, pharmacy, offline 32 of 32. Sample PDFs (3 items; 30 items over two pages) checked by eye.
- **Rollback:** the migration only adds; dropping `p_lines` means recreating the 12-argument function from `20261218000200` and removing the `'lines'` key from `document_payload`. Sales saved with lines keep their totals either way.
- **Deployed 2026-12-14 (owner: "yes push and deploy"):** the migration was pushed after a dry run that listed only it, and read back on the cloud before `main` was pushed, because the app sends `p_lines`, which the old cloud function did not accept.

## 2026-12-14 — Download PDF no longer wraps on a phone

- **What:** on a phone, **Download PDF** sat beside **WhatsApp** in two equal columns of about 158 pixels and broke onto two lines ("Télécharger le PDF" in French needs about 218). Below 640 pixels the two buttons now stack full width; from 640 up they stay side by side. Neither label wraps (`whitespace-nowrap`), and WhatsApp has the same corners as Download. The customer-link page's Download button gets the same no-wrap.
- **Test:** `e2e/share-link.spec.ts`, "on a small phone the PDF and WhatsApp buttons keep their words on one line", at 360 pixels in English and French; it failed on the old layout (label 48 px tall, one line is 24) and passes now. share-link, accessibility and slow-connection 12 of 12.

## 2026-12-14 — Invoices and receipts: phone slip on screen, letterhead in the PDF

- **What (owner's words):** "make sure our receipts and invoices are modern and clean"; of three mock-ups the owner said "B and C looks good" and agreed to B on screen and C for the PDF. This replaces the look approved on 2026-12-01 (ribbon, number tag, dark amount card, watermark).
- **Screen (`DocumentCard.vue`, used by the shop's view and the customer link):** shop logo or initials centred, the amount large with the real stamp under it, plain rows (number, date, customer, what it is for, paid into), on an invoice what came in and what is still owed in the shop's colour, a scalloped bottom edge. No watermark, gradient or dark card.
- **PDF (`buildDocumentPdf` in `pdf.ts`):** a band in the shop's colour with the logo on white and the name and phone, the kind of paper on the right; customer on the left, number and date on the right; "What it is for / Amount" only when the shop wrote a description; totals on the right with the last one in a light box; "Paid into" with the stamp in one box; thanks and "Made with azariabooks.com" at the foot of the page. Same words and order as the screen.
- **Not changed:** what the documents say, the stamp rule, the provisional receipt, WhatsApp sending. Dribbble could not be read (it refuses automated readers), so the looks follow common clean-receipt patterns, not specific shots.
- **Checks:** unit 52 files, 317 tests, PASS (PDF tests unchanged and passing). Type-check and lint PASS. Browser: share-link, plus-tools, accessibility, provisional-receipt, slow-connection, add-sale 26 of 26. Sample PDFs and phone screenshots checked by eye.

## 2026-12-14 — Plus off for current shops; logo and colour on Shop details

- **What (owner's words):** "with the exception of all companies we turned on plus for, turn it off for all current companies", and "under plus write short phrases what plus can do; before the phrases, speak to your manager to turn on Azaria Plus for you". Earlier the same day: "your name on receipts should be in the business settings page where you set the business name and number".
- **Plus off:** migration `20261221000100_plus_off_for_old_shops.sql` deletes every `business_free_plus` row whose shop has no team Plus switch on. On the cloud on 2026-12-14 (read before the change): payments off for everyone, no paid Plus, 20 shops on the list; Trace365 and HiTrace Solutions have the team's switch on and keep Plus; Charcoal Business was already switched off; INA TRAVEL AND TOURS has payments on for itself, so it had no free Plus. The other 16 lose Plus. Nothing else is deleted; the list's two remaining rows only matter if the team clears those switches.
- **Settings:** a shop without Plus that cannot buy it (`plusOffered` false) sees the Azaria Plus group (`group-plus-ask`) with "Speak to your Azaria account manager to turn on Azaria Plus for you." and ten lines (`settings.plusCan.*`). "Account manager", not "manager": inside a shop "Manager" is a staff role, so "your manager" would have sent staff to the wrong person. No link or button: there is nothing to buy while payments are off.
- **Logo and colour:** the form moved from `/tools/branding` into Shop details (`ShopBranding.vue`), under the phone, with its own **Save logo and colour**; `/tools/branding` redirects to Shop details; `BrandingView.vue` is gone.
- **Checks:** SQL 47 files, 1,017 tests, PASS. Unit 52 files, 317 tests, PASS. Type-check and lint PASS. Browser: onboarding, settings-and-reports, accessibility, plus-tools 45 of 45 over two runs.

## 2026-12-14 — New shops start on the free plan

Owner's words: "when new accounts create their shops, they see all about basic plan. no need to show them Azaria Plus", and "by default let them upload their shop logo that will also be on their invoices and receipts in the free version".

- Until now, while payments were off, every shop counted as having Plus, so a new shop got every Plus tool. Migration `20261220000100_new_shops_basic.sql` keeps free Plus only for the shops that existed on 2026-12-14 (table `business_free_plus`, RLS on, no grants; 20 shops on the cloud at the time), and for a shop the team set not to pay. A shop made later has Plus when it pays, or when the team switches Plus on for it. ADR-010 amended.
- Why keep the existing shops: the owner spoke of new accounts; taking tools away from shops already using them is a separate decision for the owner.
- Why a shop set not to pay still has Plus: otherwise that admin switch would do nothing for a new shop.
- On screen (`plusOffered` in `usePlus` and the billing store): a shop with no Plus while payments are off sees no Plus group in Settings, no easy mode switch, no customer-link panel on a document, no "hide the footer" switch, no speaker screen in the tour, and the one-shop note says "ask the Azaria team" (new text `onboarding.limitFree` in English, French and Twi).
- The logo was already free (ADR-016): Shop details, "Your name on your receipts". Nothing changed there except that the Plus-only footer switch is hidden on the free plan.
- Tests: the SQL and browser tests that needed a Plus shop now put their shop on the kept-Plus list in the local database; new SQL test `0047_new_shops_basic.test.sql`.

## 2026-12-13 — The same check on a phone

Owner: "check the phone view for consistency too". Forty-five screens were photographed at Pixel 5 size (393 pixels wide) with a shop that had one part-paid sale. The phone already matched the computer work (one column, the bottom bar now marks Daybook on an entry and Customers on a customer). Fixed:

- "I took a loan" and "Sync now" were narrow while every other main action on a phone fills the width; both now fill the width on a phone and fit their words on a computer (`LoansView.vue`, `SyncStatusView.vue`).
- Sync status drew an empty bordered list (a stray line) when nothing was waiting; the list now shows only with entries.
- Profile's Save name and Update password were soft secondary buttons, while Shop details saves with the solid primary; both are primary now. Sign out stays secondary.
- Money accounts opens from Settings but had no back arrow; it has one now.

Also, at the owner's request, unused Docker images were removed (`docker image prune -a`, 3.7 GB); images used by a container, including the local Supabase stack, were kept, and volumes were not touched.

No database change.

## 2026-12-13 — One look on every screen on a computer

Owner: "check the pages on web for clean and consistent design and apply". Forty-four screens were photographed at 1366 by 900 with a shop that had one part-paid sale. Fixed:

- The side menu (and the phone's bottom bar) marked Home as open on every screen: Vue Router treats a link to an empty child path as active under its parent. A menu item is now marked by the screen's path (`isOn` in `AppShell.vue`): Home only on Home, and Daybook, Customers, Add, Reports and Settings stay marked on the screens under them (an entry, a customer).
- Screens started at two different left edges (16 and 24 pixels in). Every screen's top level now has the same column (56rem) and side padding on a computer, so its first line sits under the page title; Profile and Settings, which sat in a narrower centred column, use it too (`main.css`).
- Forms inside a screen (shop name and phone, staff, profile, undo an entry) keep their fields at 40rem, like the entry forms.
- The last hand-styled outline buttons use the shared classes: Owner money, Choose a picture, Send this day on WhatsApp, the share-link buttons on a document, Privacy and data and Sign in on About and the guide, Back to Azaria Plus, Remind on the account manager page. Stop sharing is a soft red button.
- A screen's single main action fits its words on a computer and sits in a row with its partner: Move money with Owner money, Make invoice with Make receipt, Record payment, Take or choose a photo.
- A customer's page shows what they still owe in the same dark summary card as Loans and Get your money back (`data-testid="still-owes"`; two browser tests read it).
- The Admin console's title lines up with its wider column (`PageHeader` prop `wide`), and the top bar is the same height with or without a back button.

No database change. Type-check and lint PASS; unit 52 files, 317 tests, PASS; browser tests for accessibility, collection, slow connection, deposits, money and accounts, and the daybook 14 of 14 PASS.

## 2026-12-13 — Clean layout on a computer

Owner: "are buttons reviewed on the web too ... verify clean design on web too". Twelve screens were photographed at 1366 by 900 (welcome, Home, Add, sale, invoice, expense, customers, loans, settings, Plus, tools, stock, About, Admin console). Most were clean. Fixed:

- The page title in the top bar sat 24 pixels left of the content under it; the bar's inner width now matches the content (`PageHeader.vue`).
- Entry forms stretched their fields and Save across about 860 pixels; on a computer a form's fields stop at 40rem and the pinned Save bar at 42rem (`main.css`, rule under `.app-main > form`). Phones are unchanged.
- "Add customer" and "Add an item" ran the full width of a list page; on a computer they fit their words, like "I took a loan" (`CustomersView.vue`, `StockView.vue`).

Looked at and left: the Admin console's dark side bar is pinned to the window, so it only looked short in a full-page picture; "More shops" and "Show more" stay full width, as a list's last row. No database change. Type-check, lint and build PASS; accessibility browser test 4 of 4.

## 2026-12-13 — One button style

- **Owner's word:** "check dribble for inspirations and refine all button" and "we give priority to simplicity and clean design".
- **How:** `.btn`, `.btn-primary`, `.btn-secondary`, `.btn-ghost`, `.btn-danger`, `.btn-lg` in `src/assets/main.css` (components layer). `AppButton.vue` uses them, and 19 links or buttons that had copied the look by hand now use them too. Taken from clean finance apps on Dribbble: a soft tint instead of an outline for the second choice, a slight press, one radius. Danger is red-700 (red-600 before) for contrast. The welcome page, avatars, chips and the guide's floating button keep their own look.
- **Check:** accessibility browser test 4 of 4; phone screenshots of Home, Add sale, Loans, Customers, Settings and Help looked at.

## 2026-12-13 — Admin: delete several shops, and duplicate shops

- **Owner's word:** "allow admin to select multiple stores to delete. and trigger duplicate shops for admins to see".
- **How:** migration `20261219000200_admin_bulk_delete_and_duplicates.sql`: `rpc_admin_delete_shops(ids, count, reason, op)` (superadmin, at most 50, typed count must equal the number of distinct ids) calls `rpc_admin_delete_shop` per shop with an operation id derived from the batch id (`md5(op:id)`), so a repeat returns the first answer and every shop keeps its own audit row; `rpc_admin_duplicate_shops()` groups shops by `created_by` and the name lower-cased with spaces collapsed, 100 groups at most, with entry counts. Console: **Select** on the shop list (`ShopsPanel.vue`, `BulkDeleteShops.vue`) and a notice with **Review** (`DuplicateShops.vue`); the copy with the most entries (then the oldest) is marked Keep and never ticked; empty copies are ticked.
- **Why the count, not the names:** typing 20 names is not a check anyone would do well; the count plus the visible ticked list is.
- **Bug found and fixed:** `rpc_admin_delete_shop` compared the typed name (trimmed, cleaned) with the stored name as it was, so a shop saved with a trailing space could never be deleted; it now cleans both. `DeleteShop.vue` trims both too.
- **Trade-off:** a batch is all or nothing: if one shop fails, none is deleted and the admin sees the error.

## 2026-12-13 — Plus tools work as soon as a shop has Plus

- **Owner's word:** "when a shop has plus there is no need to click to go to plus feature. it should automatically reflect and useful." Asked how far: "Everything on for Plus" (chosen knowing that while payments are off every shop has Plus).
- **How:** migration `20261219000100_plus_tools_automatic.sql`: `has_feature` = `has_plus` (plus the pharmacy exception); `rpc_my_features` lists every tool the shop has by that rule. Home shows the tools in one swipeable row under **Plus tools** with **See all** (`usePlusTools` in `src/features/tools/plusTools.ts`, shared with the tools page). Read aloud: the phone keeps `quiet` (switched off) instead of `listenOn`; the old key is ignored, so everyone with Plus hears the speakers until they switch them off.
- **Kept:** easy mode stays a personal choice (it replaces Home). Pharmacy is automatic only for a pharmacy. The one-shop rule reads the explicit `branches` switch, not `has_feature`, or "All your shops" being on for everyone would let everyone add shops.
- **Trade-off:** every live shop now has Scan a paper (photos in storage) and the public links of Get your money back and Record for a lender. The team takes them away from one shop by switching its Plus off. This reverses the 2026-12-05 decision that reading aloud is off until switched on.
- **Rollback:** restore `has_feature` as `has_plus and feature_switched_on` and `rpc_my_features` from `20261213000100`; the switches in `business_features` are untouched.

## 2026-12-13 — One shop per account; other branches brought into develop

- **Owner's word:** "they should be able to create only one shop. They can create an additional shop or branch only when they are on subscribed Plus, or it has been turned on for them by an admin." ADR-017.
- **How:** migration `20261218000500_one_shop_per_account.sql` adds `may_add_shop` (closed) and `rpc_shop_allowance` (signed-in), and patches `create_business_core` before the insert, after input checks and the replay. The set-up screen asks `rpc_shop_allowance` and shows a short note with **See Azaria Plus** instead of the form.
- **Why payments-off Plus does not count:** every shop has Plus while payments are off, so counting it would let everyone add shops.
- **Merge of `fix/mobile-admin-tabs-scrollbar`** (basic branding, pharmacy, integrations): its migrations clashed in number with develop's `20261217000100` to `000300` and were renamed to `20261218000100` to `000300`; tests to `0041` to `0043`. `20261218000400` lets the team change a shop's kind to pharmacy. Two pharmacy browser tests that had never run were fixed.
- **Not merged:** `receipt` (public made-up receipts; see 2026-12-01).
- **Trade-off:** someone with two shops today keeps both. A shop whose paid Plus ends keeps the shops it made, but cannot add more.
- **Rollback:** a migration that restores `create_business_core` without the check; drop `rpc_shop_allowance` after the app stops calling it.

## 2026-12-12 — Admin can delete a shop, change its kind, and a second tap saves once

- **Owner's word:** "admins should be able to delete shops", "admin should also be able to change business type for a shop", and "also allow idenpotency on button to prevent duplications".
- **Delete a shop:** superadmin only, matching account deletion. The admin types the shop name again and gives a reason. `rpc_admin_delete_shop` deletes commissions first (RESTRICT), then paper photos, then the shop. People keep their accounts. Audited as `shop.deleted` with no shop id so the trail stays. The stored operation result is also kept with no shop id, so a retry still finds it after the shop is gone.
- **Change kind:** an admin with `edit_shops`, for a shop they may see. Five set-up kinds only. Only `businesses.business_type` changes; starter categories and saved entries stay, so a later correction never rewrites the books. The owner still cannot change the kind on the shop's own screens.
- **One save per tap:** Delete shop, Change kind and Delete account keep one `p_client_operation_id` for the open form, ignore a second submit while busy, and the database returns the first answer for a repeated id. Shop-panel actions that write (open, payments, Plus, suspend, assign, early-feature switches) also ignore a second tap while one is in flight.
- **Trade-off:** deleting a shop cannot be undone from the console. Changing the kind does not add the new kind's starter categories.
- **Verification:** SQL `0036`, `0039`, `0040` (3 files, 52 tests, PASS), including a repeated operation id that returns the first answer after a shop is gone. Unit `ShopDrawer.spec.ts` 5 of 5: a second kind save while the first is held is ignored, and the call carries one `p_client_operation_id`. Playwright admin console Chromium 5 of 5 on a Vite server started with `VITE_E2E=1`. Browser: kind changed to Salon, Shop details showed Salon, delete stayed disabled until the exact shop name was typed, then cancelled. Migrations stay local until a dry run and the owner's go-ahead.
- **Rollback:** revert the three migrations and the console controls. Do not push them without the owner's word.

## 2026-12-12 — Basic shop logos & Pharmacy template + gated batch/expiry management (ADR-016)

- **Owner's word:** 2026-12-06 ("Initially I thought that businesses adding their logos to show on their invoices and receipts should be in plus. But let's move it to basic version for everyone to be able to do that") and 2026-12-08 ("add pharmacy... when someone selects pharmacy they get the template at once... won't go away from the core product, hide it under a premium pricing").
- **How — Basic branding:** Migration `20261218000100_basic_branding_and_pharmacy_type.sql` removes the `assert_feature(..., 'branding')` gate from `rpc_get_branding`, `rpc_save_branding`, and `document_branding`, exposing **Your name on your receipts** in `BusinessSettingsView.vue` (`shop-branding` row). Hiding `"Made with Azaria"` (`hide_footer`) remains gated by `has_plus` in SQL and UI so basic users get their own logo while Azaria keeps word-of-mouth branding.
- **How — Pharmacy:** Migration `20261218000100` adds `'pharmacy'` to `businesses_business_type_check` and `create_business_core` (seeding pharmacy sale/expense/stock categories). Migration `20261218000200_pharmacy_management.sql` adds `'pharmacy'` to `early_features()`, extends `stock_items` (`generic_name`, `unit_label`, `pack_size`), adds `stock_batches` (derived balance, never stored), extends `stock_movements` (`batch_id`, `'expired'`), adds `transactions.prescription_ref`, drops the 11-arg `rpc_create_sale_with_items` in favour of a backward-compatible 12-arg version performing FEFO deduction (`expiry_date >= shop_today` earliest first), and updates `return_stock_on_reversal()` to restore exact `batch_id` rows. UI lives in `PharmacyView.vue`, `StockView.vue`, `SaleItems.vue`, `AddSaleView.vue`, and `TransactionDetailView.vue`.
- **Trade-off:** Migrations and SQL tests (`0041`, `0042`, `0043`, updated `0034`) plus `e2e/pharmacy.spec.ts` are verified statically and via CI (local Windows environment lacked Docker/Supabase runtime).
- **Rollback:** Revert the branch before merging to `develop`; drop `20261218000200` and `20261218000100` if applied locally.

## 2026-12-06 — Install is a pop-up on Home; slow-connection tests; admin lists reload after a change

- **Owner's word:** "instead of install from the profile change it to a pop up if not already installed to make it easier", and "add slow connection tests for payment, invoice, day count and customer forms".
- **Install pop-up:** `src/components/ui/InstallPrompt.vue`, mounted in `AppShell.vue`. It shows on Home only, to someone not running the installed app, above the bottom bar, and blocks nothing (it is not a modal, on purpose: a second modal would fight the email reminder and sit over Save on forms). Where the browser offers an install, **Add to home screen** installs in one tap. On an iPhone, and on a phone browser that offers nothing, it says where to tap. On a computer that offers nothing it does not show. **Later**, or saying no to the phone's own question, puts it away for 7 days on that phone (`installSnoozed`, `snoozeInstall` in `src/lib/pwa/install.ts`). The line in the profile menu and `InstallApp.vue` are removed, as asked; during the 7 days there is no other way in the app to reach it.
- **Agent's choices, not the owner's:** Home only, 7 days, not a modal, and the sentence "It opens with one tap, like an app, and keeps working when there is no connection."
- **Slow-connection tests:** `e2e/slow-connection.spec.ts`, four tests (payment, invoice, closing count, customer form), each with its data held back two seconds. All four fail against the forms as they were at `d1ddad7`.
- **Admin lists, a second gap:** a change made while the list was still loading (a shop suspended, an account deleted) was overwritten when that list arrived, because it had been asked for before the change. `replaceShop` in `ShopsPanel.vue` and `removed` in `AccountsPanel.vue` now ask for the list again when one is on its way. Found because the local database was slow in a full run and the admin console shops test failed at both sizes.
- **Verification:** `e2e/install-prompt.spec.ts` (three tests; the browser's install offer is sent by the test, since it cannot be made to appear), `e2e/slow-connection.spec.ts`, `e2e/admin-console.spec.ts` 24 of 24 over three repeats.
- **Not verified:** the pop-up on a real Android phone and a real iPhone.
- **Rollback:** remove `<InstallPrompt>` from `AppShell.vue` and restore `InstallApp.vue` in `ProfileMenu.vue`.

## 2026-12-06 — WhatsApp sends the PDF; the remaining forms checked

- **Owner's word:** "the receipts and invoices send to whatsapp should be pdf. its going as link and failing", and "check the invoice, receipt and record payment forms too and all others".
- **What was failing (evidence, not a full diagnosis):** the cloud log for 2026-12-06 09:47 shows a customer link made successfully and the customer page never opened after it. So the database worked and the hand-over to WhatsApp did not. The old code opened an empty window and then pointed it at `wa.me`; that step was not reproduced on a real phone.
- **How:** a web page cannot attach a file to a `wa.me` link. The only way to give WhatsApp a file is the phone's share sheet (`navigator.share` with `files`). `DocumentView.vue` now builds the PDF as soon as the document opens (`pdfFile` in `useDocumentDisplay.ts`; some phones allow sharing only straight from the tap) and the WhatsApp button hands that file to the share sheet. The person picks WhatsApp in the list, then the customer. A line under the buttons says so (`documents.sendHint`).
- **Fallback, unchanged:** a browser that cannot share files (most computers) still sends the customer link with Plus, or the document as text without. Closing the share sheet says nothing; any other failure falls back the same way.
- **Trade-off:** the button cannot open WhatsApp directly with the file; the share sheet is one extra tap. The customer link is no longer what WhatsApp sends on a phone; it can still be made and copied.
- **Forms checked:** sale, invoice, receipt and Record payment already waited for the accounts, but showed no busy state while waiting, so a second tap saved the entry twice (proved by a test against the old sale and receipt forms). Each is now busy while it waits and ignores a second tap. `DayView.vue`: Save count did nothing before its accounts arrived; it waits now. `CustomersView.vue`: the same-name check ran against an empty list if Save came before the list; it waits now. The other forms (profile, shop details, staff, stock, tax, branding, collect, upgrade, set-up, sign-in, Admin console) depend on nothing that arrives late.
- **Verification:** `e2e/share-link.spec.ts` "on a phone that can share files, WhatsApp is handed the PDF itself, not a link" (a stand-in share sheet keeps the file: name, type, `%PDF-`, no link, WhatsApp's site never opened; receipt and invoice). `e2e/add-sale.spec.ts` "Save tapped twice before the accounts have arrived saves one sale and one receipt, not two".
- **Not verified:** a real phone and a real WhatsApp send. Record payment, invoice, day count and the customer form have no slow-load test of their own.
- **Rollback:** remove the `sharesFiles` block in `shareWhatsApp`; the link and text paths are untouched.

## 2026-12-06 — Owner money, moving money and expense forms wait for the accounts

- **Owner's word:** "check the owner money, transfer and expense forms too".
- **Found:** all three had the loan form's fault. Save tapped before the shop's accounts arrived gave "This field is required" (owner money, expense) or "Choose two different accounts" (moving money) with nothing wrong on the screen. The sale form already waited.
- **How:** `OwnerMoneyView.vue`, `TransferView.vue` and `AddExpenseView.vue` keep `accountsReady` like the loan forms. Save waits only when an account (or, for an expense, a category) is still missing, so a form that is ready is never held up by a slow refresh; the two loan forms were changed to wait on the same condition. If the accounts could not be fetched, the message is "No connection" or "Something went wrong". Each form now ignores a second tap while it is saving.
- **Verification:** `e2e/money-and-account.spec.ts`, "Save tapped before the accounts have arrived waits for them: owner money, moving money, expense" (accounts held back two seconds; balances read afterwards show each was saved once). It fails against the old forms.
- **Not checked:** the invoice and receipt forms and Record payment (they already `await catalog.load`), and a real slow phone.
- **Rollback:** revert the three views; the test then fails.

## 2026-12-06 — The loan forms wait for the accounts

- **Owner's word:** "fix the loan form to wait for the accounts".
- **Why:** on a slow phone a person could tap Save before the shop's accounts had arrived and got "This field is required" with no field marked.
- **How:** `LoanFormView.vue` and `LoanRepayView.vue` (the same pattern) keep the promise of `catalog.load` as `accountsReady`. Save shows its busy state, waits for it, takes the first account if none is chosen yet, and only then saves. If the accounts could not be fetched it says "No connection" or "Something went wrong" instead of "required".
- **Not changed here:** the owner money, transfer and expense forms had the same fault; fixed later the same day (entry above).
- **Verification:** `e2e/loans.spec.ts`, "Save tapped before the accounts have arrived waits for them, on both loan forms" (accounts held back two seconds). It fails against the old forms. The earlier wait in the first loans test was removed, as the form no longer needs it.
- **Rollback:** revert the two views; the test then fails.

## 2026-12-06 — Two flaky browser tests: three real causes, and longer waits

- **Owner's word:** "fix the two flaky tests with longer waits". Longer waits alone did not cure them (still failing with 30-second waits), so the causes were found by running both tests many times side by side.
- **Admin console, shops test, cause 1 (the test):** every run named its shop "Zqe Console Shop" and opened the first match, so the phone-size and computer-size runs opened the same shop and undid each other's suspension. `openConsole` now gives each run its own shop name and returns it.
- **Admin console, shops test, cause 2 (the app):** `ShopsPanel.vue` let a slow answer to an earlier search or filter land after a newer one and put old rows back. The database said suspended while the panel said Active. `load()` now ignores every answer but the newest request's (`newest` counter). `AccountsPanel.vue` had the same pattern and has the same guard. Do not remove the counters.
- **Loans test (the test):** it tapped Save before the shop's accounts had arrived, and the form answered "This field is required". The test waited until an account was chosen; later the same day the form itself was fixed (entry above) and that wait was removed.
- **Longer waits:** `e2e/helpers.ts` waits up to 30 seconds for sign-up and for the new shop (the usual 10 was the "sign-up stuck on set-up" timeout seen in earlier full runs; the button was still busy, nothing had failed). `loans.spec.ts` and `admin-console.spec.ts` wait up to 30 seconds per check and three minutes per test.
- **Seen once, not explained, not fixed:** with eighteen tests side by side, deleting an account twice hit the database's 8-second limit while checking `documents.created_by`. Eight deletions side by side on their own passed.
- **Verification:** both tests five times each at ten workers; full Playwright run 106 of 106 on the first pass.
- **Rollback:** revert the two spec files and `helpers.ts`; keep the two `newest` guards.

## 2026-12-06 — About has its own screen

- **Owner's word:** "redesign the about page too", then "push when done. make the decisions and checkd for the inprovemetns".
- **How:** `src/features/guide/AboutView.vue` replaces the guide reader for `/about`. The words still come only from `docs/ABOUT.md` and `docs/ABOUT.fr.md`. Each of the file's eight parts gets a look by its place in the file; a part added later, or shaped differently, is drawn plainly. `about.spec.ts` fails if any word of either file is missing from the screen, so do not hard-code copy into the view.
- **Dropped on purpose:** the search box, the jump list and the open/close accordion. The page is short and reads top to bottom.
- **Copy corrected (a claim that was no longer true):** ABOUT said "the support team can look only if you allow it". Since ADR-011 (2026-11-23) the team can open any shop and each opening is audited and shown to the owner; both language files now say that. Also "acheive" to "achieve".
- **Verification:** `src/features/guide/__tests__/about.spec.ts`, and "a visitor reads About" in `e2e/settings-and-reports.spec.ts` (overflow and accessibility checks, phone and computer size).
- **Rollback:** point the `about` route back at `GuideView.vue` and restore its two `about.*` sources.

## 2026-12-06 — Home, the + button and the account menu, tidied

- **Owner's word:** "about button, dashbaord. review and take inspritation from dribble too to to optimize them neatly". The agent read this as the Home dashboard, the + (Add) button with the bottom bar, and the account menu where About sits. The owner has not confirmed that reading.
- **What changed:** `HomeView.vue` (shop name and date line, gradient money card with accounts side by side, quick actions in one card, the three periods as one segmented control, figures in three columns on a computer), `SummaryCard.vue` (optional `icon`, `tone`, `opens`), `AppShell.vue` (larger + button, a pill behind the open tab), `ProfileMenu.vue` (a picture beside each line). Layout and colour only: no figure, wording, route or database change.
- **Kept on purpose:** every figure stays its own card and no difference is worked out, so "Sales − Spending = Profit" is still never shown. Amber, not red, marks money going out: spending is not an error.
- **Inspiration:** common patterns of finance dashboards (one hero balance, segmented period control, tinted icon tiles, a raised centre button). Dribbble's pages could not be opened from the agent's tools, so no particular shot was copied.
- **Rollback:** revert the four files.

## 2026-12-06 — A superadmin can delete an account (ADR-011 amended)

- **Owner's word:** "we should be able to delete accounts as superadmins".
- **Why it refuses accounts with a shop or with entries:** the books are financial records and many tables point at the person who made each entry. Deleting those accounts would mean deleting a shop's books or leaving a shop without an owner. The agent chose the safe half (accounts with no shop, and staff who never entered anything) and left "delete a shop and its books" for the owner to decide. Do not loosen the foreign keys to make more accounts deletable without that decision.
- **How:** migration `20261214000200_admin_delete_account.sql`, `DeleteAccount.vue` in `AccountsPanel.vue`, shown only to a superadmin and never on a team account. The email typed again and the reason are checked in the database too.
- **Verification:** `supabase/tests/0036_admin_delete_account.test.sql` (17) and "a superadmin deletes an account" in `e2e/admin-console.spec.ts`.
- **Rollback:** drop the function; the button then shows the general error.

## 2026-12-06 — Stock moves with a sale; tools switched on for HiTrace Solutions

- **Owner's word:** "make stock move with a sale", and "make all these feature hidden. turn on for onlye hitrace when pushed to production".
- **Why a second function and not a changed one:** `rpc_create_sale` is the most used write in the app and older copies of the app on phones call it. `rpc_create_sale_with_items` calls it unchanged and then moves the stock in the same database transaction, so a sale keeps every rule and stays idempotent on its operation id. A sale with no items is still sent to `rpc_create_sale`.
- **A sale is never refused because of stock.** The book's stock can be wrong (nobody counted), and a sale saved offline must not fail later because an item was removed. So: fewer on the shelf than sold stops at zero; a removed item, another shop's item, or a shop whose Stock tool is off is passed over. Do not turn these into errors. Only a malformed list is refused, before anything is saved.
- **Undo:** trigger `transactions_return_stock` gives back exactly what the sale's own `sold` rows took, as `undone` rows, whichever function reversed the sale. "Sold in the last 30 days" subtracts them.
- **Screen:** `SaleItems.vue` on both sale forms, closed by default, whole pieces only, never more than the shelf holds. With no description typed, the items become the description ("2 × Rice 5 kg").
- **Trade-off:** items have no price, so the amount is still typed. Part pieces (2.5 kg) are sold with the Stock screen's own Sold button.
- **Verification:** `supabase/tests/0035_stock_with_sale.test.sql` (19), `src/features/sales/__tests__/items.spec.ts`, and the test "a sale that says what was sold" in `e2e/plus-tools.spec.ts`.
- **Rollback:** drop the trigger and the function; the app then needs `SaleItems.vue` removed from `AddSaleView.vue`. The column and the `undone` rows can stay.
- **HiTrace Solutions (cloud):** all eight features were switched on for that one shop on 2026-12-06 by a direct insert into `business_features`, because an agent cannot sign in as an admin (ADR-011). Eight `feature.set` rows were written to `audit_events` with no actor and a note saying so. No other shop has a feature on. To switch one off, use the shop's panel in the Admin console.

## 2026-12-05 — Eight early features, hidden until the team switches one on (ADR-015)

- **Owner's word:** "build 1-8 and hide for now. we will activate for some business only", then "test locally with companies and review their flows and ease of use". The owner was away; every choice below is the agent's and is listed in ADR-015 for the owner to confirm.
- **How:** migrations `20261213000100_early_features.sql` (the switch), `20261213000200_collect_and_branding.sql` and `20261213000300_oversight_stock_statement.sql`. Screens in `src/features/tools/`, reached from **Plus tools** on Home and in Settings, which appear only when a tool is on. The switches are in the shop panel of the Admin console (`ShopFeatures.vue`), for an admin with the right `plus`.
- **Why a tool needs both the switch and Plus:** see ADR-015. Do not drop either half.
- **Why `assert_feature` is in every function:** the route guard and hidden links are not a control. A person who types the address or calls the function gets `AZ_FEATURE_OFF`.
- **Why a failed "which tools are on" call is not remembered:** `features.ts` asks again on the next screen. Remembering "none" hid every tool until a reload after one dropped request.
- **Why the reminder opens the WhatsApp window before the link is made:** a phone blocks a window opened after a wait. Same pattern as `DocumentView.vue`.
- **Found in the phone walk-through and changed:** the lender's table ran off the side of a phone (now one card per month below 640 px); months before the shop began were rows of zeros (left out); the owner's day figures sat under the count form (figures first, and the form shows on today only); "Owing since … (0 days)" (now "Owing since today"); six colour circles wrapped to two rows (one row); the week's best day is named by weekday.
- **Known and left:** a debt made today counts as "to remind today" until the first reminder. Stock did not move with a sale (it does since 2026-12-06, see above). The Twi wording is a machine translation.
- **Checked:** SQL 34 files, 848 tests (`0034_early_features` 68); unit 44 files, 289 tests; lint, type-check, build; `e2e/plus-tools.spec.ts` 9 tests on phone and computer sizes with accessibility checks.
- **Not deployed.** The three migrations are local only. Push them (dry run, owner's go-ahead) before `main` is built from a commit that holds this work. Until then a site with this code shows no tool: the missing function simply answers "none".
- **Rollback:** switch the features off for every shop (`delete from business_features`), or drop the three migrations in reverse order; nothing else in the app reads the new tables except `document_payload`, which adds a `branding` key that older code ignores.

## 2026-12-05 — An account manager with admin rights sees only their own shops

- **Owner's word:** "managers see only shops under them or tagged to them". This closes the trade-off noted in the entry below (an admin right used to cover every shop).
- **How:** migration `20261212000100_manager_admin_scope.sql`. `admin_own_shops_only()` is true for an admin who is not a superadmin and has a row in `account_managers` (active or not). `admin_sees_shop(id)` is checked in both shop lists, in `rpc_admin_open_business`, in the Plus, payments and status switches, and inside `has_support_access` and `has_support_edit`. The dashboard, the overview and both accounts lists refuse a limited admin. `rpc_admin_whoami` and `rpc_admin_list_admins` carry `own_shops_only`; the console drops Overview and Accounts and opens on Shops.
- **Why no switch for it:** one rule is easier to hold in the head than a setting per person. Someone who must see every shop should not be an account manager, or should be a superadmin.
- **Why a turned-off manager stays limited:** switching a manager off stops new shops and earnings; it must not widen what they see.
- **Why the check is also in `has_support_access`:** a shop stays open for two hours. Without it a manager would keep reading a shop for up to two hours after it was moved to someone else.
- **Not narrowed:** rights that are not about one shop. A manager given `billing` could still set prices and codes for everyone; the guide says not to give it.
- **Changed test:** `0032_plus_switch` now tags the shop to the manager before the manager switches its Plus.
- **Checked:** SQL 33 files, 780 tests (`0033_manager_admin_scope` 24); unit 43 files, 282 tests; lint, type-check, build.
- **Deployed on 2026-12-05 at the owner's request:** migration pushed after a dry run that listed only it; cloud and live site read back.

## 2026-12-05 — Azaria Plus switched for one shop by the team; account managers may hold admin rights

- **Owner's decisions, asked and answered on 2026-12-05:** "Team only" may switch Plus for a shop, "On and off" (so the team can also give Plus without payment), and then: "about the account managers, it should be a right we can give them to do admin tasks". These amend ADR-010 and ADR-013; both amendments are written there.
- **How:** migration `20261211000100_plus_switch.sql`. Table `business_plus_switches`; `has_plus` and `rpc_billing_status` read it first; `rpc_admin_set_business_plus(business, 'on' | 'off' | 'default', reason)` needs the new right `plus`; the shop lists carry `plus_mode`. The shop panel in the Admin console has the control; the shop's Azaria Plus screen says the team set it and sells nothing meanwhile.
- **Why a new right and not `billing`:** so the owner can give exactly this to a person (an account manager, a field helper) without also giving them prices and discount codes.
- **Why account managers get no power of their own:** the owner asked for "a right we can give them". Nothing was added to the account-manager role; a superadmin adds the same person to the team with chosen rights. This keeps ADR-013's separation (two tables) and ADR-011's rule that only a superadmin sets rights.
- **Trade-off the owner should know:** an admin right covers every shop. A person with `plus` can give Plus to any shop, not only shops they brought. It earns them nothing (no payment, no share) and is audited with a reason, but it is free Plus. Limiting the right to a manager's own shops was built later the same day (entry above).
- **Off wins over everything:** a shop switched off has no Plus even while payments are off for everyone. Do not "fix" this; it is the point of the off switch.
- **Checked:** SQL 32 files, 756 tests (`0032_plus_switch` 21; `0016` now expects five rights for a superadmin); unit 42 files, 279 tests (two unrelated date and money tests timed out in the full run under load and passed alone); Playwright 82 of 82 (three failed under load in the full run and passed on a rerun with two workers); lint, type-check, build.
- **Deployed on 2026-12-05 at the owner's request:** `20261211000100` pushed after a dry run that listed only it; cloud read back; live site read back. No browser test covers the control (the support console specs need a local platform admin).

## 2026-12-05 — Password change, security review, voice off by default

- **Password (owner's report: "anyone is able to change password without confirmation"):** Profile changed a password with only an open session, so a person holding an unlocked phone could lock its owner out. Now the current password is required, checked by the auth server (`require_current_password`) and by the app; other sessions are signed out afterwards. The reset link from an email is exempt on purpose. Do not remove the server setting and keep only the app check: the app check can be skipped by calling the API.
- **Cloud needs the dashboard:** auth settings are not migrations. Until the owner switches "require current password" on in the cloud dashboard, the live site still asks for it and verifies it by signing in, but the server alone would not refuse a direct API call.
- **Hardening migration `20261210000100`:** see `docs/SECURITY.md`, "Review of 2026-12-05". The revoke of direct `UPDATE` on `businesses` is deliberate; `0003_rls` now expects a refusal where it used to expect "runs and changes nothing". Rollback would reopen a write path with no validation of the time zone.
- **Retry reuses the operation id (`operationId.ts`):** the time of the entry is left out of the match because several screens stamp "now" at each tap. Trade-off: after a write that got no answer, an identical entry made on purpose within 15 minutes is treated as the retry; once any answer arrives the next one is new.
- **Voice (owner's word: "do not turn on voice for normal users ... let it be activated under Plus"):** reading aloud is off for everyone until a person switches it on in Settings, in the Azaria Plus group. The switch needs Plus. The speakers on the Azaria Plus screen and in the tour stay, as samples of what Plus gives. The earlier on-by-default key (`listenOff`) is ignored.
- **Checked:** SQL 31 files, 735 tests; unit 41 files, 276 tests; Playwright 82 of 82; lint, type-check. On the local auth server: a change with no current password and with a wrong one is refused, the right one is accepted, and a reset-link session sets a new password without it.

## 2026-12-05 — Deposits paid ahead (ADR-014) and a limit on earning months (ADR-013)

- **What:** migrations `20261209000100_deposit_kinds.sql` (two entry kinds, alone because Postgres will not use a new enum value in the transaction that adds it), `20261209000200_deposits.sql` and `20261209000300_earning_months.sql`. Screens: the over-payment questions gain "Keep the extra as a deposit"; "Paid ahead" on the customer list, the customer page and the payment screen; "Customers paid ahead" on Home; a months field in the account-manager rules; the rule and each shop's last earning day on the manager's page.
- **Why a deposit is refused while the customer owes (`AZ_PAY_DEBT_FIRST`):** so one customer never shows a debt and a deposit together in normal use. Do not relax it; the payment screen already pays the debt first and keeps only the extra.
- **Why a trigger uses the deposit, not the sale function:** every way a debt is created (online sale, sale sent later from the offline queue, a future function) then behaves the same, and the browser never decides how much is used.
- **Why a sale paid from a deposit cannot be undone first (`AZ_DEPOSIT_USED`):** undoing the sale alone would leave a "Paid from deposit" entry pointing at a debt that no longer exists, and the deposit would stay spent. Undo that entry first.
- **Undoing a payment now reopens the debt.** `rpc_reverse_transaction` is extended in place (the same pattern loans used for the dashboard). Before this, the money went back but the debt stayed "paid": a real fault, found while building deposits. Rollback would bring the fault back.
- **Two entries for one over-payment:** the payment and the deposit are saved one after the other. If the second fails, the screen is left with nothing owed and the extra as the amount, so trying again cannot save the payment twice.
- **The functions extended in place** (`rpc_reverse_transaction`, `rpc_get_dashboard_summary`, `rpc_report_money_received`, `rpc_get_customer_statement`, `record_commission`, `rpc_admin_list_account_managers`, `rpc_my_account_manager`, `rpc_my_referred_shops`) are read from the live database and changed by text replacement; each block raises an error instead of guessing if the text it expects is gone. On Windows the function text comes back with CRLF, so each block strips `\r` first.
- **Earning months covers every shop, old links too.** ADR-013 had guessed a limit would apply only to shops linked after it. One rule for everyone is simpler to explain, and no share exists on the live site yet. It is empty by default, so nothing changes until a superadmin types a number. The older three-value save function is kept and leaves the limit alone, so a phone on the older site cannot wipe it.
- **Trade-offs:** no receipt for a deposit; deposits are not in "Download all my data"; a deposit only pays a sale recorded as not paid (or part paid) under the customer's name, not a cash sale; recording a deposit needs a connection, as recording a payment does.
- **Checked:** SQL 30 files, 719 tests (`0029_deposits` 41, `0030_earning_months` 17, two more in `0016`); unit 40 files, 268 tests; `e2e/deposits.spec.ts` on phone and computer; lint and type-check.
- **Read aloud switch (owner's word, 2026-12-05: "voice listening goes under plus"):** the speaker buttons were already shown only with Plus; they now also have an on/off switch in Settings, in the Azaria Plus group. On by default, so nothing changes for a shop until someone switches it off; kept per person on the phone beside the easy-mode choice (`listenOff` in `azaria.easy.<userId>`). The speakers on the Azaria Plus screen and the tour stay, because they show what Plus gives. Easy mode's switch was left under This phone; the owner named only the voice.
- **Deployed late on 2026-12-05 at the owner's request:** the three migrations were pushed after a dry run that listed only them, the cloud database was read back, and the live site carries the new wording. No deposit has been recorded on the live site yet.

## 2026-12-05 — Easy mode, listen, Undo, the tour; QR code and statement for account managers

- **What:** phases 3 to 5 of the Azaria Plus plan and the two account-manager items. Details and every difference from the plan are in "What was built: phases 3 to 5" at the end of `docs/superpowers/plans/2026-11-23-azaria-plus-easy-mode-paystack.md`. Also, at the owner's word during the session: "People and phones" is called **Staff** and sits inside Shop details; Privacy opens from About.
- **Why Undo is owner and manager only:** it calls `rpc_reverse_transaction`, which has always refused staff, and the Staff page tells owners "Staff cannot undo an entry". A staff-only void window would let a cashier take a sale back after pocketing the cash. Do not add one without the owner's agreement.
- **Why easy mode is off by default and kept on the phone:** payments are off, so every shop counts as having Plus; on by default would have changed Home for every new shop on the live site. It is per person because an owner and a helper may want different screens. Trade-off: the choice does not follow a person to a new phone.
- **Why Twi has no voice:** no phone ships one and the plan forbids the machine voice. The speaker shows switched off, with the reason, until clips are recorded.
- **Why the speaker is not on daybook rows:** a row is a link; a button inside a link fails the accessibility check (axe caught the same fault on the easy sale screen, where the speaker now sits beside the amount button).
- **Nothing leaves the phone:** speech uses the phone's own voice and the QR code is worked out in the browser (`qrcode-generator`, the one new dependency). No database change.
- **Checked:** unit 39 files, 260 tests; Playwright 78 of 78 (six needed a second run with fewer workers: shop set-up timed out while every test ran at once); lint, type-check, build.
- **Not done:** a real Android phone in each language, online and offline; Twi recordings; the market field test. Deployed on 2026-12-05 at the owner's request; the new wording was read back from the live site.

## 2026-12-05 — Errors are told in our own words

- **What:** `src/utils/errorMessage.ts` (`errorKey`), used on sign-in, sign-up, password reset, Profile password, set-up and the quick customer form. New sentences `auth.wrongLogin`, `auth.samePassword`, `auth.weakPassword`, `auth.badEmail` in three languages. The offline queue no longer stores an error's text.
- **Why:** a person signing in saw "Failed to fetch" with the database's address in brackets. Six screens printed `e.message` as it came.
- **Checked:** unit 34 files, 200 tests; browser `sign-in-errors`, `onboarding`, `settings-and-reports` 22 of 22; lint, type-check, build.
- **Deployed:** 2026-12-05, with the five pending migrations, at the owner's request; the new sentence was read back from the live site.

## 2026-12-01 — Automated accessibility checks

- **Why:** the app had no accessibility checks; traders include people with weak eyesight and cheap, dim screens.
- **How:** `@axe-core/playwright` 4.10.2 (dev only, pinned) and `e2e/accessibility.spec.ts`, which fails on serious or critical WCAG 2.1 A/AA problems on the landing page, a customer link, Home, both forms, customers, reports and business settings. Fixed what it found: the landing language picker had no name; grey card numbers and footer text were too faint (`slate-400` to `slate-500`); white text on the Home account rows was too faint (rows now `brand-800`).
- **Limits:** axe finds perhaps a third of problems; it is a floor, not a screen-reader test.
- **Verification:** 4 of 4 (both screen sizes); full Playwright 40 of 40.

## 2026-12-01 — The installed app offers new versions ("A new version is ready")

- **Why:** the service worker was set to `registerType: 'prompt'` with no prompt. A new version downloaded and then waited until every Azaria window was closed, which on a phone can be days, so fixes (including today's removal of the public fake-receipt page) could reach installed apps late.
- **How:** `src/lib/pwa/update.ts` registers the worker with `onNeedRefresh` and checks for a new version hourly and whenever the app comes back into view; `UpdateBanner.vue` (in `App.vue`) shows "A new version of Azaria is ready" with Update and Later. Update switches to the new worker and reloads. Nothing reloads by itself, so nobody loses what they are typing; entries saved offline (IndexedDB) are kept.
- **Checked on the live site at the same time:** the current worker installs, activates, controls the page and opens the app offline (an earlier quick check that said otherwise was wrong: it gave up before activation).
- **Verification:** on a production build served locally, a second build was published under an open page: the banner appeared, Update applied it, and no worker was left waiting. `UpdateBanner.spec.ts` (2). Unit 116 PASS; Playwright 36 of 36.

## 2026-12-01 — Dates are counted in the shop's time zone

- **Why:** a new browser test (reports) failed on a machine set to UTC-7: the sale was filed by the database under the shop's date (`occurred_at at time zone businesses.timezone`, Accra: 1 December), while the report defaulted to the phone's month (November). Home ("today", "this week"), the daybook's Today/Yesterday, reports and account statements all used the phone's zone.
- **How:** `src/utils/dates.ts`: `localDate`, `startOfMonth`, `startOfWeek` and `friendlyDate` take an optional IANA zone (unknown names fall back to the phone's date); new `addDays` does calendar arithmetic in UTC. The four screens pass `business.current?.timezone`. The admin console's shop list keeps the phone's zone (it lists many shops).
- **Benefit:** the screens agree with the books for anyone, anywhere, around midnight.
- **Trade-off:** none for Ghanaian phones (Accra is UTC+0 with no daylight saving); the change matters for travelling owners, support staff abroad, and future markets.
- **Verification:** `dates.spec.ts` (5 cases, fixed moments across Accra, Denver and Auckland); `settings-and-reports.spec.ts` passes on the UTC-7 machine that exposed it. Unit 114 PASS; Playwright 32 of 32.

## 2026-12-01 — Fixes from the Supabase advisors

- **Why:** the security and performance advisors on the cloud project flagged a callable trigger function, foreign keys used in joins without a leading index, and RLS policies that re-read the user per row.
- **How:** `20261201000300_advisor_fixes.sql`: revoke EXECUTE on `handle_new_user()` from anon and authenticated (revoking from PUBLIC alone left Supabase's own grants); indexes on `money_movements(money_account_id)`, `documents(transaction_id)`, `transactions(reverses_transaction_id)` and `transactions(category_id)`; `profiles` policies use `(select auth.uid())`.
- **Left as is, on purpose:** the 57 "signed-in users can execute a SECURITY DEFINER function" warnings are the app's RPCs, each checking membership or admin rights; tables with RLS and no policy are closed on purpose (reached only through functions); the other unindexed keys are `created_by`-style columns never joined on. Leaked-password protection is an Auth setting for the owner (Authentication, then Passwords, in the Supabase dashboard).
- **Verification:** `0023_advisor_fixes.test.sql` (7); SQL 23 files, 433 PASS; Playwright 22 of 22 (sign-up runs through the trigger).
- **Rollback:** drop the four indexes; the revoke and policy change are safe to keep.

## 2026-12-01 — Customer share links for documents (Azaria Plus)

- **Why:** the owner asked for a secure link a customer can open, under Azaria Plus. The earlier public page (`092aaac`) showed made-up receipts for guessable numbers; this design must not.
- **How:** migration `20261201000200_document_share_links.sql`: `document_shares` (no grants, one active link per document), 22-character codes from `gen_random_bytes(16)`, `rpc_share_document` (owner, manager or staff; needs `has_plus`; returns the active link if one exists), `rpc_stop_sharing_document` (never needs Plus; final), `rpc_get_document_share`, and `public_get_shared_document` (the only anon function; display fields only, no ids). App: `/r/:token` (`SharedDocumentView.vue`), a shared `DocumentCard.vue` and `useDocumentDisplay.ts` so the shop's and the customer's views cannot drift, a link panel on `DocumentView.vue`, `_headers` noindex and no-referrer for `/r/*`. `stamp`/initials helpers moved to `documentText.ts` so screens that need them do not load pdf-lib.
- **Benefit:** a customer gets the real document from the domain, which is harder to fake than a screenshot; nothing can be found by guessing.
- **Trade-off:** links do not expire by themselves (owner's choice); the shop stops them. A link keeps working if Plus lapses. Guessing is not rate-limited, but 128 bits makes it pointless.
- **Verification:** SQL `0022_document_share_links.test.sql` (25), suite 22 files, 426 PASS. Playwright `share-link.spec.ts` (stranger sees the document and the PDF; made-up codes and a stopped link show nothing). Unit 109 PASS. Playwright 20 of 20, three runs in a row.
- **Rollback:** drop the four functions and the table; the app hides the link panel when `rpc_get_document_share` fails.

## 2026-12-01 — Documents take the approved look from the `receipt` branch, without its made-up data

- **Why:** the owner approved the look of 404kernel's `receipt` branch and asked to drop the Print button, keeping Download PDF and WhatsApp.
- **How:** `DocumentView.vue` and `pdf.ts` now follow that look (teal ribbon, number tag, dashed rules, faint title watermark, amount in a dark card or band, centred footer). Kept from design A and the fixes before it: shop initials instead of the Azaria logo, the stamp from `paymentState()` (never "paid" unless nothing is owed), the tick only when paid, `Paid into`, the shop phone, and no stand-in data. No Print on the document or the provisional receipt.
- **Verification:** unit 109 PASS, Playwright suite PASS; a real part-paid invoice and a paid receipt were made in a browser and both PDFs read back.

## 2026-12-01 — Provisional receipts while offline: never a number, real receipt after sync

- **Why:** a trader with no network still needs something to hand over. The earlier attempt (`092aaac`) gave offline receipts random numbers kept only in the browser, which are not in the books and can repeat.
- **How:** a new Dexie table `provisional_receipts` (database version 2, additive) keyed by the sale's `clientOperationId`. `CreateReceiptView` writes the provisional receipt before queuing the sale (so a fast sync cannot miss it) and removes it if the sale goes straight to the books. `syncAll` issues the real receipt with a stored `receiptOperationId` right after that sale syncs (idempotent on retries); a failure marks `issueFailed` and never undoes the sale. `ProvisionalReceiptView` (behind sign-in) shows it in design A with a "Provisional" label, "Number: given after sync" and a printed note, plus where things stand and a link to the numbered receipt once ready. The form preloads the page while online and falls back to the "saved on this phone" note.
- **Benefit:** something to hand over offline, with no number that is not in the books.
- **Trade-off:** provisional receipts live only on that phone and browser. No PDF until numbered (share and print only). Only "Receipt, Paid now" makes one; a plain sale saved offline does not.
- **Verification:** unit `sync.spec.ts` 4 new cases (issue after sync, not while waiting, failure keeps the sale, untouched sales). Playwright `provisional-receipt.spec.ts` on computer and phone: offline receipt, provisional page, sync, numbered receipt. Unit 109 PASS; Playwright 18 of 18 PASS.
- **Rollback:** revert the commit; the extra Dexie table is harmless if left on phones.

## 2026-12-01 — Documents: design A, shop phone, paid into; no public or made-up documents

- **Why:** the owner chose design A from three mock-ups and asked for "Paid into" and the shop phone. While building it, commit `092aaac` (another contributor, 2026-11-30, already on `main` and live) was found: it made `/documents/:id` public and showed a made-up paid receipt ("RTM Cuisine & Provisions", GHS 5,000) for any id starting RCT- or INV-, and gave offline receipts random numbers kept in browser storage. Anyone could make a paid-looking receipt on azariabooks.com.
- **How:** `092aaac` undone in the router and both create screens; `DocumentView.vue` rewritten (design A, no fallback: a load failure shows an error). Migration `20261201000100_shop_phone_documents.sql`: `businesses.phone` (contacts' phone rule), `rpc_set_business_phone` (owner or manager, idempotent, audited, no direct column grant), and `document_payload` gains `business_phone` and `paid_into` (accounts with money coming in for that entry), read at display time so old documents gain them and nothing stored changes. `pdf.ts` redrawn as design A. The app reads the phone apart from the shop list, so it still works if the migration is missing.
- **Benefit:** a document never claims more than the books hold, and cannot be faked on the domain.
- **Trade-off:** the phone shown is today's, not the one at issue time. A receipt cannot be made while offline; the sale is saved and the receipt is made after it syncs.
- **Verification:** SQL 21 files, 401 tests PASS (`0021_shop_phone_documents.test.sql`, 14). Unit 20 files, 105 tests PASS. Playwright 16 of 16 PASS. A real part-paid invoice was made in a browser and its PDF read back.
- **Rollback:** `create or replace` the old `document_payload` from `20261116001500_documents.sql`; `drop function public.rpc_set_business_phone(uuid, uuid, text)`; the column can stay.

## 2026-11-30 — No made-up data when the server fails; Bank and Cheque are switched on per shop

- **Why:** commits on `develop` (2026-11-30, "offline mock fallbacks") made every failed server call return invented figures, signed a person in with a fake session when sign-in failed (any wrong password), and issued receipts with random numbers kept only in the browser. The likely cause: Cloudflare preview builds have no Supabase variables, so every call failed there. The landing page also carried invented testimonials. Separately, the owner asked for Bank and Cheque as ways of getting paid, switched on in settings so the money choice stays short.
- **How:** the stores and `api.ts` files were restored to their `a33661d` versions; the wider desktop layout was kept and scoped to `.app-main > section|form`. Testimonials and claims such as "zero data loss" were removed. New migrations `20261130000100_cheque_account_type.sql` (enum value alone, as Postgres requires) and `20261130000200_payment_methods.sql`: `rpc_set_payment_method` (owner or manager, idempotent, audited) turns a bank or cheque money account on, reuses the old one if it existed, and refuses to turn one off while it holds money (`AZ_ACCOUNT_HAS_MONEY`).
- **Documents (commit `1ef456f`, also another contributor):** the new receipt design stamped every document "PAID IN FULL", watermarked it "AZARIA VERIFIED", printed "Cash / Mobile Money", "Walk-in Customer", a stand-in description, an "Auth Ref" and a fake barcode. The design stays; `paymentState()` in `pdf.ts` now decides the stamp from `status`, `received_minor` and `outstanding_minor`, and every made-up line is gone. A document a customer can show in a dispute must never claim more than the books hold.
- **Benefit:** a trader never sees someone else's numbers or a receipt that is not in the books. Turning an account off can never hide money from "money available".
- **Trade-off:** a failed call shows an error instead of a page that looks full. A sale queued offline into Bank fails to sync if Bank is turned off before it syncs (the balance check cannot see the queue). Preview builds still need Supabase variables (a local or staging project, never production data) to be useful.
- **Verification:** SQL suite 20 files, 387 tests PASS (`0020_payment_methods.test.sql`, 17). Unit 20 files, 100 tests PASS. Playwright 14 of 14 PASS (computer and phone). Phone-size screenshots of Add, both forms and Business settings.
- **Rollback:** revert the two migrations' functions with `drop function public.rpc_set_payment_method(uuid, uuid, text, boolean)`; the `cheque` enum value cannot be dropped but is harmless unused.

## 2026-11-23 — Only the server can turn Azaria Plus on; discount codes are never listed

- **Why:** the owner asked for Paystack payments, then discount codes that a super admin gives out as a percentage, for a period or for ever. A payment system that trusts the browser, the return address or an unsigned webhook can be made to give Plus for nothing.
- **How:** `20261123000100_billing.sql` and three Edge Functions (ADR-010). The owner opens a payment with `rpc_billing_start_payment`; the price and discount are set there. `billing_apply_payment` is granted to the service role alone and is called only after Paystack's verify call. The webhook checks the signature before parsing. Discount codes have no grants; `billing_find_discount` gives one answer for every kind of bad code. A 100% code skips Paystack and is applied inside the same owner-only function.
- **Benefit:** a forged webhook, a changed amount, a replayed event and a made-up return address all do nothing. Support can give a shop a discount but cannot touch its books or grant Plus by hand.
- **Trade-off:** no automatic renewal; the owner pays again each period. Refunds do not shorten Plus. Discount guesses are not rate limited. Prices are changed with SQL. The owner's reading of "for a period or for ever" was taken to mean how long the code works; if it should mean how long a shop keeps the discount after first using it, the code table needs a per-shop redemption row.
- **Verification:** `0018_billing.test.sql` (53), two added refusals in `0016_support_access.test.sql`, `paystack.spec.ts` and `billing.spec.ts` (16), a local run of the functions with a dummy key, and a phone-size browser run. No payment has been made against Paystack, test or live.
- **Rollback:** remove the Settings link and the two routes; the tables can stay empty.

## 2026-11-22 — Text is cleaned in triggers as well as in the browser

- **Why:** the owner asked that all input be safe from injection and stored as text. The browser can be bypassed with a forged request, so the database must clean too.
- **How:** `20261122000300_text_safety.sql` adds `clean_text` and a BEFORE trigger on each table with free text. It removes control, zero-width and direction-override characters and nothing a person can see. It adds a phone format check and length limits, as NOT VALID so existing rows are untouched. In the browser, `callRpc` runs `cleanPayload` on every write.
- **Benefit:** the same rule holds for the app, a forged request and the SQL console. Quotes, angle brackets and equals signs are left alone, because the defence against injection is parameters and escaping, not deleting characters.
- **Trade-off:** a legitimate zero-width joiner in a name would be removed. A new free-text column needs its own trigger line.
- **Verification:** `0017_text_safety.test.sql`, 26 assertions; `safe.spec.ts`, 9 tests; browser run with a hostile customer name.
- **Rollback:** drop the triggers and constraints in a new migration.

## 2026-11-22 — The guides are Markdown files in docs/, read by the app

- **Why:** the owner asked for a user guide and an admin guide inside the app. The shared library's convention is one guide file per audience with a translated copy that has the same headings.
- **How:** `docs/USER_GUIDE.md`, `docs/ADMIN_GUIDE.md` and their `.fr.md` copies are imported as raw text and parsed by `src/features/guide/markdown.ts` into plain data. No HTML from a file reaches the page.
- **Benefit:** one copy of each guide, readable on GitHub and in the app, available offline after first use.
- **Trade-off:** the parser supports headings, paragraphs, lists, simple tables and bold only.
- **Verification:** `guide.spec.ts` checks that each French copy has the same sections and block types as the English one, and that each guide names the features it must cover.
- **Rollback:** remove the route and the Profile links.

## 2026-11-22 — Twi was translated by an AI and needs a native speaker

- **Why:** the owner asked for Twi. No native speaker reviewed it.
- **How:** `src/i18n/tw.json` has every key. Dates and numbers in Twi use Ghana's English formats because browsers have none for Twi. The guides fall back to English with a note.
- **Trade-off:** some words may read unnaturally or be wrong. Product terms such as Mobile Money, PDF, Excel and invoice are left as traders say them.
- **Verification:** key-completeness check; Home rendered in Twi in a browser.
- **Rollback:** remove `tw` from `SUPPORTED_LOCALES`.

## 2026-11-22 — `is_member` has a read-only door for support, and writes must name roles

- **Why:** the owner asked for super-admin provisions. The spec forbids automatic access to an entrepreneur's finances, so support access is by the owner's consent, time-limited and read-only (ADR-009).
- **How:** `is_member(business_id)` also returns true for a platform admin with a live grant, but only when called without roles. All 16 places that call it without roles are reads. Every write passes roles.
- **Benefit:** support can see what the owner sees without a second set of read functions, and cannot write by construction.
- **Trade-off:** a future write that calls `is_member` or `assert_member` without roles would open to support. `0016_support_access.test.sql` tries a sale, a reversal, owner money, an export, a customer insert and a shop rename as support and expects each to be refused. Add the new write to that test.
- **Verification:** SQL suite PASS, 16 files, 210 tests. Browser run: no access before the grant, read-only view with a banner after it, "You do not have permission" on a sale, access gone after the owner stopped it, an ordinary owner sent away from `/support`.
- **Rollback:** re-create `is_member` from `20261116000200_rls.sql` in a new migration and drop the two tables.

## 2026-11-22 — The shop list asks only for the signed-in person's own memberships

- **Why:** found while testing support access. Row security lets a support person with a live grant read a shop's membership rows. The app listed every membership row it could read, so it showed that shop as the support person's own, with the owner's role. The database still refused writes; the screen was wrong.
- **How:** `useBusinessStore.load()` filters `user_id = <signed-in user>`, and returns no shops when nobody is signed in.
- **Benefit:** a person's role always comes from their own membership.
- **Trade-off:** none known.
- **Verification:** two new unit tests in `src/stores/__tests__/business.spec.ts`; browser run shows no Add or Edit buttons in the support view.
- **Rollback:** do not remove the filter while ADR-009 stands.

## 2026-11-22 — Excel files are written by hand, with no spreadsheet library

- **Why:** the owner asked for PDF or Excel instead of CSV. Spreadsheet libraries are several hundred kilobytes; phones on slow networks pay for that.
- **How:** `src/utils/xlsx.ts` writes the six XML parts of a workbook into an uncompressed ZIP (about 200 lines). Text is stored as inline strings.
- **Benefit:** no new dependency, no formula injection, numbers stay numbers.
- **Trade-off:** one sheet, two fonts, two number formats. Anything richer needs a library.
- **Verification:** Excel 16 opened two downloaded files, read the right rows, and reported the total cell as a number in bold. 9 unit tests.
- **Rollback:** delete the file and the Excel button.

## 2026-11-22 — Daybook rows read movements with the entry, one request per page

- **Why:** the daybook must show money in and money out, the customer and the account.
- **How:** `getDaybook` embeds `contact` and `money_movements(money_account)` in the same keyset-paged select, capped at 100 rows.
- **Benefit:** one round trip per page, no per-row requests.
- **Trade-off:** each row carries its movements (one or two).
- **Verification:** browser run on the demo shop; `e2e/daybook.spec.ts` and `e2e/collection.spec.ts` pass.
- **Rollback:** remove the embedded fields; `EntryRow` then shows the plain amount.

## 2026-11-22 — Content Security Policy names the Supabase host

- **Why:** the spec asks for a CSP. A policy that allowed any host would not stop a injected script from sending shop data elsewhere.
- **How:** `public/_headers` limits scripts to the site and network calls to the site plus `zqxmlgeqvrmbczjsurtj.supabase.co` (https and wss).
- **Benefit:** injected code cannot load from, or post to, another origin. The app cannot be framed.
- **Trade-off:** changing the Supabase project, or adding any third-party script, font or API, needs a matching change in `public/_headers`. The symptom of forgetting is a blank or broken screen with a CSP error in the console.
- **Verification:** production build served locally with the policy on 2026-11-22; three screens, service worker and a Supabase sign-in call worked with no violation.
- **Rollback:** remove the `Content-Security-Policy` line from `public/_headers`.

## 2026-11-22 — `npm run build` was failing its type-check

- **Why:** three type errors (test `lib` setting, the i18n instance type, a report filter type) made `npm run build` exit non-zero. Cloudflare runs that command, so the first deploy would have failed.
- **How:** `tsconfig.vitest.json` lists `ES2022` and DOM libs; `createI18n` is typed as composition mode; the report filter is typed `Record<string, string>`.
- **Verification:** `vue-tsc --build` clean, `npm run build` exit 0, unit tests 31 passed.
- **Rollback:** n/a.

## 2026-11-22 — Local `.env` stays on the local stack after the cloud project was linked

- **Why:** the Playwright tests and manual dev sign-ups create throwaway users and shops. In the cloud project they would sit beside real traders' data.
- **How:** `.env` keeps the local values. The cloud URL and publishable key are set as Cloudflare Pages variables (a commented copy sits in `.env`). On 2026-11-23 `.env.cloudflare` and `.env.production.local` were merged into `.env`, so a local `npm run build` now also targets the local stack. The CLI needs `--remote` to touch the cloud database.
- **Benefit:** no test or dev session can write to the cloud project by accident.
- **Trade-off:** trying the app against the cloud database needs a production build, or a deliberate temporary env override.
- **Verification:** on 2026-11-22 an anonymous REST request to nine cloud tables, including `audit_events` and `documents`, returned 401 with code 42501. `migration list --remote` showed 15 of 15 matching.
- **Rollback:** copy the two values into `.env`. Not recommended while tests run from the same checkout.

## 2026-11-17 — An invoice or receipt is a paper, not a second sale

- **Why:** a trader needs a bill or a proof of money received they can hand over as a PDF. That paper must not add another sale or another payment.
- **How:** `rpc_issue_document` copies the amounts from an existing posted sale or collection, assigns INV- or RCT- numbers, and stores the paper. The PDF is built in the browser from that row. Reversing the entry marks its papers `void`.
- **Benefit:** Download PDF gives a file named like `INV-0001.pdf`. Tapping the button twice does not create a second number.
- **Trade-off:** a sale or expense saved offline has no PDF until it syncs. A receipt needs money received on that entry. Photos of paper receipts are still not in the app.
- **Verification:** `npx vitest run src/features/documents/__tests__/pdf.spec.ts` PASS, 3 tests. `npx supabase test db supabase/tests/0014_documents.test.sql` PASS, 18 tests. The migration is applied on the local database.
- **Rollback:** drop `rpc_issue_document`, `rpc_get_document`, `documents`, and `document_counters`, and remove the Add menu links.

## 2026-11-16 — Local Supabase ports sit above the Windows reserved range

- **Why:** Windows on this machine reserves TCP 54323–54422. Supabase's Studio, mail, and analytics ports are inside that range, so `supabase start` failed before the API came up.
- **How:** `supabase/config.toml` moves Studio to 54423, mail to 54424, the pooler to 54429, and analytics to 54427. Analytics stays off because the app does not use it. The start command excludes Studio, storage, realtime, and the other unused containers, and it is run as `node_modules\.bin\supabase.cmd` so npm does not eat `-x`.
- **Benefit:** the database, auth, and API start, and the SQL suite can run.
- **Trade-off:** a machine without that reserved range still uses the higher ports. Analytics logs are not collected locally.
- **Verification:** `supabase test db` PASS, 13 files, 134 tests.
- **Rollback:** put the ports back to 54323–54329 and set analytics `enabled = true`.

## 2026-11-16 — The app mark is the furnace tile

- **Why:** the name Azaria comes from Azariah in Daniel, who stood in the fire and was not burned. The owner chose the tile: a teal square, the letter A, and the flame in the opening.
- **How:** `BrandMark.vue` and `public/favicon.svg` use that drawing. The home-screen PNGs fill the square with the same teal so the phone mask does not leave empty corners.
- **Benefit:** the sign-in screen, the phone header, and the installed icon are the same mark.
- **Trade-off:** the other two furnace drawings (a plain A, and a rounded A) stay in `src/assets/brand/` and are not used on screen.
- **Verification:** looked at the welcome screen and the icon files in the browser. No automated test.
- **Rollback:** remove `BrandMark` from the auth layout, the side navigation, and the page header, and point the icon links back at a plain favicon.

## 2026-11-16 — A shop roster is a person plus a phone, admin or not

- **Why:** the people using Azaria are local traders and small informal shops. After creating an account they need to add who uses which phone, without role names like manager or viewer.
- **How:** `shop_people` stores the name, the phone, and the role. The role is `staff` or `manager`. Staff is the default. Only the owner can choose manager, which the screen calls Admin. A staff member cannot add people. Signing in is still `business_memberships`; the roster does not by itself create a login.
- **Benefit:** the setup screen is one form: person, phone, admin or not, then "Go to my shop".
- **Trade-off:** a helper listed here cannot open the app until they have their own sign-in. The screen does not pretend otherwise.
- **Verification:** `supabase/tests/0013_shop_people.test.sql` (not run).
- **Rollback:** drop `rpc_add_shop_person`, `rpc_list_shop_people`, and `shop_people`.

## 2026-11-16 — The last active owner cannot be removed or demoted

- **Why:** a business with no owner cannot invite a replacement or export its data.
- **How:** `rpc_change_membership` counts active owners and raises `AZ_FORBIDDEN` when the change would leave fewer than one. Only an owner may grant the owner role.
- **Benefit:** staff and managers cannot take ownership, and the shop cannot lock itself out.
- **Trade-off:** transferring ownership needs a second owner first.
- **Verification:** `supabase/tests/0012_membership.test.sql` (not run; the owner asked for the code before any test run).
- **Rollback:** drop `rpc_change_membership` and `rpc_invite_member`. Do not update `business_memberships` from the client.

## 2026-11-16 — A reversal keeps the original row and closes the remaining debt

- **Why:** the daybook must show that a mistake happened, and a credit sale that is undone must not leave the customer owing the money.
- **How:** `rpc_reverse_transaction` is owner/manager only. The original status becomes `reversed`. A new `reversal` transaction posts the opposite movements. Any remaining receivable is closed with a negative allocation and marked reversed, because `v_customer_balances` ignores reversed receivables.
- **Benefit:** cash returns to where it was, the debt drops, and the audit row `transaction.reversed` remains.
- **Trade-off:** staff who typed the entry cannot undo it themselves.
- **Verification:** `supabase/tests/0008_reverse.test.sql` (not run).
- **Rollback:** drop `rpc_reverse_transaction`. Do not delete the original transaction to "undo" it.

## 2026-11-16 — Customer payments settle the oldest debt first and are not sales

- **Why:** a shop owner who is paid later must see the debt fall and the cash rise, without the dashboard counting that money as another sale.
- **How:** `rpc_record_collection` writes a `collection` transaction and a positive money movement, then applies the amount to open receivables ordered by `created_at`, `id`. A payment above the outstanding debt raises `AZ_EXCEEDS_DEBT`.
- **Benefit:** scenario C stays true: money increases, debt decreases, sales total stays the same.
- **Trade-off:** the owner cannot choose which invoice a payment closes. The oldest open debt is always first.
- **Verification:** `supabase/tests/0006_collection.test.sql` (not run yet; the owner asked for the code before any test run).
- **Rollback:** drop `rpc_record_collection` and `rpc_get_customer_statement`. Do not record payments by inserting into `transactions` from the client.

## 2026-11-16 — Local Auth redirects point at the Vite app

- **Why:** sign-up and password reset send `emailRedirectTo` to the page origin (`/login`, `/reset-password`). GoTrue rejects a redirect that is not `site_url` or in `additional_redirect_urls`. The scaffold value was port 3000, so the app on port 5173 could not create a session.
- **How:** `supabase/config.toml` `site_url` is `http://localhost:5173`, and the allow list includes localhost and 127.0.0.1 on 5173 and 4173 for those two paths.
- **Benefit:** local sign-up returns a session and Playwright can finish onboarding.
- **Trade-off:** a restart of the local stack is required after changing this file. Production must set its own site URL; this value is for the local stack only.
- **Verification:** `npx playwright test onboarding --project=chromium`.
- **Rollback:** restore the previous `site_url` only if the local app moves off port 5173, and update the allow list to match.
Protected decisions are listed in `AGENTS.md`; design context is in `docs/architecture/ADR.md`.

## 2026-11-16 — `auto_expose_new_tables = false` and explicit grants

- **Why:** Supabase's cloud default exposes every new public table to `anon` and `authenticated`.
  A forgotten grant would leak a tenant's data.
- **How:** `supabase/config.toml` sets `auto_expose_new_tables = false`; `20261116000200_rls.sql`
  revokes everything from `anon` and grants per table.
- **Benefit:** a new table is invisible until someone writes its policy and grant deliberately.
- **Trade-off:** forgetting a grant shows up as "permission denied" in the app instead of a leak.
- **Verification:** `supabase/tests/0001_schema.test.sql` ("anon has no grants", "every table has RLS");
  `0003_rls.test.sql` cross-business reads and forged inserts.
- **Rollback:** not recommended; if needed, remove the config line and add grants per table.

## 2026-11-16 — Financial tables are not writable through the API

- **Why:** a sale with payment and debt is several rows that must commit together (spec §5.3).
- **How:** no insert/update grants on `transactions`, `money_movements`, `receivables`,
  `credit_allocations`; writes go through `rpc_*` functions with `assert_member` and
  `p_client_operation_id` idempotency.
- **Benefit:** atomic, idempotent, auditable; offline replays cannot double-post.
- **Trade-off:** every new financial operation needs a migration and a pgTAP test.
- **Verification:** `0003_rls.test.sql` ("cannot insert into transactions directly");
  `0004_sale.test.sql` scenario I (replay).
- **Rollback:** none planned; see ADR-002.

## 2026-11-16 — Test helpers use `reset role`, not `set role postgres`

- **Why:** Postgres refuses to change `role` inside a `security definer` function, and
  `authenticated` cannot `set role postgres`.
- **How:** `tests.clear_auth()` is a plain function that runs `execute 'reset role'`.
- **Benefit:** tests can switch between users and back to the superuser in one transaction.
- **Trade-off:** helper block is inlined in each test file (pg_prove runs files independently);
  canonical copy in `supabase/tests/_helpers.inc`.
- **Verification:** `npx supabase test db` passes.
- **Rollback:** n/a.

## 2026-11-23: admin rights, accounts, per-shop payments, admin console, Sentry

- **What:** migrations `20261123000400` to `000700`. Admins open any shop without the owner's consent; rights per admin set by a superadmin; a list of created accounts; a payments switch per shop; an overview. The support console became the Admin console (`SupportConsoleView.vue` is the shell, one panel file per section). Sentry error tracking behind `VITE_SENTRY_DSN`.
- **Why:** the owner will employ a support team and wants them able to see and fix any shop, with himself deciding who may do what (ADR-011, replacing part of ADR-009).
- **How:** `is_member` passes role checks for an admin who has the shop open for changes and holds `edit_shops`. Existing admin functions got their right by swapping one line in place with `pg_get_functiondef` inside the migration.
- **Watch:** an admin working in a shop is not a member, so a function that looks up the caller's own membership row would find none. The sale, reversal and billing paths are tested; others are not.
- **Not done:** two-step sign-in for admins; a Playwright spec; the owner's Sentry DSN.

## 2026-11-23: sign in first, confirm the email later

- **What:** migration `20261123000800_email_confirmation.sql` (table `email_confirmations`, function `rpc_email_confirmation`), `src/features/auth/emailConfirm.ts`, `EmailConfirmReminder.vue` shown from `AppShell.vue`, a code in `supabase/templates/magic_link.html`. Sign-up now says so when the email already has an account.
- **Why:** two people registered on the live site on 2026-11-23, confirmed their email and never got in. The owner chose to let people in first and remind them afterwards; the reminder must never block.
- **How:** with "Confirm email" off Supabase marks every address confirmed, so the app keeps its own record. The code is sent with `signInWithOtp` (never creates an account) and checked with `verifyOtp`; the new session's signed `amr` claim is the proof the database accepts. "Later" hides the reminder for three days per person on that phone.
- **Trade-off:** unconfirmed and mistyped addresses can use the app; see `docs/SECURITY.md`. The code email counts against the sender's hourly limit.
- **Watch:** do not let the browser tell the database an email is confirmed. Do not turn the reminder into a block without the owner.
- **Verification:** `0019_email_confirmation.test.sql` 11 of 11; `emailConfirm.spec.ts` 5 tests; phone-size browser run on the local stack 11 of 11 real checks (the send request was answered by the test because no local mail catcher runs, so no real email was seen).
- **Rollback:** remove `<EmailConfirmReminder />` from `AppShell.vue` and turn "Confirm email" back on. The table can stay.

## 2026-11-24: email links that work in any browser

- **What:** `src/features/auth/emailLink.ts`, a few lines in `src/stores/auth.ts` (`ready`), the router guard, `ResetPasswordView.vue`, and the links in `supabase/templates/recovery.html` and `magic_link.html`.
- **Why:** a live test on 2026-11-24 opened a reset link in a browser other than the one that asked for it. The page showed the email form again. The client uses the PKCE flow, whose secret stays in the asking browser; mail apps and home-screen apps often open links elsewhere.
- **How:** the email carries `token_hash` and `type`; on start the app calls `verifyOtp` with them before reading the session, and the router strips them from the address.
- **Trade-off:** a mail scanner that runs page scripts could use up a link before the person does; they would see "That link is too old" and ask again.
- **Watch:** keep `flowType: 'pkce'`; do not go back to `{{ .ConfirmationURL }}` in these two templates. `confirmation.html`, `invite.html` and `email_change.html` still use it and have the same limit; confirmation is unused while "Confirm email" is off.
- **Verification:** `emailLink.spec.ts` (5 tests); local browser run in fresh browsers: reset link, used link, sign-in with the new password, "Open Azaria" link. Not yet run on the live site.
- **Rollback:** put `{{ .ConfirmationURL }}` back in the two templates; the app code can stay.

## 2026-11-24: shorter set-up, install row in the profile menu

- **What:** `CreateBusinessView.vue` asks only for the shop's name and kind, sends Ghana, GHS and Africa/Accra, and goes to Home. `InstallApp.vue` is rendered by `ProfileMenu.vue`, not `SettingsView.vue`. `e2e/helpers.ts` follows the new path and puts off the email reminder.
- **Why:** the owner reported that people found registering too long and were bored before reaching the books. He chose Ghana only for now; other countries come back later.
- **How:** the three choices were removed from the screen only. `rpc_create_business_and_owner`, `src/utils/locales.ts` and the database still accept every country, so nothing needs migrating to open them again.
- **Trade-off:** a shop outside Ghana gets cedis and Accra time and cannot change them at set-up. The "People and phones" first-visit text in `MembersView.vue` (`?first=1`) is no longer reached from set-up.
- **Verification:** phone-size browser run on the local stack: two fields, straight to Home, shop stored as GH, GHS, Africa/Accra, install row in the profile menu and gone from Settings. The Playwright specs were edited but not run.
- **Rollback:** restore the three `AppSelect` rows and the `members` redirect in `CreateBusinessView.vue`.

## 2026-11-24: on/off switches for payments, and two questions on a payment above the debt

- **What:** new `src/components/ui/AppSwitch.vue`; `PaymentsPanel.vue` and `ShopsPanel.vue` use it; `RecordPaymentView.vue` shows a two-step dialog. Copy in all three language files (Twi unreviewed).
- **Why:** the owner asked for an on/off button so an admin can see at a glance whether shops pay, and for two pop-up questions when someone records more than a customer owes, so they understand what they are doing.
- **How (switches):** no database change. The switch for everyone still asks "Yes, turn on/off" before it moves, because it touches every shop. A shop's switch shows what is true for that shop now (its own setting, otherwise the general switch) and one tap writes `on` or `off` through `rpc_admin_set_business_payments`; "Go back to the same as everyone" writes `default`. `ShopsPanel` reads the general switch with `rpc_admin_billing_settings`, only for an admin with the billing right.
- **How (questions):** question 1 shows what is owed, what was typed and the difference, and asks if the amount is right. Question 2 asks what the extra is for: record only the debt, add a new sale, or go back. Nothing above the debt is ever saved; `rpc_record_collection` still raises `AZ_EXCEEDS_DEBT`.
- **Trade-off:** money paid ahead (a deposit) still cannot be kept for a customer. That needs a change to the money model and the owner's decision. A shop's switch has three stored states behind two positions; the line under it says which.
- **Watch:** do not make the dialog save the full typed amount. Do not remove the confirm step from the switch for everyone.
- **Verification:** phone-size browser run on the local stack, 12 of 12 (both questions, each button, the switch for everyone, a shop's switch, reload, back to default). Lint, type-check, unit tests and build.
- **Rollback:** restore the `AppButton` in `PaymentsPanel.vue`, the `AppSelect` in `ShopsPanel.vue`, and the `AZ_EXCEEDS_DEBT` error line in `RecordPaymentView.vue`.

## 2026-12-01: welcome page stories, real people only

- **What:** the "trusted by" strip under the hero buttons and the three story cards are back on `WelcomeView.vue`, in the same layout. The people in the old version were made up, so stories now come only from `src/features/auth/testimonials.ts`, which is empty. While it is empty, the strip shows kinds of shop ("Made for shops like yours"), and each card shows an everyday problem and what Azaria does about it, with no names or quotes.
- **Adding real feedback:** add an entry to `TESTIMONIALS` with the person's own words, shop, place, kind of shop and the date they agreed in writing (`agreedOn`). A photo is optional; put it in `public/testimonials/` and only if they agreed. One story switches the section to "From shops using Azaria". With three stories that have photos, their faces replace the icons in the hero strip. French and Twi fall back to English if not given.
- **Watch:** never put an invented, stand-in or "improved" story in the list. `testimonials.spec.ts` checks that each entry is complete, has an agreement date and has a photo file that exists.
- **Verification:** unit tests for `src/features/auth`, type-check, lint, the public-page accessibility test (both projects) and a 360 px and 1280 px browser look with no sideways scroll.

## 2026-12-05: loans (money borrowed and paid back)

- **Why:** shop feedback. With no place for a loan, shops recorded it as a sale or as owner money and recorded each payment back as an expense, so sales and spending were both wrong and nothing showed what was left to pay.
- **How:** ADR-012. Migrations `20261205000100_loan_kinds.sql` (two enum values, alone because Postgres will not use a new value in the transaction that adds it) and `20261205000200_loans.sql` (`loans`, `loan_repayments`, `v_loan_balances`, `rpc_record_loan`, `rpc_record_loan_repayment`, `rpc_list_loans`, `rpc_get_loan`, a guard trigger, and `loans_owed_minor` added to the dashboard with the replace pattern). Screens in `src/features/loans/`. Interest is saved as an ordinary expense in a "Loan interest" category the function creates on first use.
- **Benefit:** no report function changed. Reports already ignore kinds they do not name, and interest arrives as an expense.
- **Trade-off:** the category name "Loan interest" is English in every language, because categories are the shop's own data. A payment with interest makes two daybook lines (the payment and the interest); each is undone on its own. Loans need a connection (no offline queue). Loans are not yet in "Download all my data".
- **Watch:** do not add `loan_received` to "money received" or `loan_repayment` to spending. Do not store what is owed. A new report that sums by kind must decide on purpose where loans go.
- **Verification:** SQL suite 24 files, 479 tests; `0024_loans.test.sql` (42), two refusals added to `0016`, hostile text added to `0017`. Unit: `loanMath.spec.ts`, `HomeView.spec.ts`. Browser: `e2e/loans.spec.ts` on phone and computer.
- **Rollback:** remove the routes, the Add menu line and the Home card; the tables and kinds can stay unused. Dropping them needs a migration that first removes any loan entries.

## 2026-12-05: nothing left on the phone (sync reminder)

- **Why:** the owner asked that a person be prompted to synchronise so entries saved offline are not lost.
- **How:** `src/lib/offline/reminder.ts` decides one state; `SyncReminder.vue` in `App.vue` shows it on every screen and starts a send when the app opens, comes back online or comes to the front. Sign-out tries to send first, then asks. See `docs/OFFLINE_SYNC.md`.
- **Trade-off:** sending is still foreground only (ADR-006). An entry saved offline on a phone that is never opened again online is still at risk; the bar shortens that time, it cannot remove it.
- **Verification:** `reminder.spec.ts`; `e2e/offline.spec.ts` (auto-send, the question at sign-out); `e2e/provisional-receipt.spec.ts` without a manual Sync.
- **Rollback:** remove `<SyncReminder />` from `App.vue`.

## 2026-12-05: Settings, Profile and the Azaria Plus prompts

- **Why:** the owner asked for tidier Settings and Profile pages and for ways to encourage paid use.
- **How:** plan `docs/superpowers/plans/2026-12-05-settings-and-plus.md`. Grouped Settings (`SettingsRow.vue`), Profile about the person (name, password), Shop details with a name the owner can correct (migration `20261207000100_rename_business.sql`). One function, `plusPrompt()`, decides whether any Plus prompt shows: a card on Home, the trial offered in place on a receipt, a fuller upgrade screen.
- **Decisions taken while the owner was away:** the Home card appears once the shop has 5 entries (the plan said 20; 5 is what Home already loads, so no extra read). Nothing new was put behind Plus. No prompt while payments are off, to staff, or within 30 days of "Not now".
- **Watch:** `PLUS_BENEFITS` in `benefits.ts` must list only what is built. Add a line in the same change that ships a Plus feature.
- **Verification:** `plusPrompt.spec.ts`, `password.spec.ts`, `SettingsView.spec.ts`, `0025_rename_business.test.sql`, `e2e/settings-and-reports.spec.ts`.

## 2026-12-05: Admin console refresh

- **Why:** the owner asked for a review of the admin panel and a modern dashboard and shops view.
- **How:** plan `docs/superpowers/plans/2026-12-05-admin-console-refresh.md`. Migration `20261206000100_admin_dashboard.sql` adds three read functions and one index. Screens rebuilt from small pieces in `src/features/support/ui/`; `ShopDrawer.vue` is the one place a shop is acted on.
- **Live data:** the migration only adds. The new functions have new names (`rpc_admin_dashboard`, `rpc_admin_search_businesses`, `rpc_admin_search_accounts`) because a second function with the old name and more optional values would make the live console's calls ambiguous. The old three stay until a later migration drops them. The lists fall back to the old functions when the new ones are missing; the Overview shows an error until the migration is pushed, so push the database before the site.
- **Decisions:** "quiet" means entries but none in the last 7 days (the plan said 30; one threshold is easier to explain). Search runs on the button, not while typing. Money figures only for admins with the billing right.
- **Verification:** `0026_admin_dashboard.test.sql` (30), `console.spec.ts`, `e2e/admin-console.spec.ts` (local only: it makes a throwaway account a superadmin through the local database container, and is skipped in CI).

## 2026-12-05: account managers

- **Why:** the owner's requests of 2026-12-01 and 2026-12-05. See ADR-013 for the rules.
- **How:** one migration, `20261208000100_account_managers.sql`: four closed tables, the superadmin functions, the manager's three read functions, `public_referral_inviter` for the join page, one line added to `billing_mark_paid` with the replace pattern, and shop set-up wrapped (the old function renamed to `create_business_core`, body untouched). Screens: `/join/:code`, one optional field at set-up, `/partner`, an **Account managers** section in the console and a block in the shop panel.
- **Decisions taken while the owner was away:** one optional field at set-up ("Who told you about Azaria?") instead of a code field plus a question; the database decides whether the text is a code. Payouts are recorded per manager for everything that is past its hold, with a transaction number, not row by row. The join page shows the inviter's first name only if they set a name themselves.
- **Not built:** a QR code (would add a dependency), a PDF statement (the page has a month-by-month list), a limit on earning months, an account manager column in the shops table.
- **Watch:** `billing_mark_paid` is patched by text; a later migration that rewrites it must keep the `record_commission` line (test `0028` fails if it goes). `create_business_core` must stay closed to the browser (test `0027`). Never return a `business_id` from an `rpc_my_*` function.
- **Push order:** database first, then the site. The new site sends the extra set-up values only when the person typed something, so it also works against the old database, except that a typed answer would be refused there.
- **Verification:** `0027_account_managers.test.sql` (85), `0028_commissions.test.sql` (55), `referral.spec.ts`, `AccountManagerView.spec.ts`, `AccountManagersPanel.spec.ts`, `e2e/account-manager.spec.ts` (local only, skipped in CI).
- **Rollback:** remove the routes, the console section and the set-up field. To stop shares being written, turn every manager off. The tables can stay unused.

## 2026-12-05: Twi rewritten in Asante Twi

- **Why:** the owner asked for proper Asante Twi and correct grammar.
- **How:** `src/i18n/tw.json` and the Twi blocks of the welcome page use Asante forms (twerɛ, deɛ, berɛ, -foɔ, firi, hunu, yei, aseɛ) and one word per idea throughout.
- **Limit:** written from dictionaries and grammars by a non-speaker. A native Asante speaker must read it before it is relied on. Terms most worth checking: "Akawnt sohwɛfoɔ" (account manager), "kyɛfa" (share, rate), "mfɛntom" (interest), "Nkyekyɛmu" (category), "Wura mu" (sign in), "sikakorabea" (bank).

## 2026-12-06: merged `fix/mobile-admin-tabs-scrollbar`

One commit from the other contributor: on a phone the Admin console's tab row hides its scrollbar (`.no-scrollbar` in `src/assets/main.css`), still swipes sideways, and slides so the open tab is in view. Reviewed before the merge: layout only, no database change, no change to what an admin can see or do. Released to `main` at the owner's request.

## 2026-12-11: Plus plan code gaps (easy spending, 2-day renewal)

- **Why:** finish Plus plan pieces that need only code before the owner's field/Paystack test.
- **How:** easy-mode layout on `AddExpenseView` (same `createExpense`); `endingSoon` in `plusPrompt` when ≤2 days left; Playwright `e2e/plus-upgrade.spec.ts` (mocked billing status) and easy expense in `easy-mode.spec.ts`.
- **Not done here:** live Paystack, Twi voice clips, field test, graduating early tools into `PLUS_BENEFITS`.

## 2026-12-12: Scan a paper reads print better, and handwriting in the cloud

- **Why:** after testing, the app could not scan written text. Tesseract LSTM is print-only. Owner: “BUILD BOTH” — stronger on-phone reading, and cloud reading for handwriting.
- **How:** larger photo (2000 px), grey and contrast copy for OCR (`paperPrepare.ts`); phone `TextDetector` when present, then Tesseract English and French with AUTO / SPARSE_TEXT / SINGLE_BLOCK; 60 s wait. Unless the phone already found one amount with sale or spending words, Edge Function `paper-read` calls Google Vision `DOCUMENT_TEXT_DETECTION`. JWT plus `rpc_my_features` must include `paper`. Key is `GOOGLE_VISION_API_KEY` only. Missing key: cloud answers off and the person types. Save still posts only after the person confirms. ADR-015 amended.
- **Later the same day:** the cloud reader is also asked when the phone guessed an amount with low confidence. Handwriting can invent a stray digit; that must not skip Google Vision.
- **Benefit:** printed slips have a better chance; handwriting can be read once the Vision key and function are on the cloud.
- **Trade-off:** Google receives the photo for that read. Without the key, behaviour stays type-the-figures. Local stack often runs without the edge runtime; the draft still opens.
- **Verification:** unit 49 files, 307 tests; lint and type-check; `npm run build`; Playwright `e2e/plus-tools.spec.ts` Chromium 11 of 11. Browser: a printed `TOTAL 45.00` slip filled Amount 45.00, Save posted GH₵45.00 with the photo attached. Not tested: a real handwritten slip, a live Vision call, a real phone.
- **Amount field:** `MoneyInput` now shows a figure the screen sets (Scan a paper). Before, the reader could find 45.00 while the box stayed empty.
- **Rollback:** revert this change. Cloud needs `paper-read` deployed and the secret set only after the owner’s go-ahead.
- **Owner steps still open:** Google Vision API key as a function secret; deploy `paper-read`; try a handwritten note on a real phone.

## 2026-12-11: Scan a paper (early feature `paper`)

- **Why:** owner chose both attach-a-photo and scan-into-draft, gated as ADR-015 early feature (not a normal Plus perk).
- **How:** migration `20261216000100_paper_attachments.sql` (local until pushed); private bucket `papers`; RPCs with `assert_feature`; client shrink + `tesseract.js` OCR + heuristics; `/tools/paper` review-before-save; attach on sale/expense; daybook thumbnails. Docs: ADR-015, SECURITY, DATA_DICTIONARY, CHANGELOG, USER_GUIDE, plan `2026-12-11-plus-paper-scan.md`.
- **Decisions:** no silent posting; OCR on the phone only; Storage not base64 (unlike branding logos); connection required for attach/scan in v1; reverse keeps the Storage object.
- **Push:** deployed 2026-12-11 at the owner's request: dry run listed only `20261216000100`; pushed to cloud; second dry run up to date; `rpc_create_attachment` present. Site on `main` with this commit.
- **Verification:** `0038_paper_attachments.test.sql`, unit paper parse + feature list, `e2e/plus-tools` paper cases.
- **Still hidden:** switch `paper` on per shop in Admin (e.g. HiTrace) before anyone sees Scan a paper.

## 2026-12-07: shop list speed, install wording, a slow test

- **Shop list (owner's go-ahead: "Fix and release").** The full browser run failed 14 tests. Four failed every time: the Admin console's shop list showed "Something went wrong". Cause: `rpc_admin_list_businesses` and `rpc_admin_search_businesses` called `admin_sees_shop(b.id)` for every shop before picking 25 (added in `20261212000100`), about 3 ms a shop; with 2,575 shops on the local database the list took 11 to 13 seconds against the 8-second limit. Migration `20261215000100_admin_shop_list_speed.sql` replaces that call, by text in place as the earlier migration did, with the same rule asked once (`(select public.admin_own_shops_only())`) and the tag looked up by key. Same rule, same grants. Measured locally afterwards: 0.08 to 0.9 seconds. Test `0037_admin_shop_list_speed.test.sql`. The cloud would have reached the limit at roughly 2,000 shops.
- **The other ten failures** passed when rerun with fewer workers: the slow list held database connections during the full run.
- **Accessibility test (owner: "Find the cause first").** Timed screen by screen: no screen is slow (load 1 to 2.5 s, scan 1.5 to 4.5 s on the local dev server); ten screens plus sign-up simply come to 45 to 60 seconds. Given three minutes, like the other long tests.
- **Install (owner's words: "shorten also the add to homescreen to a day. and rename to Install app or recommended", and "Add a line in Settings").** Later now lasts one day. The pop-up title is "Install the Azaria app (recommended)" and its button "Install app". Settings, under This phone, has an "Install app" line with "Recommended" while Azaria is not installed: one tap where the browser offers it, otherwise the steps. The check is shared as `installMode()` in `src/lib/pwa/install.ts`. Twi wording is machine translation.
- **Local test data:** the 2,575-shop load used for the timing check is gone from the local database (owner asked to clear it on 2026-12-11). A local `db reset` was started to leave a clean stack; seed creates no shops.
