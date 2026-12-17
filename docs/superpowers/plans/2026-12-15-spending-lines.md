# Lines on spending: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Spending can list what was bought (name, how many, price of one). A stock purchase's stock lines add to the shelf and keep the item's buying price.

**Architecture:**
- **Database:** one migration adds `expense_lines` and `stock_items.cost_minor`. The two spending RPCs gain `p_lines`, and the undo trigger takes purchased stock back off the shelf.
- **App:** the existing `SaleLines.vue` and `EasySaleLines.vue` gain a `mode` prop, so the spending form reuses them.

**Tech stack:** Postgres/Supabase SQL with pgTAP, Vue 3 + TypeScript, Vitest, Playwright.

**Spec:** `docs/superpowers/specs/2026-12-15-spending-lines-design.md`

## Global constraints

- **Line limits:** at most 50 lines; quantity above 0 and at most 1,000,000, with 2 decimals; price of one above 0. The line amount is `round(quantity × price)`, exactly as in `sale_lines`.
- **Total:** the lines must add up to the amount, or the save fails with `AZ_LINES_TOTAL`.
- **Idempotent writes (rule 10):** the replay check comes first; one open form keeps one operation id; Save ignores a second tap.
- **Access:** RLS on, with no API grants on the new table. Visitors (`anon`) can't call the new functions.
- **Old phones:** a spending entry queued without `p_lines` must still replay.
- **Words:** plain words in en, fr and tw. No attribution in commits. Work on the branch `feat/spending-lines`.

## Review focus

1. **Offline:** a purchase saved offline, with stock lines, adds its stock exactly once when it is sent. Covered by an SQL replay test (Task 1) and the queued params (Task 2).
2. **Shop kind changes:** switching from Stock purchase to Day-to-day after picking items keeps the typed lines but drops the stock links. Covered by a unit test (Task 3).
3. **Quantity with decimals:** a stock line of 2.5 adds 2.5 to the shelf. Covered by an SQL test (Task 1).
4. **Deleted item:** if the item was removed (inactive) before a queued purchase is sent, the line is saved without its link and nothing moves. Covered by an SQL test (Task 1).
5. **Cost after two purchases:** undoing the first of two purchases leaves the second purchase's cost. Covered by an SQL test (Task 1).

---

### Task 1: Database

**Files:**
- Create `supabase/migrations/20261228000100_spending_lines.sql`
- Create `supabase/tests/0054_spending_lines.test.sql`
- Regenerate `src/types/database.ts`

**Produces:**
- `rpc_record_expense(p_client_operation_id, p_business_id, p_occurred_at, p_amount_minor, p_money_account_id, p_category_id, p_description, p_note, p_lines jsonb default '[]')`, and `rpc_record_stock_purchase` with the same arguments. The old 8-argument versions are dropped.
- Each line in `p_lines` is `{name, quantity, unit_price_minor, stock_item_id?}`, the same keys as the sale `p_lines`.
- `rpc_expense_lines(p_business_id uuid, p_transaction_id uuid) returns jsonb`: an array of `{name, quantity, unit_price_minor, line_minor, stock_item_id}`, for any member.
- `rpc_stock_list` items gain `cost_minor`.

- [ ] **Step 1: Write `0054`.** Use pgTAP with the user and shop setup from `0053`. Assertions:
  - A stock purchase of 2 lines (Milo 12 × 2000 linked, Bags 1 × 500 typed) with amount 24500 saves 2 `expense_lines` rows. Milo's stock goes up by 12, and its `cost_minor` becomes 2000.
  - Amount 24000 with the same lines raises `AZ_LINES_TOTAL`.
  - The same operation id again returns the same transaction id, and the stock is still only +12.
  - Day-to-day spending with a linked line saves the line with `stock_item_id` null and leaves stock unchanged.
  - Another shop's item: the line is saved unlinked and stock is unchanged.
  - An inactive item: the line is saved unlinked and stock is unchanged.
  - A quantity of 2.5 adds 2.5.
  - In a shop with `pharmacy` on (switched on through `business_features` the way `0042` does), the purchase line is unlinked and stock is unchanged.
  - The 8-argument call without `p_lines` still saves.
  - Undo (`rpc_reverse_transaction`) after selling 15 leaves the stock 12 lower, below zero if need be. It writes a `purchase_undone` movement, and `sold_30d` is unchanged by the undo.
  - Cost is put back:
    - one purchase at 20000 when the cost was 2000, then undone, gives a cost of 2000 again;
    - two purchases (2000, then 2500), with the first undone, leave the cost at 2500.
  - Staff can record a purchase, and it updates the cost.
  - Visitors (`anon`) can't call either RPC or `rpc_expense_lines`; the table has no grants; RLS is on.
- [ ] **Step 2: Run it and check it fails.** `node node_modules/supabase/dist/supabase.js test db supabase/tests/0054_spending_lines.test.sql` should FAIL, because the functions don't exist yet.
- [ ] **Step 3: Write the migration.**
  - Table `expense_lines`: the same shape as `sale_lines`, plus `previous_cost_minor bigint`.
  - `stock_items.cost_minor`, with the same check as `price_minor`.
  - The kind check gains `'purchase_undone'`.
  - A shared helper `save_expense_lines(biz, tx, kind, lines)`, closed to every API role. It checks the total, writes the lines, and for a `stock_purchase` with `has_feature(biz,'stock') and not has_feature(biz,'pharmacy')` and an active item of this shop, writes an `in` movement with the `transaction_id`, stores the previous cost and sets the cost.
  - Both RPCs: replay first, then post the money with the existing `post_money_event` (their bodies today), then call the helper with the new transaction id. Record the answer as before.
  - `return_stock_on_reversal` gains a `stock_purchase` branch, written from the current version in `20261218000200`. It writes one `purchase_undone` movement of `-quantity` for each `in` movement of that transaction. It then puts the cost back for each linked line where `cost_minor = unit_price_minor` and no other `expense_lines` row for that item belongs to a posted transaction created later.
  - `rpc_stock_list`: written from its latest version, adding `cost_minor`.
- [ ] **Step 4: Apply and run.** `migration up --local`, then the test should PASS 1 of 1. Then the full `test db` should PASS, at 54 files.
- [ ] **Step 5: Regenerate the types** with `gen types typescript --local --schema public > src/types/database.ts`. Then commit with `feat: spending lines in the database`.

### Task 2: Saving and reading in the app

**Files:**
- Modify `src/features/expenses/api.ts`, `src/types/schemas.ts` (`ExpenseInput` gains `lines?`), `src/features/tools/api.ts` (`StockItem.cost_minor`)
- Test: `src/features/expenses/__tests__/api.spec.ts` (new)

**Produces:**
- `createExpense(input, kind)` sends `p_lines` (`{name, quantity, unit_price_minor, stock_item_id?}`), only when there are lines. A day-to-day entry never sends a `stock_item_id`.
- `expenseLines(businessId, txId): Promise<ExpenseLine[]>`

- [ ] Write a unit test with a mocked `callRpc`:
  - lines are sent with the right keys;
  - a day-to-day entry has its links removed;
  - an entry with no lines sends no `p_lines`;
  - offline, `p_lines` is in the queued params.
- [ ] Watch it fail, implement, and watch it pass with `npx vitest run src/features/expenses`.
- [ ] Commit.

### Task 3: Line components with a `mode`

**Files:**
- Modify `src/features/sales/SaleLines.vue`, `src/features/sales/EasySaleLines.vue`, `src/features/sales/easyLines.ts`
- Tests: `__tests__/SaleLines.spec.ts`, `__tests__/easyLines.spec.ts`

**Produces:**
- The prop `mode?: 'sale' | 'buy'`, default `'sale'`. In `'buy'`:
  - the fill-in price is `cost_minor`;
  - there is no shelf limit (`max` is null);
  - the picker is shown only when `pickStock` is true. This new boolean prop defaults to true for sales.
- The picker in `'buy'` also hides when the `pharmacy` tool is on.
- `addStockLine(lines, item, priceMinor, max)` accepts `max = null` for no limit (check that it already does).

- [ ] Write the tests:
  - `'buy'` fills in 20.00 from `cost_minor`;
  - +13 when only 12 are on the shelf is allowed;
  - with `pickStock=false` the picker is hidden;
  - the existing sale tests are unchanged.
- [ ] Make them fail, then pass, with `npx vitest run src/features/sales`.
- [ ] Commit.

### Task 4: Spending form, easy mode, entry page, stock cost

**Files:**
- Modify `src/features/expenses/AddExpenseView.vue`, `src/features/daybook/TransactionDetailView.vue`, `src/features/tools/StockView.vue`, `src/i18n/{en,fr,tw}.json`
- Create `e2e/spending-lines.spec.ts`

**AddExpenseView changes:**
- Full form: a `<SaleLines mode="buy" :pick-stock="kind==='stock'">`. When there are lines, the amount is their total and read-only, as in `AddSaleView`.
- Easy form: `<EasySaleLines mode="buy" :pick-stock="kind==='stock'">`. The amount button is disabled and shows the total.
- Switching the kind to `'operating'` drops the `stockItemId` from the lines.
- The form keeps one operation id, and Save is busy while saving (already true; check it).

**Other screens:**
- **Entry page:** for an `operating_expense` or `stock_purchase` entry, load `expenseLines` and list each line as name, "qty × price" and the line amount.
- **Stock screen:** shows "Cost 20.00" beside the price when `cost_minor` is set.
- **Words:**
  - `expense.lines.title` "List what you bought"
  - `expense.lines.cost` "Cost"
  - `expense.lines.fromItems` "from the items"
  - plus anything else the reused components need, in fr and tw too.
  - The i18n parity test must pass.

- [ ] Write the e2e test, run on chromium and mobile-chrome:
  - a stock purchase of 12 Milo at 20.00 with a double tap on Save shows 240.00, and the Stock screen shows +12 (not +24) and "Cost 20.00";
  - undoing the entry takes 12 off;
  - easy mode: + on Milo in a stock purchase gives a 20.00 total;
  - typed day-to-day lines "Transport 2 × 10.00" save, and the entry page lists them.
- [ ] Run `npx playwright test e2e/spending-lines.spec.ts`; expect it to fail first, then pass.
- [ ] Run `npm run type-check`, `npm run lint` (0 errors) and `npm run test:unit`.
- [ ] Run the nearby e2e tests: add-sale, sale-lines, easy-lines, easy-mode, money-and-account, plus-tools, pharmacy, slow-connection, offline.
- [ ] Commit.

### Task 4b: "What was it for?"

**Files:** `AddExpenseView.vue`, `expenses/api.ts` (`recentDescriptions`, `findRecentDouble`), migration from Task 1 (add `rpc_recent_expense_descriptions(p_business_id uuid) returns jsonb`: `[{description, kind, category_id, money_account_id, at}]`, max 6, and `rpc_possible_double_expense(p_business_id, p_amount_minor, p_description) returns jsonb` `{found, at}`; both any member, closed to visitors), `0054` gains their tests, i18n `expense.whatFor`, `expense.whatForHint`, `expense.recent`, `expense.double.*`.

- [ ] Unit: `describeLines(lines): string` ("Milo × 12, Bags", max 80); the full form refuses a description under 2 characters with `errors.required` on the field; easy mode does not.
- [ ] Browser (in `spending-lines.spec.ts`): Save with no description shows the error; tapping a recent fills category and account; the same amount and description again shows the double question, and **Save again** saves once.
- [ ] Commit.

### Task 5: Docs

- [ ] **USER_GUIDE en and fr:** "List what you bought" under spending.
- [ ] **ADR-018:** amend for lines on spending, and remove "lines on expenses" from Not built.
- [ ] **DATA_DICTIONARY:** `expense_lines`, `cost_minor` and `purchase_undone`.
- [ ] **HANDOFF:** a new entry, migration local only.
- [ ] **AGENTS checkpoint:** a new line with the check counts.
- [ ] Commit `docs: lines on spending`.
