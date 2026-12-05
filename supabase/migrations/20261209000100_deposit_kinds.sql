-- Two new kinds of daybook entry for money a customer pays ahead (ADR-014).
-- New enum values must be committed before a function can use them, so they have their own file.
alter type public.transaction_kind add value if not exists 'deposit_received';
alter type public.transaction_kind add value if not exists 'deposit_used';
