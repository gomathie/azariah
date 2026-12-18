# SMS reminders for Premium Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Premium shop sends a debt reminder by SMS from **Get your money back**, at most 50 taps a month, through mNotify with Arkesel as backup.

**Architecture:** The Edge Function `sms-send` reserves a slot through an RPC that runs as the signed-in person; that RPC checks membership, Premium (`collect`), the phone and the allowance. The function then composes the text with a shared pure module, calls mNotify and then Arkesel, and records the outcome with a service-role function. One `sms_messages` row per operation id is the idempotency record.

**Tech Stack:** Postgres (pgTAP tests), Deno Edge Function, Vue 3 + vitest + Playwright.

**Spec:** `docs/superpowers/specs/2026-12-18-sms-reminders-design.md`

## Global Constraints

- Limit is 50 per shop per calendar month in `businesses.timezone`. A tap counts once.
- `sending` and `sent` count against the limit; `failed` does not.
- Only Ghana numbers: `0XXXXXXXXX` becomes `233XXXXXXXXX`; `233XXXXXXXXX` is kept; anything else gives `AZ_SMS_BAD_NUMBER`.
- Secrets live only in the function: `MNOTIFY_API_KEY`, `ARKESEL_API_KEY`, `SMS_SENDER_ID`, `APP_URL`.
- The text holds at most 160 characters when possible. The Mobile Money line is dropped first.
- No error's own text is shown on screen (`errorKey`).
- RLS is on for the new table, with no grants to API roles.

## Review Focus

- **Double tap or retry after a dropped connection:** exactly one row and one send. Tested in SQL with a repeated reserve, and in the unit test with a busy button.
- **Provider timeout:** the row stays `sending`, and a repeat answers `maybe_sent`. Tested in SQL with a reserve on a `sending` row.
- **Message 51 and two taps racing at 49:** the reserve locks the shop's row and refuses the 51st. Tested in SQL.
- **Customer with no phone or a foreign number:** a plain refusal, nothing counted. Tested in SQL.
- **Free-plan shop or non-member calling the function:** `AZ_FEATURE_OFF` or `AZ_FORBIDDEN`. Tested in SQL.

---

### Task 1: Database (`20261229000100_sms_reminders.sql`, test `0055_sms_reminders.test.sql`)

**Produces:**
- Table `sms_messages`: `id`, `business_id`, `contact_id`, `client_operation_id` unique, `phone`, `body`, `status` (`sending|sent|failed`), `provider`, `provider_ref`, `sent_by`, `month` date, `created_at`, `finished_at`.
- `sms_monthly_limit()` returns 50.
- `sms_ghana_number(text)` returns text or null.
- `rpc_sms_reserve(p_client_operation_id, p_business_id, p_contact_id)` returns jsonb. It is callable by authenticated users and its result is one of:
  - `{state:'reserved', id, phone, name, amount_minor, currency_code, shop, momo_number, token, used, limit}`;
  - `{state:'sent'|'maybe_sent', ...}` on a repeat.
  - It raises `AZ_SMS_BAD_NUMBER` or `AZ_SMS_USED_UP`.
  - On a repeat of a `failed` row, it sets the row back to `sending` and answers `reserved`.
- `sms_finish(p_id, p_status, p_provider, p_ref, p_body)` returns jsonb, callable only by the service role. On `sent` it writes `debt_reminders`.
- `rpc_sms_allowance(p_business_id)` returns `{used, limit}` to members.
- `rpc_admin_shop_sms(p_business_id)` returns `{used, limit}` and needs `view_shops` and `assert_admin_sees_shop`.

- [ ] Write the test: reserve, then repeat (same row, `maybe_sent`); finish `sent`, then repeat (`sent`, still 1 used); finish `failed`, then repeat (reserved again); bad number; 50 used refuses the 51st; free-plan shop refused; non-member refused; staff allowed; admin count; grants.
- [ ] Run it and see it fail. Write the migration and run `migration up --local`. Run the test and see it pass.

### Task 2: Text composer (`supabase/functions/_shared/smsText.ts`, test `src/features/tools/__tests__/smsText.spec.ts`)

**Produces:** `composeSms(input: {lang:'en'|'fr'|string, name, amount: string, shop, link, momoNumber?: string|null}): string`.

- [ ] Tests:
  - English text with the MoMo number fits within 160 characters.
  - A long shop name drops the MoMo line.
  - French wording.
  - Twi falls back to English.
- [ ] Implement the composer with templates inside the file. The money string is already formatted by the caller.

### Task 3: Edge Function `sms-send` (`supabase/functions/sms-send/index.ts`, `_shared/sms.ts`)

**Produces:** a POST body `{action:'status'|'send', business_id, contact_id?, client_operation_id?, lang?}`.
- `status` returns `{configured, used, limit}`.
- `send` returns `{state:'sent'|'maybe_sent', used, limit}` or `{error: AZ_*}`.
- `_shared/sms.ts` provides `sendSms(phone, text): Promise<{ok:true, provider, ref} | {ok:false, sure:boolean}>`. It calls mNotify first (`POST https://api.mnotify.com/api/sms/quick?key=…`). On a clear refusal or a connection failure before sending, it calls Arkesel (`POST https://sms.arkesel.com/api/v2/sms/send`, header `api-key`). A timeout gives `sure:false`.

- [ ] Write the function following `paper-read`.
- [ ] Format the money as `CUR 0.00` using the minor unit.
- [ ] Run `deno check` if deno is available; otherwise type-check by review.

### Task 4: Screen (`CollectView.vue`, `api.ts`, i18n en/fr/tw, `ShopDrawer.vue`)

- [ ] `src/features/tools/smsApi.ts`: `smsStatus(businessId)` and `sendSms(businessId, contactId, opId, lang)` through `functions.invoke('sms-send')`. Errors map to `AZ_*` keys.
- [ ] In Collect, when the status is configured, show the SMS-left line and an SMS button on each row that has a phone.
  - The confirm box shows the number and the preview from `composeSms`.
  - Send is busy while sending.
  - Each outcome has its own message; "used up" offers the WhatsApp button.
  - One op id per open box.
- [ ] Add the admin line "SMS this month: n of 50" in `ShopDrawer`.
- [ ] Unit test: a double tap calls `sendSms` once.
- [ ] Run the unit tests, type-check and lint, and the collect browser spec, where SMS is not configured locally so the button stays hidden.

### Task 5: Docs

- [ ] ADR-015: mark it built.
- [ ] `docs/SECURITY.md`: SMS keys and composed text.
- [ ] DATA_DICTIONARY: the `sms_messages` row.
- [ ] USER_GUIDE en/fr: a line on SMS.
- [ ] `.env.example`: the secret names.
- [ ] HANDOFF and the AGENTS checkpoint.
