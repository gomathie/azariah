# Lines on spending

Date: 2026-12-15. The owner's request: "now build lines on spending". This is the last of the four parts ADR-018 left out. The owner's word on why: **"stock purchase lines should add to the shelf"**.

The owner answered four questions on 2026-12-15:
- **Kinds:** both kinds of spending get lines.
- **Buying price:** remember what one cost and fill it in next time.
- **Undo:** take back exactly what the purchase added.
- **Easy mode:** stock items can be picked in easy mode too, as on the easy sale.

## Why

Today a **Stock purchase** saves only an amount. The shelf count goes up only when someone adds the stock by hand on the Stock screen, so every purchase is typed twice, or the count drifts. A purchase that lists what was bought should put it on the shelf. It should also keep what one item cost, which Azaria does not know today.

## Goals

- Both kinds of spending, **Day-to-day** and **Stock purchase**, can list lines: a name, how many, and the price of one. When there are lines, the amount is their total.
  - This uses the same rules as sale lines: at most 50 lines, quantities above 0 and at most 1,000,000 with two decimals, a price of one above 0, each line amount rounded the same way.
- On a **Stock purchase**, a shop with the Stock tool can pick a line from its stock items.
  - The item's last buying price fills in.
  - Saving adds the quantity to the shelf as an `in` movement linked to the spending.
- Undoing a stock purchase takes off exactly what it added, even if the count goes to zero or below.
- The price of one on a stock line becomes the item's **buying price** (`stock_items.cost_minor`). It fills in the next purchase and can be changed each time.
  - The Stock screen shows it beside the selling price. Everyone in the shop sees it and it fills in for anyone recording a purchase, like the selling price today (owner, 2026-12-15: "Staff see it, fills in").
  - Undoing the purchase puts back the cost the item had before it, unless a later purchase has changed the cost since; then the later one stays (owner, 2026-12-15: "Put the old cost back").
- Easy mode works the same way:
  - **Stock purchase:** + beside stock items, plus **Other item**, as in `EasySaleLines.vue`.
  - **Day-to-day:** **Other item** only.
  - In both, the amount becomes the total and nobody types it.
- Any shop can type lines, without Premium, as with sales. Picking from stock needs the Stock tool, which is Premium.
- The entry's page lists the lines for anyone who can see the entry.

## Not in this (non-goals)

- Changing a saved spending entry. Undo and enter it again, as today.
- Suppliers, money owed to a supplier, bills.
- Profit per item, or cost of goods in Reports. The buying price is only kept for now.
- Lines from Scan a paper.
- Tax lines.
- A discount on spending.
- A spending receipt document.

## Must not happen (anti-goals)

- A retried or double-tapped save must never add stock twice or store lines twice (rule 10).
- The amount saved must never differ from the lines' total.
- Typing a stock purchase without picking items must change no stock.
- Spending saved offline must not lose its lines or its stock when it is sent later.

## Approaches considered

1. **Lines on all spending, as on a sale (chosen).** It is the same pattern people know from the sale form. Every shop gains typed lines, and a shop with Stock also gets the shelf added to.
2. **Stock purchase only, every line a stock item.** Smaller, but there is no list for things like "cement 4 bags", and a shop without Stock gains nothing.
3. **A separate "Receive stock" on the Stock screen that also records spending.** This was dropped: the owner asked for spending, and two places that add to the shelf would confuse people.

## Design

### Database

One migration, `20261228000100_spending_lines.sql`, and one SQL test, `0054_spending_lines`.

- **Table `expense_lines`:** the same shape as `sale_lines` (business, transaction, position, name, quantity, unit price, line amount, optional `stock_item_id`).
  - RLS on, no API grants, and the name cleaned by `clean_text_columns`.
- **`stock_items.cost_minor`:** a nullable bigint, with the same check as `price_minor`.
- **`rpc_record_expense` and `rpc_record_stock_purchase`** each gain `p_lines jsonb default '[]'`.
  - The old 8-argument versions are dropped, so there is one function each (as was done for `rpc_create_sale_with_items`). Spending queued offline before the update has no `p_lines`, and still replays because of the default.
  - Staff may still record spending, as today.
  - With lines, the sum of the lines must equal `p_amount_minor`, or the save fails with `AZ_LINES_TOTAL`, as on sales. The lines are written inside the same call as the entry. The replay check comes first, so a retry stores nothing twice.
  - On a stock purchase, a line whose `stock_item_id` is an active item of this shop:
    - writes a `stock_movements` row with kind `in`, the quantity, and the spending's `transaction_id`;
    - stores the item's cost before the purchase on the line (`expense_lines.previous_cost_minor`), then sets the item's `cost_minor` to the price of one.
    A line from another shop's item, or from a shop without the Stock tool, is saved without the link and moves nothing, as with sales.
  - On day-to-day spending, a stock link is dropped and nothing moves.
  - In a shop with the Pharmacy tool (`has_feature('pharmacy')`), the database also drops stock links on a purchase and moves nothing, so an old phone or a purchase queued offline cannot add stock without a batch and an expiry date. (My call, after the review.)
- **Undo:** `return_stock_on_reversal` also handles `old.kind = 'stock_purchase'`. For each `in` movement of that transaction it writes a movement of minus that quantity, with no floor, of a new kind `purchase_undone` (added to `stock_movements_kind_check`), so it is not counted in "sold in the last 30 days", which reads `sold` and `undone`. For each linked line, if the item's `cost_minor` still equals that line's price and no later purchase line for the item exists, the cost goes back to `previous_cost_minor`. The sale branch and pharmacy's `batch_id` stay as they are. (New kind: my call, after the review.)
- **Reading:**
  - The existing `rpc_stock_list` adds `cost_minor` for every member, like `price_minor`.
  - The entry's page gets the lines from a new `rpc_expense_lines(p_business_id, p_transaction_id)` for any member.

### App

- **`SaleLines.vue`** is reused with a new prop for the picker, so the picker is the same everywhere:
  - which price fills in: the selling price on sales, the buying price on spending;
  - the stock limit: sales must not pick more than is on the shelf; spending has no limit, because it is adding.
  
  A separate `SpendLines.vue` is acceptable only if the reuse becomes tangled; that is the builder's call.
- **`AddExpenseView.vue`** (full form):
  - "List what you bought" works as on the sale form.
  - With lines, the amount is their total and read-only.
  - The picker is shown only when the kind is **Stock purchase** and the shop has the Stock tool. Switching to Day-to-day drops the stock links and keeps the lines as typed.
- **Easy mode:** `EasySaleLines.vue` takes the same new prop, so the easy spending screen lists lines the same way.
- **`expenses/api.ts`:** send `p_lines` when there are lines. The offline queue stores the params as today.
- **The entry's page** (`TransactionDetailView.vue`) lists the lines of a spending entry, the same way as for a sale.
- **Stock screen:** shows "Cost" beside the price. It is read-only there; it only changes through a purchase.
- **Words:** en, fr and tw in the `expense.lines.*` keys, plain words: "List what you bought", "Cost of one". English and French are needed; Twi is unreviewed as usual.
- **Docs:**
  - USER_GUIDE en and fr: a "List what you bought" bullet under spending.
  - ADR-018: the "lines on expenses" amendment, removed from Not built.
  - DATA_DICTIONARY: `expense_lines`, `cost_minor`.
  - HANDOFF and the AGENTS checkpoint.

### Tests

- **SQL `0054`:**
  - lines that add up are saved;
  - lines that don't add up are refused;
  - a stock line adds to the shelf and sets the cost;
  - a retry with the same id changes nothing;
  - undo takes the stock back, including below zero after a sale;
  - day-to-day lines move no stock;
  - another shop's item moves nothing;
  - the old call without `p_lines` still works;
  - undoing a purchase with a wrong price puts the old cost back, and leaves a later purchase's cost alone;
  - a purchase in a pharmacy shop moves no stock;
  - an undone purchase does not count as sold;
  - staff can record a purchase and it updates the cost;
  - visitors are refused.
- **Unit tests:** the lines total and the easy-lines helpers for spending (no shelf limit).
- **Browser (`e2e/spending-lines.spec.ts`):**
  - a stock purchase of 12 Milo at 20.00 shows a 240.00 total and Stock shows +12 with cost 20.00;
  - a double tap on Save adds 12, not 24;
  - undo takes the 12 back;
  - an easy-mode stock purchase works the same way;
  - typed day-to-day lines save and show on the entry.

## My calls (check these)

- **Pharmacy:** in a shop with the Pharmacy tool, items still come in through **Receive** on the Pharmacy screen, because batches and expiry dates are needed. The spending picker is not shown there, but typed lines still work.
- **Staff purchases:** when staff record a stock purchase, it still updates the buying price. It is what was paid, not a price someone chose to set.
- **Offline:** if the stock list is not loaded, the picker is hidden offline and typed lines still work. A purchase saved offline adds its stock when it is sent.

## Left to the builder

- Layout details and wording within the plain-words rule.
- Whether to reuse `SaleLines.vue` or write a sibling component.
- The exact SQL shape, following `20261222000100_sale_lines.sql`.

## Added 2026-12-17: "What was it for?"

Owner: "when recording an expense there should be at least short description", and to borrow from small-business bookkeeping practice: every record says what it was for, past choices for the same thing are the best guess, and a double entry is the costly mistake. Owner's answers: **not required in easy mode**; **built together with the lines, one release**.

- **Full form:** "What was it for?" sits under the amount (no longer under More) and is required: 2 to 80 characters after trimming. When the entry has lines and the field is empty, it fills from them ("Milo × 12, Bags", cut to 80) and can be edited.
- **Recent:** up to 6 recent descriptions of this shop's spending as buttons under the field (new `rpc_recent_expense_descriptions(p_business_id)`, any member, newest first, distinct, last 90 days). Tapping one fills the field and also the kind, category and paid-from account used with it last time, when they still exist.
- **Easy mode:** not required. The recent buttons are shown there too; tapping one fills the description.
- **Possible double:** before saving, if a posted spending entry with the same amount and the same description (case ignored) was saved in this shop in the last hour, the form asks "You recorded this at 10:42. Save it again?" with **Save again** and **Cancel**. Online only; offline it saves as today. (My call.)
- **Database:** `rpc_record_expense` and `rpc_record_stock_purchase` do not refuse an empty description, so spending queued offline by an older app still goes through; the app enforces the rule. (My call: refusing in the database would strand queued entries.)
- **Tests:** unit for the description rule and fill-from-lines; SQL for the recent list (order, distinct, other shop not seen, visitors refused); browser: Save without a description shows the error on the field, tapping a recent fills category and account, the double warning appears and Save again saves once.
