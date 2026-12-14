# Discounts on a sale

Date: 2026-12-14. Owner: "now build discounts" (first of the four parts ADR-018 left out). Answers: one discount on the whole sale; Azaria Premium only ("yes approved, build it should be under premuim"); typed as an amount or a percent; with or without items; Reports shows one line "Discounts given".

## Why

Shops give money off ("I removed 20 cedis", "10% for you"). Today the person lowers a price by hand, so the invoice and receipt never show that a discount was given and the shop cannot see how much it gives away.

## What the person sees

- On the sale, invoice and paid-now receipt forms (not easy mode), under the amount or the items: a quiet button **Add a discount**. It opens one field with a **GH₵ / %** switch and a **Remove** button.
- Below it the form says what the customer pays: **Subtotal GH₵500 · Discount −GH₵50 · To pay GH₵450**. "Paid in full", "part paid" and "not paid yet" work on the amount to pay.
- Invoices and receipts (slip, PDF, WhatsApp text, customer link) show **Subtotal**, **Discount** (with "10%" when typed as a percent) and then the total as today.
- **Reports → Sales** shows **Discounts given: GH₵…** for the period under the total. Sales stay the money actually charged.

## Rules

- The books record the amount to pay (subtotal − discount). The discount is kept beside the sale, never as a separate entry, and never as an expense.
- Subtotal is the items' total when there are items, otherwise the typed amount.
- A discount is more than 0 and less than the subtotal (the amount to pay stays above 0).
- A percent is 0.01 to 99.99 with two decimals at most; the money off is `round(subtotal × percent / 100)`, half away from zero, the same in the app and the database.
- Undoing the sale undoes the discount with it (Reports read posted sales only).
- Written once (rule 10): a retried or offline-replayed save stores the discount once.
- Azaria Premium only. A shop without Premium does not see **Add a discount**, and the database refuses a discount from it (`AZ_PLUS_REQUIRED`). Discounts already given stay on their invoices, receipts and in Reports when Premium ends: they are what happened.

## How it is built (agent's calls)

- Table `sale_discounts` (one row per sale: `transaction_id` primary key, `business_id`, `subtotal_minor`, `discount_minor`, `percent` or null), RLS on, no API grants.
- `rpc_create_sale_with_items` gains `p_discount_minor bigint default null` and `p_discount_percent numeric default null` (the 13-argument version is dropped so there is one function). It checks: with items, items' total = amount + discount; without, subtotal = amount + discount; with a percent, the discount matches it. A mismatch is `AZ_DISCOUNT` (errcode 22023). The row is inserted only when the sale has none.
- `document_payload` gains `'discount'` (`subtotal_minor`, `discount_minor`, `percent`) or null, patched as sale lines were.
- `rpc_report_sales` gains `discount_minor` for the period.
- App: `src/features/sales/discount.ts` (the maths, mirrored), `SaleDiscount.vue` (the field), the three forms keep the typed amount or items' total as the subtotal and send the amount to pay plus the discount.

## Approaches considered

- A "Discount" item line with a negative price: no new table, but every line check, stock move and total would need exceptions for a negative line. Not chosen.
- A column on `transactions`: touches the core table every entry uses. Not chosen.
- Chosen: a side table like `sale_lines`, written inside the same function.

## Not built

Discounts per item, in easy mode, on expenses, discount codes for customers, editing a discount after saving (undo and enter again).
