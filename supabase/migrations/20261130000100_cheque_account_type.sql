-- A cheque is a way of getting paid that a shop can switch on in Business settings.
-- Cheques received are kept as their own money account until they are banked (a transfer to Bank).
-- The new enum value is added alone in this file: Postgres cannot use an enum value in the same
-- transaction that adds it, and the next migration uses it.
alter type public.account_type add value if not exists 'cheque';
