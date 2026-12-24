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

## 3. Closing the books

- `businesses.books_closed_on date` (empty means open). Owner only, through `rpc_close_books`. It can be moved
  forward, moved back or cleared. Every change is written to the audit log. The date must be before today.
- A trigger on `transactions` refuses any new entry dated on or before it (`AZ_BOOKS_CLOSED`), so every path is
  covered: forms, easy mode, edit, offline sync.
- Undo of a closed entry is still allowed. Its reversal is dated today, so closed figures do not move.
- Edit of a closed entry works only if the corrected entry is dated after the closed date.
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
