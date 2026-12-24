# Account book, closed months, charges, supplier debts, cash count: design

Date: 2026-12-24. Branch: `feat/edit-deposits` (owner: work on the current branch). Not committed, not deployed.

## Why

A review of Azaria against the shared `double-entry-accounting` skill and Zoho Books (Day Book, Account
Transactions, transaction locking) found two wrong reports and five gaps. The owner asked to fix the two and do
all the rest, and to document everything.

## Goals

- Every report agrees with every other report, also after an entry is undone or edited.
- A shop can read one account or one customer as a book: what happened, money in, money out, balance.
- A shop can close past days so their figures stop moving.
- Mobile Money and bank charges are not forgotten.
- A shop can record what it owes suppliers.
- A cash count difference can be written down with a reason.

## Not goals

Debit and credit columns, journals, a chart of accounts, a trial balance, profit figures. Azaria stays a
plain-words cash book (ADR-003, spec section 3.4).

## Approaches considered

| Approach | Gives | Costs |
|---|---|---|
| A. Fix the two report bugs only | Smallest change | Gaps stay |
| B. A plus a readable account book | Readable statements | Old figures can still move |
| C. B plus closing the books, then charges, supplier debts, cash count | Everything the review found | Six changes, five migrations |

The owner picked C ("lets do all the rest").

## Order of work

Each step has its own migration and SQL test, and is finished before the next starts.

1. Reversal dates and reports
2. Account book and customer history
3. Closing the books
4. Charges
5. Supplier debts
6. Cash count difference

## 1. Reversal dates and reports

**Bug 1.** `rpc_report_cash_movement` keeps only `status = 'posted'`. It drops an undone entry but keeps its
reversal, so a cash sale of 100 that was undone shows net -100. Home sums all movements and is right.

**Bug 2.** `rpc_reverse_transaction` dates the reversal today. An edit records the corrected entry on the old
date. The old month then shows both the old and the new amount, and today shows the negative one.

**Change.**

- A reversal takes the business date of the entry it undoes. `occurred_at` and `created_at` still record when
  it was done.
- "Your shop's day" lists what was undone by the day it was *done* (`created_at` in the shop's time zone).
- Cash movement and account statement leave out an undone entry and its reversal when both carry the same
  date (they add to zero). Older pairs with different dates both show, so balances stay right.

**Old data is not rewritten.** Reversals made before this change keep their date.

## 2. Account book and customer history

- `rpc_report_account_statement` also returns, per line: kind, description, customer or supplier name, and the
  running balance worked out by the database. At most 500 lines; `more` says the range holds more. Opening and
  closing always cover the whole range.
- The account screen shows one line per movement: date, what it was, money in or out, balance. Tapping a line
  opens the entry. PDF and Excel downloads.
- The customer history gets the same tap-through and downloads.

## 2b. The daybook for a small shop

Small-shop cash books (Oze, Kippa, the CashBook apps) show money in, money out and a running balance. Each day
heading in the Daybook shows **money in**, **money out** and **cash at close**: the money in all accounts at the
end of that day. Moving money between accounts counts in neither in nor out. The database works the figures out
(`rpc_daybook_days`). The entries stay as they are.

## Decisions by the owner (2026-12-24)

- The daybook is for small businesses, so it is measured against Oze and similar apps, not against full
  accounting software.
- Day headings show in, out and cash at close.
- All of these tools are **free**, not Azaria Premium.
- A purchase on credit counts as spending on the **day of purchase**.
- Only the **owner** closes and reopens the books.

## 2c. Picking the day

Owner, 2026-12-24: an entry that did not happen today must be able to carry its own date. Every record form
(sale, also in easy mode, spending, payment, invoice, receipt, moving money, owner's money, loan, loan
repayment) shows **Today / Yesterday / Another day** in view. Before this, sale and spending hid the date under
More options, and moving money, owner's money and loans had none. A day in the future cannot be picked. No
database change: every function already took the time.

## 3. Closing the books

- `businesses.books_closed_on date` (empty means open). Owner only, through `rpc_close_books`. It can be moved
  forward, moved back or cleared. Every change is written to the audit log. The date must be before today.
- A trigger on `transactions` refuses any new entry dated on or before it (`AZ_BOOKS_CLOSED`), so every path is
  covered: forms, easy mode, edit, offline sync.
- A closed entry cannot be undone or edited either (`AZ_BOOKS_CLOSED`). Undoing takes the entry out of that
  period's sales and spending totals, so it would move closed figures. The owner moves the date back first, as
  with Zoho's transaction locking. (Changed while building: the first draft allowed Undo.)
- An entry saved offline before the close and sent after it is refused and shows under Sync as needing
  attention. (My call: silently moving its date would be a plug.)
- Screen: Settings, **Close the books**.

## 4. Charges

- Payment received, moving money and spending get an optional **Charges** amount (Mobile Money fee or
  bank charge).
- The database saves it in the same step as an ordinary expense in the category "Charges", so every report
  already counts it. A payment received still clears the full amount the customer paid; the charge leaves the
  receiving account.
- `transactions.charge_for_id` links the charge to its entry. Undoing or editing the entry undoes the charge.
- Charges need a connection when the entry itself does (my call: the offline queue is unchanged, and the field
  is hidden when offline).

## 5. Supplier debts

Mirrors customer debts.

- Spending gets **Paid now / Pay later / Paid part**. "Later" needs a supplier (`contacts.kind` already has
  `supplier`).
- `payables` (one per spending bought on credit) and `payable_allocations` (each payment against it). Balances
  are derived, never stored (ADR-003).
- A new entry kind `supplier_payment` moves money. It is not spending a second time: the spending was counted on
  the day of the purchase, as a credit sale is counted on the day of the sale.
- **Suppliers** screen: who you owe, their history, **Pay supplier**. Home shows "You owe suppliers".
- A payment cannot be more than what is owed (paying ahead is not built).
- A purchase with payments against it cannot be undone until the payments are.
- Online only.

## 6. Cash count difference

- On "Your shop's day", a count that differs gets **Write it down** (owner or manager), with a reason.
- It records a `count_adjustment` entry for the difference. It moves the account to the counted amount. It is
  not a sale and not spending, and shows in the account book and cash movement.
- One adjustment per count.
- This is not a silent plug: a person chooses it, gives a reason, and it is audited.

## Rules that apply to all

Money in minor units (ADR-001); writes only through `rpc_*` with an operation id (ADR-002, rule 10); row
security and explicit grants on new tables (ADR-004); English, French and Twi strings (Twi is machine
translation and unreviewed); user guide in English and French updated.

## Flow review findings (2026-12-24)

This review compared the spec with the current customer, sale, spending, edit-entry, account statement and
"Your shop's day" screens. These findings are part of the design work and should be resolved before the
affected implementation steps are considered complete.

### Entry forms: sale, spending and editing

- Sale and spending forms currently share amount, account and optional date/note concepts but present them
  differently. Sale asks how the customer paid and can split paid now from owed; spending has a separate
  stock-purchase checkbox and currently assumes payment now. Supplier debt adds payment status to spending,
  so specify one consistent section order and labels for amount, what it was for/items, payment status,
  account, customer/supplier, and optional details. Keep sale-specific customer debt and spending-specific
  stock behavior explicit.
- Define the supplier payment choices for **Paid part**: amount paid now, account it went into/from, and
  whether the remaining balance is linked to the selected supplier. Reject a partial amount of zero or greater
  than the purchase total. State whether choosing **Pay later** requires a supplier and whether **Paid now**
  may optionally name one.
- The edit routes reuse the add forms, but currently preserve the original date and replace the old entry in
  one database operation. Define the visible edit heading and save label, and show enough context that the
  person knows they are correcting an existing record. Do not silently change the record date or detach its
  supplier/customer, stock lines, or linked charges.
- Resolve the closed-books date rule: the current text says a corrected entry may be dated after the close,
  while the existing edit form preloads the old date and the reversal/report change aims to keep closed
  figures stable. Recommended rule: an entry on or before the closed date cannot be edited in place. The
  owner must reopen the books first, or use a separately designed current-day correction that preserves the
  original audit trail and does not rewrite the closed period. Choose one before implementation; never
  silently move the corrected entry to today.
- Date controls should use the already approved **Today / Yesterday / Another day** pattern in every
  applicable form. For edits, show the original date as the initial choice. A date on or before the close
  must give a clear explanation before Save, not only a generic database error.

### Customer and supplier records

- `contacts.kind` already distinguishes contact kinds, but the current Customers screen and customer picker
  are customer-focused. Specify whether a supplier can also be a customer. Recommended behavior: one contact
  may have both roles, retain one identity and phone number, and show customer and supplier balances/history
  in their respective views without combining amounts.
- Keep customer **owes** and **paid ahead** visually distinct. The existing customer detail can show these
  states, but the list currently compresses each customer into one trailing amount/status string. Give the
  row a clear name, status label and amount, with separate actions for record payment and edit where space
  allows. Do not show a zero debt as though it were an amount owed.
- Customer payment and deposit behavior is already established by ADR-014 and the guide. Supplier balances
  must not reuse deposit behavior: supplier overpayment is refused in this design, and a payment must reduce
  only that supplier's payable balance.
- Supplier list/detail should state the total owed, show purchase and payment history with running balance,
  and make **Pay supplier** available only when money is owed. Preserve customer history and customer actions
  when a contact has both roles.

### Account book, daybook and navigation

- The current account statement shows closing balance, movement rows and opening balance, but does not make
  money-in and money-out totals prominent. Define the account book summary as opening balance, total in,
  total out and closing balance for the selected range; each movement shows date, description/party, signed
  amount and running balance, and opens its transaction.
- The statement is capped at 500 returned lines. `more` currently warns that older lines exist, but this is
  not a complete browsing path. Add keyset pagination or explicit older/newer pages; keep opening and closing
  totals computed over the full date range and make clear which rows are currently displayed. Do not make a
  partial list look like the full statement.
- Customer history is currently an unbounded list with no range controls. Define a date range and pagination
  strategy consistent with the account book, while keeping the customer balance summary current and clearly
  separate from the selected period's movement totals.
- Day headings add money in, money out and cash at close. State that **cash at close** is the total recorded
  balance across the shop's money accounts at that day's end, including opening balances and transfers netting
  to zero; it is not the physical cash count. The count screen remains the source for counted-versus-expected
  cash. Use distinct labels so users do not confuse book balance with counted cash.
- Entry details currently place amount, date and description as plain text. Give saved entries a consistent
  summary hierarchy: direction/status, prominent amount, date and account, party where relevant, description,
  item lines, then actions. Keep reversal status and reason visible, and show edit/undo/document actions only
  when allowed by the existing role rules.

### Charges and cash-count adjustments

- Charges are linked to their source entry. Specify the edit/reversal cases: changing the source amount or
  account must update or replace the linked charge atomically; reversing the source reverses the charge once;
  retrying the operation must not duplicate it; changing only the charge amount must also be possible without
  creating a second expense. If the source cannot be changed safely, refuse with a plain explanation and
  require editing/reversing the linked charge first.
- A charge must never cause a customer payment allocation to exceed the payment or the account movement to
  exceed the cash actually received. Show **customer paid** and **fee** separately, and show the net amount
  that reached the account. For moving money, specify whether the fee is deducted from the source account,
  destination account, or entered as a separate paid-from account; the RPC must validate the selected account
  and keep the transfer and fee atomic.
- The current "Your shop's day" flow records counts and shows differences to managers; the proposed
  adjustment converts a difference into a book movement. Keep the original count, counted amount, expected
  amount, difference, reason, person and time visible after adjustment. Require a deliberate confirmation
  that names the account and adjustment amount before posting. One count may have at most one adjustment;
  retries return the same adjustment, and a changed count requires a new audited count/adjustment rather than
  rewriting the old one.
- Decide whether count adjustment is available to owner only or owner and manager. The current section says
  owner or manager, while the owner decision above explicitly gives only the owner the right to close/reopen
  books. Keep these permissions separate and name them in the screen and RPC checks.
- Define the accounting/report treatment for count adjustments and fees in plain words. They change account
  balances and cash movement but must not inflate sales. For a shortage or overage, preserve the sign and
  show the reason; never silently create an adjustment to force a match.

### Verification and documentation

- Add known-total scenarios for a reversed and edited entry across month boundaries; a close followed by
  blocked old-date entry, offline sync and permitted undo; a partially paid supplier purchase and subsequent
  payment; fee creation/edit/reversal/retry; a count adjustment and retry; and a contact with both customer
  and supplier roles. For each scenario, assert account balances, customer/supplier balances, daybook totals
  and reports agree.
- Check the redesigned customer, account, sale, spending and edit screens at 320, 375, 768, 1024 and 1440 px,
  with English, French and Twi labels. Check keyboard focus, touch target size, loading/empty/error states,
  viewer/staff/manager/owner actions, and that long names or large amounts do not create horizontal overflow.
- Update English and French user guides for closed books, supplier payments, charges, account/customer
  histories, and count adjustments. Explain that closing a book blocks old-date entries; it does not mean
  cash was counted or statements reconciled.

## Owner decisions after the first build (2026-12-24)

These replace the earlier text where they differ.

- Counting the money and writing down a difference are free for every shop.
- A closed entry may be edited or undone by the owner and by people the owner allows. The correction stays on its own day. New entries stay blocked.
- Charges and buying on credit stay online only for now.
- A shop may pay a supplier ahead; the extra pays the next purchase on credit.
