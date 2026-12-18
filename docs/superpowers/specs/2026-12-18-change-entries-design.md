# Changing other saved entries, and staff fixing their own — design

Approved by the owner on 2026-12-18: "mostly staff, yes build it as you proposed".

## Why

People who make a mistake on a saved entry cannot fix it; they must Undo and type it again. Staff, who make most of the mistakes, cannot even Undo and must ask the owner.

## What is built

- **Change this entry** on:
  - spending (day-to-day and stock purchase);
  - money received from a customer;
  - moving money between accounts;
  - owner's money in and out.

  It works the same way as Change this sale (ADR-018): the full form opens filled in, and saving undoes the old entry and records the corrected one in one database step. Nothing is deleted; the daybook keeps both, as today.
- **Who:**
  - Owner and manager: any posted entry of these kinds, and sales as today.
  - Staff: only an entry **they** saved, on **the shop's today**. This includes sales.
  - Staff still cannot Undo.
- **Refused:**
  - an entry already undone;
  - loans, deposits, opening balances and undo entries;
  - a sale whose debt got a later payment (as today);
  - a pharmacy stock purchase still receives through Receive (unchanged rule).
- **Money received:** undoing it reopens the debt (since 2026-12-05). The new amount must fit what the customer owes once the old payment is taken back; the server checks this in the same step. The screen skips its "more than they owe" questions when changing.
- **Spending with items:** undo takes stock back off and puts back the buying price (2026-12-17 rule). The corrected purchase adds again.
- **Needs a connection**; it is never queued. One open form keeps one operation id (rule 10).

## Approaches

1. **One database function per kind, sharing an internal undo (chosen).** `rpc_correct_entry` takes the entry's fields as JSON, undoes through the existing reversal, and saves through the existing record function for that kind. All rules stay in one place per kind.
2. **Edit rows in place.** Rejected: ADR-003 (derived balances, nothing overwritten) and the audit trail.
3. **Staff may Undo their own entries, then re-type.** Rejected: it is the friction the owner asked to remove.

## How the staff rule reaches the undo

`rpc_reverse_transaction` allows only owner and manager. The change functions first check `may_change_entry` (owner or manager, or staff with `created_by = auth.uid()` and `business_date = shop_today`). They then set a transaction-local marker naming that one entry. The reversal accepts any member only when the marker names the entry it is undoing. The marker cannot be set from the app: PostgREST sets only `request.*` settings, and `set_config` is not an exposed function.

## Not built

- Changing loans, deposits and opening balances.
- Staff changing yesterday's entry.
- Changing an entry while offline.
