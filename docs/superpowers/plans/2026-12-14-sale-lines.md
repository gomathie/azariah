# Sale Lines Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Any shop can list items (name, how many, price each) on a sale, invoice or paid-now receipt; the sale amount is their sum; documents and PDFs show them as a table.

**Architecture:** One migration adds `sale_lines` (stored with the sale's transaction), `stock_items.price_minor`, `rpc_set_stock_price`, a `p_lines` argument on `rpc_create_sale_with_items` (checks the sum, stores lines once, moves stock for linked lines) and a `lines` key in `document_payload`. The app gets a pure line-maths module, a `SaleLines.vue` editor that replaces `SaleItems.vue` on three forms, a price field in the Stock tool, and an Items table in `DocumentCard.vue` and `pdf.ts`.

**Tech Stack:** Postgres (Supabase, pgTAP), Vue 3 + TS, Zod, pdf-lib, Vitest, Playwright.

**Spec:** `docs/superpowers/specs/2026-12-14-sale-lines-design.md`

## Global Constraints

- Money is `bigint` minor units (ADR-001); a line amount is `round(quantity × unit_price_minor)`, half away from zero, computed in the database and stored; the app shows the same figure from `lineMinor`.
- Every write takes `p_client_operation_id` and a repeat changes nothing (rule 10); `sale_lines` is written only inside `rpc_create_sale_with_items`.
- `sale_lines`: RLS on, `revoke all ... from public, anon, authenticated`, index on `(business_id, transaction_id)`.
- Limits: at most 50 lines; name 1–80 characters after `clean_text`; quantity > 0, ≤ 1,000,000, at most 2 decimals; `unit_price_minor` > 0 and ≤ 100,000,000,000.
- Refusals: lines that do not add up to `p_amount_minor` raise `AZ_LINES_TOTAL` (errcode `22023`); malformed lines raise `AZ_INVALID_INPUT`.
- Copy in `src/i18n/en.json`, `fr.json`, `tw.json`; plain words ("Add items", "Price each", "Worked out from the items").
- No lines in easy mode, expenses or Scan a paper; old sales unchanged.
- Never commit attribution lines. "Build it" (2026-12-14) covers building and committing on a feature branch; pushing the migration to the cloud and deploying wait for the owner's explicit word.

## Review Focus

1. A retried save (same operation id, offline replay) must not store the lines twice: SQL test in Task 1.
2. A line with quantity 1.5 and an odd price (e.g. 333 pesewas) must round the same in the app and the database: unit test in Task 2 and SQL test in Task 1 with 1.5 × 333 = 500.
3. Removing the last line must give back a typeable amount field with the old value cleared, not a locked 0: component test in Task 3.
4. A very long item name or 30 lines must not break the phone card or the one-page PDF (wrap, second page): unit test in Task 5.
5. A stock-linked line for a shop whose Stock tool is off saves the line but moves no stock: SQL test in Task 1.

---

### Task 1: Database — sale lines, stock price, documents

**Files:**
- Create: `supabase/migrations/20261222000100_sale_lines.sql`
- Create: `supabase/tests/0048_sale_lines.test.sql`
- Modify: `src/types/database.ts` (regenerate)

**Interfaces:**
- Produces: `rpc_create_sale_with_items(p_client_operation_id uuid, p_business_id uuid, p_occurred_at timestamptz, p_amount_minor bigint, p_received_minor bigint, p_money_account_id uuid = null, p_contact_id uuid = null, p_category_id uuid = null, p_description text = null, p_note text = null, p_items jsonb = '[]', p_prescription_ref text = null, p_lines jsonb = '[]') returns jsonb` (same result as today). `p_lines` element: `{"name": text, "quantity": number, "unit_price_minor": integer, "stock_item_id"?: uuid}`.
- Produces: `rpc_set_stock_price(p_client_operation_id uuid, p_business_id uuid, p_item_id uuid, p_price_minor bigint) returns jsonb {"id", "price_minor"}` (owner/manager; null clears; recorded with `sync_record`).
- Produces: `rpc_stock_list` items gain `price_minor` (number or null).
- Produces: `document_payload` gains `'lines': [{"name","quantity","unit_price_minor","line_minor"}]` ordered by `position`, `[]` when none (so `rpc_get_document` and `public_get_shared_document` carry it).

- [ ] **Step 1: Write `0048_sale_lines.test.sql`** (pgTAP, same helpers as `0047`), with these tests:
  - `lines_save`: two lines 2 × 25000 and 1 × 23000, amount 73000 → `select count(*) from sale_lines where transaction_id = tx` = 2 and `line_minor` values 50000, 23000.
  - `lines_round`: one line 1.5 × 333, amount 500 → saves; `line_minor` = 500.
  - `lines_total`: lines summing 73000 with amount 70000 → `throws_ok(..., '22023', 'AZ_LINES_TOTAL')`.
  - `lines_bad`: empty name, quantity 0, 51 lines, price 0 → each `throws_ok(..., '22023')`.
  - `lines_repeat`: same call twice with the same operation id → 2 rows, one transaction.
  - `lines_description`: no description, lines "Rice 5 kg", "Sugar" → transaction description = `'Rice 5 kg, Sugar'`.
  - `lines_stock`: shop with Stock on, line with `stock_item_id` quantity 2 → stock moves −2; reversing the sale returns it. Stock off (switch it off) → line saved, no movement.
  - `lines_document`: issue a receipt → `rpc_get_document(...) -> 'lines'` has 2 elements with `line_minor`; a sale without lines → `'[]'`.
  - `lines_closed`: as `authenticated`, `select * from sale_lines` → `42501`; as another shop's owner, its document is unreachable (existing check); `anon` cannot execute `rpc_set_stock_price`.
  - `stock_price`: owner sets 2500 → `rpc_stock_list` item `price_minor` = 2500; staff → `AZ_FORBIDDEN`; repeat op id → same answer.

- [ ] **Step 2: Run it to see it fail**
  Run: `node node_modules/supabase/dist/supabase.js test db supabase/tests/0048_sale_lines.test.sql`
  Expected: FAIL (`sale_lines` does not exist).

- [ ] **Step 3: Write the migration**
  - Table `sale_lines (id uuid pk default gen_random_uuid(), business_id uuid not null references businesses on delete cascade, transaction_id uuid not null references transactions on delete cascade, position smallint not null check (position between 1 and 50), name text not null check (char_length(name) between 1 and 80), quantity numeric(12,2) not null check (quantity > 0 and quantity <= 1000000), unit_price_minor bigint not null check (unit_price_minor > 0 and unit_price_minor <= 100000000000), line_minor bigint not null, stock_item_id uuid references stock_items on delete set null, created_at timestamptz not null default now(), unique (transaction_id, position))`; trigger `clean_text_columns('name')`; RLS; revokes; index.
  - `alter table stock_items add column price_minor bigint check (price_minor is null or (price_minor > 0 and price_minor <= 100000000000))`.
  - `rpc_set_stock_price` (assert_member owner/manager, `sync_replay` / `sync_record`, item must belong to the shop, audit `stock.price_set`).
  - `drop function rpc_create_sale_with_items(uuid, uuid, timestamptz, bigint, bigint, uuid, uuid, uuid, text, text, jsonb, text)` and recreate with `p_lines` last. Before calling `rpc_create_sale`: validate lines (limits above), compute each `round(quantity * unit_price_minor)::bigint`, refuse when the sum ≠ `p_amount_minor`; when `p_description` is blank use `left(string_agg(name, ', ' order by position), 240)`. After: insert lines only when none exist for `v_tx`; add `{id: stock_item_id, quantity}` of linked lines to `v_items` before the existing stock loop (unchanged). Grants as before on the new signature.
  - Recreate `rpc_stock_list` from `20261218000200` adding `'price_minor', i.price_minor` to each item.
  - `document_lines(p_transaction_id uuid) returns jsonb` (security definer, revoked from API roles) and a DO block patching `document_payload` the way `20261213000200` does: insert `'lines', public.document_lines(d.transaction_id),` before `'branding'`; raise if the anchor is missing; skip if already present.

- [ ] **Step 4: Apply and test**
  Run: `node node_modules/supabase/dist/supabase.js migration up --local` then the test file, then the whole suite `... test db`.
  Expected: `0048` PASS; all files PASS.

- [ ] **Step 5: Regenerate types and commit**
  Run: `node node_modules/supabase/dist/supabase.js gen types typescript --local > src/types/database.ts`
  `git commit -m "feat: sale lines in the database, with a saved price on stock items"`

### Task 2: Line maths and sending lines

**Files:**
- Create: `src/features/sales/lines.ts`, `src/features/sales/__tests__/lines.spec.ts`
- Modify: `src/types/schemas.ts` (SaleInput), `src/features/sales/api.ts`, `src/features/sales/__tests__/items.spec.ts`

**Interfaces:**
- Produces: `export interface SaleLine { name: string; quantity: number; unitPriceMinor: bigint; stockItemId?: string | null }`
- Produces: `lineMinor(quantity: number, unitPriceMinor: bigint): bigint` and `linesTotal(lines: SaleLine[]): bigint`
- Produces: `SaleInput.lines?: SaleLine[]` (max 50); `createSale` sends `p_lines: [{name, quantity, unit_price_minor: number, stock_item_id?}]` through `rpc_create_sale_with_items` whenever lines are present.

- [ ] **Step 1: Tests in `lines.spec.ts`**: `lineMinor(2, 25000n) === 50000n`; `lineMinor(1.5, 333n) === 500n`; `lineMinor(0.01, 1n) === 0n`; `linesTotal([...]) === 73000n`. In `items.spec.ts`: a sale with two lines calls `rpc_create_sale_with_items` with `p_lines` of length 2 and `unit_price_minor: 25000`; offline, the queued payload holds the same `p_lines`; a sale whose lines do not add up to `amountMinor` is refused by `SaleInput.parse` (path `lines`).
- [ ] **Step 2: Run** `npx vitest run src/features/sales` — FAIL.
- [ ] **Step 3: Implement.** `lineMinor` works in integers: `hundredths = BigInt(Math.round(quantity * 100))`, `(hundredths * price + 50n) / 100n`. Add the refine `lines` sum === `amountMinor` when lines are present.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: line maths and sending sale lines`

### Task 3: `SaleLines.vue` on the three forms

**Files:**
- Create: `src/features/sales/SaleLines.vue`, `src/features/sales/__tests__/SaleLines.spec.ts`
- Modify: `src/features/sales/AddSaleView.vue`, `src/features/documents/CreateInvoiceView.vue`, `src/features/documents/CreateReceiptView.vue` (paid-now part only), i18n files
- Delete: `src/features/sales/SaleItems.vue` (its stock picking moves into `SaleLines.vue`)

**Interfaces:**
- Consumes: `SaleLine`, `lineMinor`, `linesTotal` (Task 2); `stockList` with `price_minor` (Task 1).
- Produces: `<SaleLines v-model="lines" :business-id :currency />` emitting `SaleLine[]`; forms set `amountMinor = linesTotal(lines)` and show the amount field read-only with hint `sale.lines.worked` while `lines.length > 0`.

- [ ] **Step 1: Component tests**: closed shows button "Add items (optional)"; adding a line with name "Rice", qty 2, price "250" shows "GHS 500.00"; Remove of the last line empties the list and the parent's amount field is typeable and empty; with Stock on and an item priced 2500, "Pick from stock" adds a line with that name and price and quantity cannot pass what is on the shelf; a name over 80 characters is cut at 80.
- [ ] **Step 2: Run** `npx vitest run src/features/sales/__tests__/SaleLines.spec.ts` — FAIL.
- [ ] **Step 3: Implement** the component (rows: name `AppInput`, qty with − / + and typed value, price `AppInput inputmode="decimal"`, line amount, Remove; "Add another item"; "Pick from stock" only when `features.has('stock') || features.has('pharmacy')`), wire it into the three forms in place of `SaleItems`, send `lines` to `createSale`; new keys under `sale.lines.*` in en/fr/tw (`title`, `add`, `addAnother`, `name`, `quantity`, `price`, `remove`, `pickStock`, `worked`, `left`).
- [ ] **Step 4: Run** the component tests and `npx vitest run src/features/sales src/i18n` — PASS; `npm run type-check`, `npx eslint src/features/sales src/features/documents` — clean.
- [ ] **Step 5: Commit** `feat: add items with a price on the sale, invoice and receipt forms`

### Task 4: Selling price in the Stock tool

**Files:** Modify `src/features/tools/api.ts` (`StockItem.price_minor?: number | null`, `setStockPrice(businessId, itemId, priceMinor: bigint | null)` with `op()`), `src/features/tools/StockView.vue`, i18n; test in `src/features/tools/__tests__/tools.spec.ts`.

- [ ] **Step 1: Test**: StockView shows "Selling price" for an item and saving 25 calls `rpc_set_stock_price` with `p_price_minor: 2500`; a second tap while saving sends once.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement** (owner/manager only). **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: a selling price on stock items`

### Task 5: Items on invoices, receipts and the PDF

**Files:** Modify `src/features/documents/api.ts` (`lines: DocumentLine[]` with `{name, quantity, unit_price_minor, line_minor}`), `DocumentCard.vue`, `pdf.ts` (+ labels `item`, `qty`, `price`, `total` in `DocumentPdfLabels`, filled in `useDocumentDisplay.ts`), `useDocumentDisplay.ts` (`summaryLines` lists items), tests `src/features/documents/__tests__/pdf.spec.ts`.

- [ ] **Step 1: Tests**: PDF with two lines contains "Rice 5 kg", "250.00", "500.00" and "Total"; with 30 lines the PDF has 2 pages and the last page has "Customer owes"; a 80-character name wraps and stays one page with 3 lines; without lines the PDF still shows the description row (existing tests stay green). WhatsApp text lists "2 × Rice 5 kg — GHS 500.00".
- [ ] **Step 2: Run** `npx vitest run src/features/documents` — FAIL.
- [ ] **Step 3: Implement**: screen as mock-up "Items B, phone" (Items heading, name with "2 × GHS 250.00" under it, line amount right, then Total, Money received, Customer owes); PDF as "Items B, PDF" (columns Item | Qty | Price | Amount, names wrap in their column, new page with the band repeated when the next row would cross the footer).
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat: items on invoices, receipts and their PDFs`

### Task 6: Browser tests, docs, deploy

**Files:** Create `e2e/sale-lines.spec.ts`; modify `docs/architecture/ADR.md` (ADR-018 Sale lines), `docs/HANDOFF.md`, `docs/USER_GUIDE.md` and `.fr.md`, `AGENTS.md`.

- [ ] **Step 1: Browser tests**: a new shop adds a sale with two typed items, the amount reads the sum, Make receipt shows both rows and the total; an invoice with items and part paid shows "Customer owes"; a Plus shop with Stock prices an item, picks it, and the price fills in; double-tapping Save makes one sale (daybook count); at 360 pixels nothing is wider than the screen.
- [ ] **Step 2: Run** them plus `add-sale`, `share-link`, `plus-tools`, `accessibility`, `easy-mode` with the local-port config — PASS.
- [ ] **Step 3: Docs**, then full checks: SQL suite, `npx vitest run`, type-check, lint, build.
- [ ] **Step 4: Ship (only on the owner's word)**: commit, merge to `develop` and `main`, attribution check, dry run lists only `20261222000100`, push it, read back on the cloud (`sale_lines` RLS on, no grants, new function signature), push `main`, confirm the live bundle.
