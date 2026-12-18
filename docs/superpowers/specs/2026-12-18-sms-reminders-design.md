# SMS reminders for Premium — design

Approved by the owner on 2026-12-18 ("yes, one tap counts as one, build it"). Rules come from ADR-015, amended 2026-12-14.

## Why

Some customers do not use WhatsApp or ignore it. A Premium shop can send a short SMS reminder from Azaria under one registered sender name, without paying per message itself.

## Rules (owner's)

- The person taps Send for each message. Azaria never sends on its own or on a schedule.
- 50 SMS per Premium shop per calendar month in the shop's time zone. **One tap counts as one**, even if the text needs two SMS parts.
- When none are left, the screen offers WhatsApp.
- Messages go through mNotify, and through Arkesel if mNotify fails. Both keys and the sender name are Edge Function secrets and never reach the phone.
- Idempotent (rule 10): one tap carries one operation id; at most one message and one count.

## Approaches

1. **Edge Function sends; the database reserves and records (chosen).** The function `sms-send` acts as the signed-in person to reserve a slot (membership, Premium tool `collect`, phone and allowance checked in SQL). Then it calls the providers and records the result with the service role. One message row per operation id is the idempotency record.
2. **Database calls the provider (pg_net).** Rejected: the keys would live in the database, and the answer is asynchronous, so the screen cannot say "Sent".
3. **Phone calls the provider.** Rejected: the keys would be on every phone.

## How it behaves

- **Get your money back:** each customer row with a phone number gets an **SMS** button beside WhatsApp, and the top shows "SMS left this month: n of 50". The button and the line show only when the function says SMS is set up.
- **Tapping SMS** opens a small confirm box with the phone number and the exact text, and **Send**. Send is busy until the answer comes. The answer is either "Sent" or one plain reason:
  - no or invalid phone;
  - none left this month (with a WhatsApp button);
  - SMS is not set up;
  - the SMS service did not answer;
  - "may have been sent, check with the customer".
- **Text:** composed on the server from the database, so nobody can send arbitrary text under the shop's sender name. It holds the customer's name, the amount, the shop's name, the link to what they owe, and the Mobile Money number only if the whole text stays within 160 characters. The text is in English, or French for French, with Twi falling back to English. The composer is one pure file, `supabase/functions/_shared/smsText.ts`, used by the function and, for the preview, by the app.
- **Phone:** Ghana only. `0XXXXXXXXX` becomes `233XXXXXXXXX`; `233XXXXXXXXX` is kept; anything else is refused.
- **States:** `sending` → `sent` | `failed`.
  - `sending` and `sent` count against the 50.
  - `failed` means both providers clearly refused; it does not count, and a repeat with the same operation id tries again.
  - If a provider does not answer (timeout or network error after the request left), the row stays `sending`. A repeat answers "may have been sent" and sends nothing.
  - Arkesel is tried only when mNotify clearly refused or could not be reached before sending.
- **On sent:** a `debt_reminders` row is written as for WhatsApp, so "last reminded" stays right.
- **Who:** owner, manager and staff, as for WhatsApp reminders.
- **Admin console:** the shop panel shows "SMS this month: n of 50" for admins who can see the shop.

## Not built

- Other countries.
- Sending invoices or receipts by SMS.
- Delivery reports from the providers.
- Buying more SMS.

## Left to the owner

Open mNotify and Arkesel accounts, register one sender name with both, and set these function secrets: `MNOTIFY_API_KEY`, `ARKESEL_API_KEY`, `SMS_SENDER_ID`, `APP_URL`. Then deploy `sms-send`.
