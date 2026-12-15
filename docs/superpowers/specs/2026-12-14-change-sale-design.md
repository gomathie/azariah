# Changing a saved sale

Date: 2026-12-14. Owner's request: "now build editing lines after saving" (third of the four parts ADR-018
left out). Owner's choice: **any change, total too**: the owner or a manager opens the sale filled in, fixes
it, and saves; in one step the old sale is replaced by the corrected one.

## Why

Today a saved sale cannot be changed, only undone (owner or manager, on the entry's page) and entered
again. With items on every sale (ADR-018), a wrong count or price is a common mistake, and undo-then-retype
means typing every item again and risks leaving the sale undone if the person stops halfway.

## Approaches considered

1. **Any change, total too (chosen).** One step: the old sale is undone and the corrected one recorded,
   together, so the books are never left with neither or both.
2. **Names and split only, same total.** No money moves; but most real mistakes change the total.
3. **Undo, then a prefilled form.** Two steps; leaving the form leaves the sale undone.

## Design

- **Where:** the entry's page (`TransactionDetailView`) gets **Change this sale** for a sale that is posted
  (not undone), for the owner or a manager (the same people who may undo). It works for every sale, with or
  without items: a wrong amount is the same mistake.
- **The form:** the full sale form (`AddSaleView`, never the easy layout), titled **Change sale**, filled in
  with what the sale had: items, or the amount when it had none; discount (Premium); how it was paid and how
  much was paid then; the customer; category, description, note, date and time; prescription number for a
  pharmacy. The person changes anything and taps **Save changes**.
- **Saving:** a new `rpc_correct_sale` takes the old sale's id and the same fields as
  `rpc_create_sale_with_items`. In one database transaction it undoes the old sale exactly as
  `rpc_reverse_transaction` does (mirror entry, debt closed, stock put back, its invoices and receipts
  cancelled), with the reason "Changed", then records the corrected sale through `rpc_create_sale_with_items`
  (stock taken again, lines, discount). Both inner calls get operation ids derived from the one the screen
  sends, and the whole answer is recorded under it (rule 10): a retry returns the first answer and changes
  nothing. Audit event `sale.corrected` with the old, reversal and new ids.
- **Refused (`AZ_SALE_HAS_PAYMENTS`)** when a later payment or a deposit was applied to the sale's debt;
  the message says to undo that payment first. Undoing would otherwise strand money the customer paid.
  Also refused: not a sale, already undone (`AZ_ALREADY_REVERSED`), staff (`AZ_FORBIDDEN`).
- **Reading the sale:** a new `rpc_get_sale_for_change` returns the fields above plus whether it may be
  changed, for any member (the form is only offered to owner and manager). Lines and discounts stay closed to
  direct reads, as now.
- **After saving:** the daybook opens with the usual saved note. The old sale shows as undone with the reason
  "Changed"; the corrected one is a normal sale. An invoice or receipt made for the old sale is cancelled; a
  new one can be made from the corrected sale. A paper scan stays with the old sale.
- **Needs a connection:** changing a sale is refused offline with a plain message; it is not queued.

## Not changed

Undo stays as it is. Staff cannot change a sale. Spending entries cannot be changed (a later step).

## Left to the builder

Wording (English, French, Twi), the derived operation ids, and tests: SQL tests for a paid, a part-paid and a
credit sale with items and stock, for the refusals, for a replay, and that the old documents are cancelled;
a browser test that changes a count and sees the new total, the old sale undone and the stock right.
