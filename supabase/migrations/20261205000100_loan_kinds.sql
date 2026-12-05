-- Two new kinds of entry for money a shop borrows and pays back (ADR-012).
-- They sit in their own migration because Postgres will not let a new enum value be used
-- in the same transaction that adds it. The tables and functions follow in 20261205000200.
alter type public.transaction_kind add value if not exists 'loan_received';
alter type public.transaction_kind add value if not exists 'loan_repayment';
