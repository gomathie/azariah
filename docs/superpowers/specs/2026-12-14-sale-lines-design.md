# Sale lines: a price on every item, for every shop

Date: 2026-12-14. Status: waiting for the owner's approval.

## Why

The owner wants invoices and receipts to list what was sold the way good receipts do: each item, how many, the price each, the line amount, then the total. Today a sale holds one amount and one "What did you sell?" line, so a receipt cannot show items. Owner's decisions on 2026-12-14: "B" (a price on every line, mock-up "Items B" on the receipt canvas) and "every shop" (not only shops with Stock).

## Goals

- Any shop can, when it records a sale, invoice or "paid now" receipt, add item lines: name, how many, price each.
- The sale amount is the sum of the lines; the person does not type it twice.
- Invoices, receipts, the customer link and the PDF show the lines as a table (Item | Qty | Price | Amount), then Total, Money received, Customer owes.
- A shop with the Stock tool picks lines from its list; the item's saved price fills in; the stock goes down as it does now.

## Non-goals

- No discounts, tax lines or per-line tax. (The Tax helper stays separate.)
- No lines in easy mode's number-pad sale, on expenses, or in Scan a paper.
- No editing lines after the sale is saved: undo the sale and enter it again, as today.
- Old sales are not changed; they keep their single line.

## Anti-goals

- A shop that does not want items must not see more steps: typing one amount, as today, stays the default and stays as quick.
- The total on paper must never differ from the money in the books.

## Constraints (protected decisions)

- Money stays `bigint` minor units (ADR-001). A line's amount is `round(quantity × price each)` in minor units, worked out once in the database and stored.
- Writes only through an `rpc_*` with `p_client_operation_id`; a repeat returns the first answer and changes nothing (ADR-002, rule 10).
- New table with `business_id`, RLS on, no grants to API roles (ADR-004).
- Works offline: the queued request carries the lines, like the stock items today.

## Approaches considered

1. **Lines stored with the sale (chosen).** A table `sale_lines` keyed by the sale's transaction. The save checks the lines add up to the amount. Documents read the lines. Simple, honest, fits the existing save.
2. Lines stored on the document only. Rejected: a sale recorded without a document would lose its items, and a receipt made later from the daybook would have none.
3. Lines as text in the description. Rejected: no reliable total or table, and nothing to check against the money.

## The design

**Database (one migration).**
- `sale_lines`: `id`, `business_id`, `transaction_id` (the sale), `position` (1–50), `name` (1–80 characters, cleaned like other text), `quantity numeric(12,2)` (> 0, at most 1,000,000), `unit_price_minor bigint` (> 0), `line_minor bigint`, `stock_item_id` (nullable). RLS on, no API grants.
- `stock_items.price_minor bigint` (nullable): a saved selling price, set in the Stock tool, used only to fill in a line.
- `rpc_create_sale_with_items` gains `p_lines jsonb` (up to 50 lines of `{name, quantity, unit_price_minor, stock_item_id?}`). When lines are sent: each is checked; `line_minor` is computed; their sum must equal `p_amount_minor`, or the save is refused with a plain error; the lines are stored with the sale; lines that name a stock item move that stock (the existing rule, which replaces `p_items` for those lines). When the description is empty, it becomes the item names joined by commas (cut to fit), so the daybook still says what was sold.
- `rpc_get_document` and `public_get_shared_document` return `lines` (name, quantity, price each, line amount), ordered by position; an empty list for a sale without lines.

**App.**
- A new `SaleLines.vue` replaces "What was sold?" (`SaleItems.vue`) on the sale form, the invoice form and the "paid now" receipt form. Closed it shows **Add items (optional)**. Each line: name, how many (starts at 1), price each, the line amount shown, and Remove. A shop with Stock also gets **Pick from stock**, which adds a line with the item's name and saved price and keeps the shelf limit.
- With one line or more, the amount field shows the sum and cannot be typed in ("Worked out from the items"); removing the last line gives the field back.
- `createSale` sends `p_lines`; offline, the queued request keeps them.
- `DocumentCard.vue` (screen): an **Items** list, each line "2 × GHS 250.00" under the name and the line amount on the right; without lines, the single "What it is for" line as now. `pdf.ts`: the four-column table, as in mock-up "Items B, PDF"; long names wrap within their column; many lines continue on a second page.
- The Stock tool lets the owner or manager set a selling price on an item.
- Words in English, French and Twi.

**Tests.**
- SQL: lines that add up save and are returned on the document; lines that do not add up are refused; a repeat with the same operation id stores the lines once; a stock-linked line moves stock and undo puts it back; another shop cannot read the lines; visitors cannot call anything new.
- Unit: the line maths in minor units, `createSale` sends lines and keeps them offline, the PDF prints the table and goes to a second page when long.
- Browser: add a sale with two typed lines, see the amount fill in, make the receipt, see the table on screen; a Stock shop picks an item and its price fills in; a double tap saves once; phone width at 360 pixels.

## Left to the builder

The exact words, spacing and the page-break point in the PDF; how the line form looks on a phone within the existing form style; whether quantity allows decimals in the field (the database allows two places).
