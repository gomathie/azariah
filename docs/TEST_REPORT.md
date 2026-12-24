# Test report

Date: 2026-11-16. This file records runs that actually happened. A file existing is not a pass.

## 2026-12-24: account book (ADR-020, ADR-021)

Local stack, branch `feat/edit-deposits`, uncommitted.

| Check | Result |
|---|---|
| `supabase test db` (new `0060` to `0065`) | PASS, 65 files, 1,402 tests |
| `vitest run --maxWorkers=4` | PASS, 72 files, 415 tests |
| `vue-tsc --build`, `npm run build` | PASS |
| `npm run lint` | PASS, 0 errors, 11 warnings (skips and conditionals in older specs) |
| Playwright, both profiles | 212 of 214 on the last full run; the 2 failures were the sign-up page not loading within 60 s under load, and both passed alone |
| Screens | Phone screenshots of the new screens looked at |

Not checked: the closed-day rights switches in a browser (covered by SQL tests only), a real phone, the Twi words (unreviewed), French screens in a browser, the cloud database.

## Username sign-in follow-up (2026-12-22)

Initial local verification (the SQL and E2E blockers below were later resolved by hosted CI and
production rollout; see the follow-up section):

| ID | Command or check | Result |
|---|---|---|
| USERNAME-UNIT | `npm run test:unit -- --run src/stores/__tests__/auth.spec.ts src/features/settings/__tests__/ProfileView.spec.ts src/features/auth/__tests__/username.spec.ts` | PASS. 3 files, 12 tests. |
| USERNAME-TYPES | `npm run type-check` | PASS. |
| USERNAME-LINT | `npm run lint` | PASS. 0 errors; 11 existing Playwright warnings. |
| USERNAME-BUILD | `npm run build` | PASS. Vite and PWA build completed. |
| USERNAME-FULL-UNIT | `npm run test:unit -- --run` | PARTIAL. 54 files and 314 tests passed; 18 Vitest fork workers timed out during startup. No test assertion failure was reported. |
| USERNAME-SQL | `npx supabase test db`, then the username migration test | BLOCKED. Local Docker image download stalled and the local database never became ready. |
| USERNAME-E2E | `npx playwright test e2e/username-sign-in.spec.ts --project=chromium` | BLOCKED. Local Supabase and the Edge Function runtime were not running. |
| USERNAME-CLOUD | Migration push or Edge Function deployment | NOT RUN. No remote or cloud change was made. |

### Follow-up and production rollout (2026-12-22)

The local SQL/E2E blockers above were resolved by hosted CI and owner-approved production rollout:

| ID | Command or evidence | Result |
|---|---|---|
| USERNAME-CI-DEV | GitHub Actions run `51098230802`, commit `3ac490cf62393a5fb531f8cbaba10dc75000f253` | PASS. Lint, type-check, full unit tests, local Supabase SQL tests, build, and Chromium Playwright suite. |
| USERNAME-CI-MAIN | GitHub Actions run `51106886719`, same commit | PASS. |
| USERNAME-DB-DRYRUN | `npx supabase db push --remote --dry-run` | PASS: listed only `20270101000200_usernames.sql`; no other migration was included. |
| USERNAME-DB-PUSH | `npx supabase db push --remote --yes` | PASS: applied `20270101000200_usernames.sql`. |
| USERNAME-DB-READBACK | `npx supabase db push --remote --dry-run` after apply | PASS: production database is up to date. |
| USERNAME-FUNCTION | `npx supabase functions deploy username-sign-in ... --yes`; `npx supabase functions list ...` | PASS: deployed and active, version 2, `verify_jwt=false`. |
| USERNAME-BRANCHES | `git ls-remote origin refs/heads/main refs/heads/develop` | PASS: both refs point to `3ac490cf62393a5fb531f8cbaba10dc75000f253`. |
| USERNAME-LIVE-AUTH | Real credential sign-in through the production Edge Function | NOT RUN. The Playwright test stubs the function response; no live account credentials were used. |

## Passed

| ID | Command | Result |
|---|---|---|
| SQL-1 | `npx supabase db reset` then `npx supabase test db` | PASS earlier. 5 files, 92 tests, before the later migrations. |
| UNIT-1 | `npx vitest run` on money, schemas, client, and the business store | PASS. Includes the `1.2.3` rejection |
| SQL-2 | `supabase db reset` then `supabase test db` | PASS on 2026-11-16. 13 files, 134 tests. |
| UNIT-2 | MoneyInput, then HomeView, queue, sync, and CSV | PASS. MoneyInput 2. The other four files, 9 tests. |
| E2E-1 | `npx playwright test e2e/onboarding.spec.ts` | PASS. 6 tests, chromium and mobile. |
| E2E-2 | add-sale, collection, daybook | PASS. 6 tests, chromium and mobile. |
| E2E-3 | `npx playwright test e2e/offline.spec.ts` | PASS. 2 tests. |

## Passed on 2026-11-22

| ID | Check | Result |
|---|---|---|
| SQL-15 | `npx supabase test db`, file `0015_report_breakdowns` | PASS. 11 assertions. |
| SQL-16 | `npx supabase test db`, file `0016_support_access` | PASS. 47 assertions. |
| SQL-ALL | `npx supabase test db` | PASS. 16 files, 210 tests. |
| UNIT | `npx vitest run` | PASS. 13 files, 50 tests. |
| LINT | `npm run lint` | PASS. It failed before this date on 8 mock-typing errors and generated files. |
| TYPES | `npx vue-tsc --build` | PASS. |
| BROWSER-1 | Scripted Chromium run on a phone viewport against the demo shop: Home, account menu, daybook, Add menu, owner money, record payment from Add, customer add and edit, seven reports, PDF and Excel download | PASS. No console errors. Not kept as a spec file. |
| BROWSER-2 | Scripted two-user Chromium run of support access: no access before the grant, read-only after, refused write, access gone after stop, ordinary user kept out | PASS. Not kept as a spec file. |
| FILES | Two downloaded `.xlsx` files opened in Excel 16; one PDF read back | PASS. |
| CSP | Production build served locally with the `public/_headers` policy: welcome, sign-up, login, service worker, Supabase sign-in call | PASS. Not checked on Cloudflare itself. |

### Later on 2026-11-22

| ID | Check | Result |
|---|---|---|
| SQL-17 | `npx supabase test db`, file `0017_text_safety` | PASS. 26 assertions. |
| SQL-ALL | `npx supabase test db` | PASS. 17 files, 236 tests. |
| UNIT | `npx vitest run` | PASS. 15 files, 67 tests. |
| AUDIT | `npm audit --omit=dev` | 0 vulnerabilities. |
| BROWSER-3 | Scripted Chromium run: hostile sign-in redirect, guides from Profile, hostile customer name and phone, Twi on Home, guide fallback note | PASS. No console errors. Not kept as a spec file. |

## Azaria Plus billing and discount codes (2026-11-23)

| ID | Steps | Expected | Actual | Result |
|---|---|---|---|---|
| BILL-1 | `npx supabase test db` | 18 files, 291 tests pass, including `0018_billing.test.sql` (53) | As expected | PASS |
| BILL-2 | `npm run test:unit -- --run` | 17 files, 86 tests, including signature, reference and price tests | As expected | PASS |
| BILL-3 | `npm run type-check`, `npm run lint`, `npm run build` | Clean | Clean | PASS |
| BILL-4 | `supabase functions serve` with a dummy Paystack key; one-off script | Unsigned, wrongly signed and altered webhooks get 401; a signed event is stored; another shop's owner gets 403; an `amount_minor` in the request is ignored; unknown and malformed references are refused | As expected | PASS |
| BILL-5 | Phone-size browser run, 360 wide: support makes a 50% and a 100% code; the owner applies them | Price halves; 100% code turns Plus on; wrong code refused; no sideways scroll; no console errors | 13 of 13 checks | PASS |
| BILL-6 | A real payment through Paystack, test or live key, by webhook and by return screen | Plus turns on | Not run: no Paystack account or key yet | BLOCKED |

BILL-4 and BILL-5 were one-off scripts; there is no spec file for them yet.

## Sync reminder, Settings, Plus prompts, Admin console, account managers (2026-12-05)

All on the local stack, branch `develop`, with the work of 2026-12-05 uncommitted.

| ID | Command | Result |
|---|---|---|
| SQL-1205 | `supabase test db` | PASS. 28 files, 659 tests. New: `0025_rename_business` (10), `0026_admin_dashboard` (30), `0027_account_managers` (85), `0028_commissions` (55). |
| UNIT-1205 | `npm run test:unit` | PASS. 33 files, 194 tests. |
| E2E-1205 | `npx playwright test` | PASS. 62 of 62 (phone and computer). New: `admin-console.spec.ts`, `account-manager.spec.ts`; changed: `offline`, `provisional-receipt`, `settings-and-reports`, `accessibility`. |
| LINT-1205 | `npm run lint`, `npm run type-check`, `npm run build` | PASS. Lint: 0 errors, 3 warnings (two `test.skip` in CI for the specs that need the local database container, one older conditional in `loans.spec.ts`). |
| CLOUD-1205 | `supabase db push --dry-run --remote` | Read only. The cloud database lacks five migrations: `20261205000100`, `20261205000200`, `20261206000100`, `20261207000100`, `20261208000100`. Nothing was pushed. |

Not run: a real payment through Paystack (no key yet), so a share has only been earned in SQL tests and never from a live payment. `admin-console.spec.ts` and `account-manager.spec.ts` do not run in CI.

## Deposits, earning months, read-aloud switch (2026-12-05)

All on the local stack, branch `develop`, uncommitted.

| ID | Command | Result |
|---|---|---|
| SQL-1205D | `supabase test db` | PASS. 30 files, 719 tests. New: `0029_deposits` (41), `0030_earning_months` (17); two more in `0016_support_access`. |
| UNIT-1205D | `npm run test:unit` | PASS. 40 files, 269 tests. |
| E2E-1205D | `npx playwright test` | PASS. 80 of 80 in the full run except two (`daybook` reverse a sale, `share-link` without the link functions) that failed under load and passed on a rerun with two workers. New: `deposits.spec.ts`; one more test in `easy-mode.spec.ts` (run afterwards with `daybook`, `share-link` and `settings-and-reports`: 30 of 30). `accessibility.spec.ts` 8 of 8 after the last change. |
| LINT-1205D | `npm run lint`, `npm run type-check`, `npm run build` | PASS. Lint: 0 errors, 3 older warnings. |

Cloud, late on 2026-12-05: `supabase db push --dry-run --remote` listed only `20261209000100`, `20261209000200`, `20261209000300`; they were pushed at the owner's request; a second dry run says up to date; a read-only query found the new tables (RLS on), functions and extended functions. The live bundle carries the new wording. Not run: a deposit on the live site, and a real phone.

## Password change, security review, voice off by default (2026-12-05)

Local stack, branch `develop`, uncommitted.

| ID | Command | Result |
|---|---|---|
| SQL-1205S | `supabase test db` | PASS. 31 files, 735 tests. New: `0031_security_hardening` (16). Changed: `0003_rls` (a cross-shop update is now refused, not a no-op). |
| UNIT-1205S | `npm run test:unit` | PASS. 41 files, 276 tests. New: `operationId.spec.ts`. |
| E2E-1205S | `npx playwright test --workers=3` | PASS. 82 of 82. Changed: `settings-and-reports` (current password), `easy-mode` (voice off by default). |
| AUTH-1205S | `curl` against the local auth server | PASS. Password change with no current password: refused (`current_password_required`). Wrong one: refused (`current_password_invalid`). Right one: 200. Session from a reset link, no current password: 200. |
| LINT-1205S | `npm run lint`, `npm run type-check`, `npm run build` | PASS. |
| ADVISOR-1205S | Supabase security advisor, cloud, read only | No errors. Warnings: leaked-password protection is off; functions that run with the database's rights are callable by signed-in people (by design, ADR-002; each checks the caller). |

Cloud, night of 2026-12-05: the dry run listed only `20261210000100`; pushed at the owner's request; a read-only query found no function open to everyone, two functions callable by visitors, no direct update on `businesses`, four new cleaning triggers and two new limits. The live bundle carries the new password wording. The cloud auth settings were not changed; they are dashboard switches.

## Account manager with admin rights: own shops only (2026-12-05)

Local stack, branch `develop`.

| ID | Command | Result |
|---|---|---|
| SQL-1205S | `supabase test db` | PASS. 33 files, 780 tests. New: `0033_manager_admin_scope` (24). Changed: `0032_plus_switch` tags the shop first. |
| UNIT-1205S | `npm run test:unit` | PASS. 43 files, 282 tests. New: `SupportConsoleView.spec.ts` (3). |
| LINT-1205S | `npm run lint`, `npm run type-check`, `npm run build` | PASS. |

## Azaria Plus switched for one shop (2026-12-05)

Local stack, branch `develop`, uncommitted.

| ID | Command | Result |
|---|---|---|
| SQL-1205P | `supabase test db` | PASS. 32 files, 756 tests. New: `0032_plus_switch` (21). |
| UNIT-1205P | `npm run test:unit` | PASS on the new `ShopDrawer.spec.ts` (3). Full run: 277 of 279; `money.spec.ts` and `dates.spec.ts` each had one 5-second timeout under load and passed when run alone (12 of 12). |
| E2E-1205P | `npx playwright test --workers=3` | 79 of 82 in the full run; the three failures (`accessibility` public pages, `account-manager` sign-up through a link, `add-sale` partly paid) passed on a rerun with two workers. No spec covers the new control. |
| LINT-1205P | `npm run lint`, `npm run type-check`, `npm run build` | PASS. |

| CLOUD-1205P | `supabase db push --dry-run --remote`, then `db push --remote` | Dry run listed only `20261211000100`; pushed; second dry run: up to date. Read back: table with RLS on and no grants, function closed to visitors. Live site carries the new wording. |

Not run: the switch on a live shop.

## Not run

| ID | What is on disk | Status |
|---|---|---|
| CI-1 | `.github/workflows/ci.yml` | Not run |
| E2E-4 | Help, privacy, settings, and French screens | No spec |
| E2E-5 | Customer add and edit, owner money, reports downloads, account menu, support access | Checked by one-off scripts on 2026-11-22. No spec file yet. |
| CLOUD | Migrations `20261122000100` and `20261122000200` on the cloud database | Not applied. The live database has neither. |

## Not claimed

Spec §16, the full Ama's Provision Shop demonstration, is not recorded as passed. No production deploy exists.

## 2026-12-05: easy mode, listen, Undo, tour, QR code and statement

PASS on 2026-12-05. Unit 39 files, 260 tests. Playwright 78 of 78; six passed on a second run with two workers (shop set-up timed out under full load). New: `e2e/easy-mode.spec.ts`, `e2e/sign-in-errors.spec.ts`. Not run: a real Android phone with a real voice. Commands: `npm run test:unit`, `npx playwright test` after easy mode, listen, Undo, tour, QR code and statement.

## 2026-12-06: a superadmin deletes an account

PASS on 2026-12-06, local stack. SQL 36 files, 884 tests (`0036_admin_delete_account` 17: who may, what is asked, what is refused, what is deleted, audit). `e2e/admin-console.spec.ts` 8 of 8 at phone and computer size, with the new test. Not tested: a deletion on the cloud database.

## 2026-12-06: stock moves with a sale

PASS on 2026-12-06, local stack. SQL 35 files, 867 tests (`0035_stock_with_sale` 19: tool off, sale takes stock, stops at zero, replay, removed and foreign items passed over, bad list refused, undo). Unit 45 files, 292 tests (`sales/__tests__/items.spec.ts`). Lint, type-check and build. Playwright 102 of 102; four sign-up timeouts under full load passed on a rerun with two workers. New browser test: a sale that says what was sold takes it off the shelf, and undoing it puts it back (phone and computer size). Not tested: a sale with items saved offline and sent later, on a real phone.

## 2026-12-05: early features (ADR-015)

PASS on 2026-12-05, local stack. SQL 34 files, 848 tests (`0034_early_features` 68). Unit 44 files, 289 tests. Lint, type-check and build. `e2e/plus-tools.spec.ts`: 9 tests on phone and computer sizes (hidden until switched on, each tool end to end, both public pages without sign-in, the admin switch, no screen wider than a phone, automated accessibility checks). Not run: a real phone, a real WhatsApp send, the cloud database (the three migrations are local only).

## 2026-12-06: two flaky browser tests

PASS on 2026-12-06, local stack. Playwright full run 106 of 106 on the first pass, with no rerun. The loans test and the admin console shops test, five times each at ten workers: the earlier failures (save before the accounts arrived, two runs sharing one shop, an old list overwriting a new one) did not come back; what still failed at that load was sign-up itself, with the local sign-in service overloaded. Unit 46 files, 296 tests. Lint and type-check. Seen once and not explained: two account deletions hit the database's 8-second limit while eighteen tests ran side by side; eight deletions side by side passed. No unit test covers the newest-answer guard in `ShopsPanel.vue` and `AccountsPanel.vue`.

## 2026-12-06: loan forms wait for the accounts

PASS on 2026-12-06, local stack. `e2e/loans.spec.ts` 12 of 12 (three tests, phone and computer size, twice each), with a new test that holds the accounts back two seconds and taps Save at once on both loan forms; it fails against the old forms. Lint and type-check. Not run: the full browser suite, the unit tests (no unit-tested file changed), a real slow phone.

## 2026-12-06: owner money, moving money and expense forms wait for the accounts

PASS on 2026-12-06, local stack. Playwright full run 110 of 110 on the first pass, with a new test in `e2e/money-and-account.spec.ts` that holds the accounts back two seconds and taps Save at once on all three forms; it fails against the old forms. Unit 46 files, 296 tests. Lint, type-check and build. Not tested: the case where the accounts cannot be fetched at all, and a real slow phone.

## 2026-12-06: WhatsApp sends the PDF; remaining forms

PASS on 2026-12-06, local stack. Playwright full run 114 of 114 on the first pass. New: `e2e/share-link.spec.ts`, WhatsApp is handed a real PDF for a receipt and an invoice on a browser that can share files (the share sheet is a stand-in); `e2e/add-sale.spec.ts`, two quick taps with the accounts held back save one sale and one receipt (it fails against the old forms, which saved two). Unit 46 files, 296 tests. Lint, type-check and build. Not tested: a real phone, a real WhatsApp send, iPhone Safari, and slow-load cases for Record payment, invoice, day count and the customer form.

## 2026-12-12: admin deletes a shop, changes its kind, and a second tap saves once

PASS on 2026-12-12, local stack. SQL `0036_admin_delete_account`, `0039_admin_delete_shop` and `0040_admin_set_business_type`: 3 files, 52 tests. Unit `ShopDrawer.spec.ts`: 5 tests, including one held kind-save so a second submit is ignored and one operation id is sent. Playwright `e2e/admin-console.spec.ts` Chromium 5 of 5 against Vite with `VITE_E2E=1` on port 5174. Browser on that server: a shop started as a shop, an admin changed the kind to Salon with a reason, the shop list and Shop details both showed Salon / barber / beauty, and Delete this shop stayed disabled until the typed name matched, then was cancelled. Not run this check: the full SQL suite, the full browser suite, lint, type-check, build, a real phone, and the cloud database. Migrations `20261217000100` to `20261217000400` stay local.

## 2026-12-12 later: cloud reader when phone reading is unsure

PASS on 2026-12-12. Lint (0 errors), type-check, unit 49 files 307 tests, `npm run build`. Playwright paper spec 1 of 1. Browser: printed TOTAL 45.00 still filled 45.00. A scribble with no real words made the phone reader invent `22`; the draft opened for checking, and the cloud reader is now asked in that unsure case once Vision is on. Cloud Vision itself was not called (no key, local edge runtime off).

## 2026-12-12: Scan a paper, stronger phone reading and cloud handwriting

PASS on 2026-12-12, local stack. Unit: 49 files, 307 tests (paper parse, prepare fallback, Vision helper, MoneyInput shows a set amount). Lint (0 errors), type-check and `npm run build`. Playwright `e2e/plus-tools.spec.ts` Chromium 11 of 11, then the paper spec again after the amount-field fix. Browser: printed TOTAL 45.00 filled 45.00 and saved GH₵45.00 with the photo. First unit run timed out starting three workers under load and passed on a rerun with two workers. Not run: full browser suite, SQL suite (no schema change), a live Google Vision call (no key on this machine), a real handwritten photo.

## 2026-12-07: admin shop list speed, install wording

SQL suite 37 files, 888 tests, PASS (new `0037_admin_shop_list_speed`). Shop list timed on the local database with 2,575 shops: 11 to 13 s before, 0.08 to 0.9 s after. `e2e/install-prompt.spec.ts` gains a test that Later lasts one day and Settings offers Install app meanwhile. The ten-screen accessibility test was timed screen by screen (no slow screen) and given three minutes. Browser results for the full run are in the checkpoint in `AGENTS.md`.

## 2026-12-06: install pop-up, slow-connection tests, admin lists

PASS on 2026-12-06, local stack. Playwright full run 128 of 128 on the first pass. New: `e2e/install-prompt.spec.ts` (offered on Home, one tap installs, Later holds after a reload, shown only on Home, no line in the profile menu, overflow and accessibility checks) and `e2e/slow-connection.spec.ts` (payment, invoice, closing count, customer form; all four fail against the old forms). `e2e/admin-console.spec.ts` 24 of 24 over three repeats after the second list fix. Unit 46 files, 296 tests. Lint, type-check and build. Not tested: the pop-up on a real Android phone or iPhone (the browser's install offer is simulated), and the iPhone wording path.
