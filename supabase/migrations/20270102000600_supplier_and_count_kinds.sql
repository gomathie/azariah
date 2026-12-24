-- Two new kinds of entry: paying a supplier, and writing down a cash count difference. They sit in their own
-- migration because Postgres will not let a new enum value be used in the transaction that adds it.
alter type public.transaction_kind add value if not exists 'supplier_payment';
alter type public.transaction_kind add value if not exists 'count_adjustment';
