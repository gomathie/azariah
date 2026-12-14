# How customers pay you: bank and Mobile Money details on invoices

Date: 2026-12-14. Owner's request: "add a section in business settings where businesses can add their bank details that will appear on an invoice". Answers to the follow-up questions: bank **and** Mobile Money, invoices only, free for every shop.

## Why

Service businesses (a DJ, a photographer) send invoices that say where to pay. Today an Azaria invoice says what is owed but not where to send it, so the shop types its account in a separate message.

## What the person sees

- **Shop details** gets a section **How customers pay you** (owner and manager; staff do not see it):
  - Bank: bank name, account name, account number, branch (optional).
  - Mobile Money: number, name on it (optional).
  - One **Save** for the section. Empty fields are fine; clearing everything removes the block from invoices.
- **Invoices** (phone slip, PDF, customer link, WhatsApp text) show a **Pay to** block with whatever is filled in. Receipts do not, because a receipt is already paid. On screen, in the PDF and in WhatsApp the block shows only while money is still owed on the invoice and it is not cancelled (agent's call: a paid invoice has nothing left to pay); `document_payload` carries `pay_to` for every invoice and the screen decides.
- Issued invoices show the current details: the details are read when the invoice is shown, like the shop's phone.

## Rules

- Bank: if any bank field is filled, bank name, account name and account number are needed. Name and branch up to 60 characters, account name up to 80, account number 4 to 34 letters, digits, spaces or dashes.
- Mobile Money: a number by the phone rule used for the shop's phone; the name (up to 80) needs a number.
- Free for every shop (no Premium check).

## How it is built (agent's calls)

- Table `business_pay_details` (one row per shop), RLS on, no API grants, typed text cleaned by `clean_text_columns`.
- `rpc_get_pay_details(business)` for any member; `rpc_set_pay_details(op, business, ...)` for owner or manager, idempotent with `sync_replay`/`sync_record` (rule 10), audited as `business.pay_details_changed` (without the numbers). All blank deletes the row.
- `document_payload` gains `'pay_to'`, null unless the document is an invoice and the shop has details, patched the way sale lines added `'lines'`.
- Screen: `ShopPayDetails.vue` in Shop details, one operation id per open form, Save ignores a second tap.

## Approaches considered

- Columns on `businesses` (like the phone): fewer parts, but every member could read the account number through the table, and the table grows for one optional block. Not chosen.
- A free-text "Payment instructions" box: flexible, but no checks, and the PDF can't lay it out neatly. Not chosen.
- Chosen: a small table with fixed fields, read only through functions.

## Not built

Mobile Money network, several bank accounts, a QR code to pay, details on receipts.
