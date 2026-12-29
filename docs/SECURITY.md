# Security

The browser uses the publishable Supabase key. It cannot bypass membership checks. Financial tables have no insert or update grant for the signed-in role. Writes go through `rpc_*` functions that call `assert_member` and record `p_client_operation_id`.

## Product usage metrics

The app records an allow-listed feature visit or game start as a daily count for the current shop. It does not store the person, shop name, customer, transaction, or a raw event. `product_usage_daily` has RLS enabled and no direct API grants; a signed-in shop member can increment an allowed key through the idempotent `rpc_track_product_usage` function. The Admin Overview summary is available only to a platform admin who can see the whole platform. An admin limited to assigned shops cannot read it. Metrics are best effort, require a connection, and are not unique-person counts; a shop member can influence the totals. Rows older than 180 days are pruned during subsequent tracking writes.

## Who can do what

| Action | Owner | Manager | Staff | Viewer |
|---|---|---|---|---|
| Record a sale, expense, collection, or transfer | Yes | Yes | Yes | No |
| Reverse an entry | Yes | Yes | No | No |
| Invite a member | Yes | Yes, except the owner role | No | No |
| Export the business | Yes | No | No | No |

The last active owner cannot be demoted or removed. A membership id from another business is rejected. An account or category from another business is rejected.

## Typed text is data

Whatever a person types is stored as text and shown as text. It is never run as a query, a command, a formula, a link or markup.

| Risk | What stops it | Checked by |
|---|---|---|
| SQL injection | Every database function takes typed parameters. No function builds SQL from text. The app uses the Supabase client, which sends values separately from the query. | `0017_text_safety.test.sql`: SQL typed into a shop name, a customer name, a description and a note is stored word for word and no table or row is lost. |
| Search used as a pattern or a query | Search text is escaped before `LIKE`. | Same file: `' or '1'='1` matches nothing; `%` and `_` are literal. |
| Script injection (XSS) | Vue escapes all text. The app has no `v-html` and no `innerHTML`. The guides are parsed into plain data, not HTML. The Content Security Policy allows scripts from the site only. | Browser run 2026-11-22: a customer named `<img src=x onerror=alert(1)>` showed as text, no element was created, no script ran. `guide.spec.ts`. |
| Formula injection in downloads | Excel cells holding text are inline strings, never formulas. PDFs draw text only. | `xlsx.spec.ts`. |
| Filter injection | The one place a value is placed inside a filter string, the daybook's next-page cursor, accepts only an exact date, timestamp and id. | `safe.spec.ts`. |
| Redirect to another site after sign-in | Only a path inside the app is followed. | `safe.spec.ts`; browser run with `//evil.example` landed on Home. |
| Hidden or reordered text | Control characters, zero-width characters and direction overrides are removed, in the browser's single write path and again by database triggers. | `safe.spec.ts`, `0017_text_safety.test.sql`. |
| A phone field used for something else | The database accepts only digits, spaces and `+ ( ) . -`, at most 32 characters. The WhatsApp link uses digits only. | `0017_text_safety.test.sql`. |
| Oversized input | Length limits on every free-text column, and `maxlength` on inputs. | `0017_text_safety.test.sql`. |
| Known holes in libraries | `npm audit --omit=dev` reported 0 vulnerabilities on 2026-11-22. Run it before each release. | Manual. |

Rules for new code: never build SQL from text; never use `v-html`; put any new free-text column in a cleaning trigger with a length limit; validate a value before placing it in a filter string; add the hostile-input case to `0017_text_safety.test.sql`.

Not covered: email sign-in abuse controls are Supabase's defaults (username sign-in has its own locks; see "Usernames and username sign-in" below); two-step sign-in is not built; uploaded files do not exist yet.

## Sign-up without waiting for an email

People sign in straight after creating an account; the "Confirm email" switch in Supabase Auth is off on the cloud project by the owner's decision of 2026-11-23. The app then reminds them to confirm with a code, and they may put it off.

- The app never takes the browser's word that an email is confirmed. `rpc_email_confirmation()` reads the signed session: only a session that began from a code or link sent to the mailbox counts. Checked by `supabase/tests/0019_email_confirmation.test.sql` (11 assertions).
- What this costs: a person can register with an address they do not own or mistyped, and work in the app with it. The real owner of the address can take the account with "Forgot password?". No shop data is shared by email address, so nothing leaks to the address owner before that.
- A mistyped address that is never confirmed cannot receive a password reset. The reminder exists to catch this.
- Fake sign-ups need no mailbox. Supabase's rate limits are the only brake; a CAPTCHA is not set up.

## Links in emails

The reset and sign-in emails link to the app with a one-time token (`token_hash`). `src/features/auth/emailLink.ts` accepts only a known kind and a plain token, the app hands it to Supabase's verify call, and the router then removes it from the address. A token works once and expires after an hour. A used or old link shows "That link is too old" and the email form. Checked by `emailLink.spec.ts` and a browser run on 2026-11-24.

## Support team access

The support team can open any shop, by the owner's decision of 2026-11-23. See ADR-011, which replaces the consent rule of ADR-009.

| Right | What it allows |
|---|---|
| (any admin) | The overview counts, the shop directory, the list of accounts |
| `view_shops` | Open any shop and read it |
| `edit_shops` | Open any shop and do what its owner can do; includes reading |
| `suspend_shops` | Suspend or reactivate a shop, with a reason |
| `billing` | Discount codes, the payments switch for everyone or one shop, plan prices |
| superadmin | Every right, and adding, changing or removing admins |

What limits it:

- An admin reads or writes a shop only after opening it. The opening is audited against the admin, lasts two hours, and the owner sees it in Settings, Privacy and data.
- Rights are checked on every read and write, so removing a right or an admin takes effect at once, even with a shop open.
- A shop opened to look cannot be written to, also by a superadmin.
- What an admin writes is stored under the admin's own user id. Nobody signs in as another person and no password is shared.
- Only a superadmin manages admins, and never their own entry, so there is always at least one superadmin.
- No table that holds rights or open shops is readable or writable through the API.

What this costs: a stolen admin password with `edit_shops` can read and change every shop's records. Keep the team small, give `edit_shops` to few people, use a strong unique password for each admin, and remove people who leave. Two-step sign-in for admins is not built yet.

## Deleting an account

Since 2026-12-06 a superadmin can delete an account from the Admin console (`rpc_admin_delete_account`).

- Superadmin only (`assert_super_admin`); no right can be handed out for it.
- The admin types the account's email again and gives a reason. The database checks both.
- Refused: your own account, an account on the team, the owner of any shop, and any account that something in a shop's books points at (a shop it created, an entry, an invoice, a loan, a deposit, a payment) or that is an account manager. The function tries the deletion and turns the database's own foreign-key refusal into `AZ_ACCOUNT_HAS_RECORDS`, so a table added later is covered without a change here.
- No shop data is deleted by this function. Only the account, its profile, its sign-in sessions and its place as staff in a shop go.
- Audited as `account.deleted` with the email and the reason. The email stays in the audit trail on purpose: the record must say who was removed.
- Since 2026-12-12 the screen sends `p_client_operation_id`. A repeat of the same id returns the first answer, so a second tap or a retry does not try to delete the account again.

## Deleting a shop

Since 2026-12-12 a superadmin can delete a shop from the Admin console (`rpc_admin_delete_shop`).

- Superadmin only (`assert_super_admin`); no right can be handed out for it.
- The admin types the shop name again and gives a reason. The database checks both.
- The shop row is deleted. Tables that belong to the shop cascade. `commissions` is deleted first because it does not cascade. Paper photos in the private bucket `papers` are deleted too, after the function turns on Storage's delete switch for that statement.
- People who belonged to the shop keep their accounts.
- Audited as `shop.deleted` with the name and the reason. The audit row has no shop id, so it stays after the shop is gone.
- The screen sends `p_client_operation_id`. The stored result has no shop id, so a repeat still finds it after the shop is gone.

## Changing a shop's kind

Since 2026-12-12 an admin with the right `edit_shops` can change a shop's kind (`rpc_admin_set_business_type`), for a shop they may see.

- The owner cannot do this from the shop's own screens.
- Allowed kinds: `retail`, `food`, `services`, `salon`, `other`. A reason is required.
- Only `businesses.business_type` changes. Categories and entries already saved stay.
- Audited as `shop.type_changed` with the old kind, the new kind and the reason.
- The screen sends `p_client_operation_id`. A repeat of the same id returns the first answer.

## Payments and discount codes

See ADR-010.

| Who | Can | Cannot |
|---|---|---|
| Owner | Start the free trial, open a payment, check a discount code, see the shop's payments | Mark a payment paid, set a price, write any billing table |
| Manager | See whether Plus is on and the shop's payments | Pay or start a trial |
| Staff | See whether Plus is on | See payments, pay |
| Platform admin with `billing` | Make, list and switch off discount codes; turn payments on or off for everyone or one shop; set plan prices; see until when a shop has Plus | Give a shop Plus directly or mark a payment paid |
| Platform admin with `edit_shops`, shop open for changes | What the shop's owner can do, including starting a trial or a payment | Mark a payment paid |
| Paystack webhook | Report a payment | Change anything unless its signature is right and Paystack's verify call agrees on amount and currency |

- `paystack-webhook` is the only address in the project that takes no sign-in. It accepts POST only, checks the `x-paystack-signature` header (HMAC-SHA512 of the raw body with the secret key) before parsing, and logs the event type and reference, never the payload.
- `billing-checkout` and `billing-verify` need the signed-in person's token and act as that person, so row security applies. They accept calls from one origin, `APP_URL`.
- The checkout address must be on `paystack.com`, or the function refuses to return it. The return screen accepts a reference only in our own format.
- Paystack receives the owner's sign-in email, the amount, and the shop's id and product code. It receives nothing from the books.
- Secrets: `PAYSTACK_SECRET_KEY` is set with `supabase secrets set`. It is never in the repository and never in a `VITE_` variable. For a local trial it may sit in the gitignored `.env`; it is never a Cloudflare Pages variable.
- Known limit: a signed-in owner can try discount codes one after another. Codes are at least six characters and are never listed, but there is no rate limit yet. Give out codes that are hard to guess.
- Checked by `supabase/tests/0018_billing.test.sql` (53 assertions), `src/features/billing/__tests__` (16 tests), and a local run of the three functions with a dummy key on 2026-11-23.

## Azaria Plus switched by the team

- Only a platform admin with the right `plus` can switch Plus on or off for a shop (`rpc_admin_set_business_plus`). A superadmin gives that right; a shop owner, staff, an admin with other rights and an account manager without it are refused (`0032_plus_switch`).
- Switching on or off needs a reason. The change, who made it and the reason are in the audit trail.
- The table has no grants. A shop reads only whether the team set it (`plus_set` in its billing status), never the reason.
- Giving the right to a person lets them give Plus to any shop without payment. Give it to few people. An account manager who holds it can use it only on shops tagged to them (below).

## An account manager with admin rights

- An admin who is also an account manager, and not a superadmin, sees and acts on the shops tagged to them and no other (`0033_manager_admin_scope`; since `20261215000100` the two shop lists work this out once per request, not once per shop, with the same rule, `0037_admin_shop_list_speed`). The database decides this; the console only hides what would be refused.
- It holds in the two shop lists, in opening a shop, in the Plus, payments and suspend switches, and in the row-level check behind an opened shop, so moving a shop away closes it to them at once.
- The dashboard and the accounts list are refused to them: both cover every shop and every person.
- Rights that are not about one shop (prices, discount codes, payments for everyone) are not narrowed by this. Do not give `billing` to an account manager unless they should set prices for everyone.

## Early features

- A tool exists for a shop only while the team's switch is on and the shop has Plus (`has_feature`, ADR-015). Every function of every tool checks it first and raises `AZ_FEATURE_OFF` (`0034_early_features`). Hidden menus are not the control.
- The ten new tables have RLS on and no grants; they are read and written only through their functions. Only an admin with the right `plus`, who may see the shop, can set a switch, and each change is audited.
- **What a customer owes (`/c/<code>`)** and **a statement for a lender (`/s/<code>`)** use 22 random URL-safe characters, like `/r/`. `public_get_customer_statement` and `public_get_business_statement` are the only new functions a visitor can call. They return display fields and no ids, and the same empty answer for a code that is wrong, made up, stopped, or whose feature the team switched off.
- The customer page shows one customer's unpaid items, the shop's name and phone, and the mobile money number the shop typed. It shows nothing about other customers.
- The lender page shows the figures kept on the day the link was made. The shop cannot edit them; making a new link stops the old one. The page says the figures come from the shop's own entries and that Azaria has not checked them against a bank.
- **Logo and colour.** A logo is accepted only as a PNG or JPEG data URL of at most 120,000 characters, and a colour only as `#` and six lowercase hex digits; the database checks both and the app checks them again before use (`safeLogo`, `safeColour`). SVG, web addresses and anything else are refused, so a logo cannot carry script or call another site.
- `/c/*` and `/s/*` are sent with `X-Robots-Tag: noindex` and `Referrer-Policy: no-referrer`, and the pages add a `robots` noindex tag.
- Reminders are opened in the person's own WhatsApp. Azaria sends nothing and holds no messaging key.
- **Scan a paper (`paper`).** Photos are stored in the private Storage bucket `papers` (not public). Path first segment is the shop id; Storage RLS allows members to read, and writer roles only when `has_feature(..., 'paper')`. The helper `papers_business_id` is executable by authenticated so those policies can run. Allowed MIME types are JPEG and PNG only; the bucket caps size at 5 MB and the client shrinks before upload. Attachment rows are inserted and linked only through RPCs (`assert_feature` then membership); authenticated has no INSERT/UPDATE on `attachments`. Signed URLs for viewing are short-lived and created only for members. Print is read on the phone. When that finds no amount, the photo may be sent to Edge Function `paper-read` (JWT required). The function re-checks `rpc_my_features` for `paper`, then calls Google Cloud Vision with `GOOGLE_VISION_API_KEY` (never a `VITE_` name, never in the browser or Cloudflare). Without that secret, cloud reading answers `AZ_OCR_CLOUD_OFF` and the shop types the figures. The function does not post money and does not store the OCR text. Audit records `attachment.created` and `attachment.linked` with mime, size and ids — not raw OCR text. Undoing a sale or expense does not delete the file. Google receives the image only for that read, under the project’s Vision terms.
- **Basic logo branding & Pharmacy (`pharmacy`).** `rpc_get_branding` and `rpc_save_branding` require shop membership (`assert_member`) so every shop can set its logo and colour, while `hide_footer` is enforced server-side against `has_plus`. `stock_batches` has RLS on and zero grants to `anon` or `authenticated`; pharmacy RPCs call `assert_feature(..., 'pharmacy')` and clean free text (`generic_name`, `batch_no`, `unit_label`, `prescription_ref`) via `clean_text_columns` triggers.

## Customer share links

A shop member can share one invoice or receipt with a customer through a link (`/r/<code>`), an Azaria Plus feature.

- The code is 22 random URL-safe characters (128 bits from `gen_random_bytes`). Document numbers never work as links, so nobody can try `RCT-0001`, `RCT-0002`, and so on.
- `document_shares` has no grants. Members make, read and stop links only through `rpc_share_document`, `rpc_get_document_share` and `rpc_stop_sharing_document` (each checks membership; making one also checks `has_plus`). Every share and stop is audited.
- `public_get_shared_document` is the only function anonymous visitors can call. It returns the document's display fields (no ids) for an active link, and the same empty answer for a code that is wrong, made up or stopped.
- Stopping a link is final; sharing again makes a new code. A link keeps working if the shop's Plus later lapses, so a customer is not cut off from a receipt they were sent.
- `/r/*` is sent with `X-Robots-Tag: noindex` and `Referrer-Policy: no-referrer`, and the page adds a `robots` noindex tag.
- The page never shows a stand-in document: a failed or stopped link says so.

## Account managers

Account managers bring shops to Azaria and earn a share when those shops pay for Azaria Plus (ADR-013).

- An account manager is not an admin. `rpc_admin_*` functions refuse them, and they cannot open a shop.
- They see only: their own code and rate; for each shop they brought, its name, kind, the day it joined, whether it has been used lately, until when it has Plus, and what they earned from it; and their own earnings. No sale, customer, balance or entry, and no shop id.
- The four tables (`account_managers`, `account_manager_settings`, `shop_referrals`, `commissions`) have no grants and no policies. Only functions touch them.
- Only a superadmin adds a manager, sets a rate, assigns or moves a shop, records a payout or cancels a share. Each of these is in the audit trail.
- A share is written only inside `billing_mark_paid`, which no API role can call. The browser cannot create, change or pay a share.
- The limit on earning months is set only by a superadmin (`rpc_admin_save_commission_settings`) and is applied inside the database when a payment is marked paid; a manager can read it and cannot change it.
- `public_referral_inviter(code)` is the one function a visitor without an account may call. For a code in use it returns the manager's first name, and only if they set a name themselves; never an email, and nothing for an unknown code.
- A link at `/join/<code>` stores the code in the browser for 60 days. It holds no personal data.

## Customer deposits

Money a customer pays ahead (ADR-014).

- `customer_deposits`, `deposit_uses` and `v_customer_deposits` can be read by members of the shop only. Nobody writes to them directly; `rpc_record_deposit` and `rpc_use_deposit` check the caller's role in the shop (owner, manager or staff) and that the customer and the money account belong to that shop.
- A deposit is used automatically by a trigger in the database, never by the browser, so the phone cannot decide how much of a deposit pays a debt.
- A shop opened by a support admin to look takes no deposit (tested in `0016_support_access`).
- Each deposit and each use is in the audit trail (`deposit.received`, `deposit.used`).

## Supplier debts and closed books

`payables` and `payable_allocations` have RLS on, member select only, and no write grants. `rpc_close_books` is owner only and audited (`books.closed`). The closed-day rule is a trigger on `transactions`, so it holds on every write path. The right to correct closed days is set only by the owner (`rpc_set_closed_right`, audited) and cannot be written directly; the edit functions name the day being corrected in a transaction-local setting the app cannot set. `rpc_adjust_count` and `rpc_list_counts` need owner or manager; counting is open to owner, manager and staff.

## Isolation

Every business table has `business_id` and row level security. `auto_expose_new_tables` is false, so a new table stays hidden until its grant and policy are written. Tests for the earlier tables are in `supabase/tests/0003_rls.test.sql`.

## Secrets

`.env` is gitignored. `.env.example` has placeholders. The CI workflow writes a local demo key into `.env` on the runner and does not commit it. Do not run `supabase db reset --linked` or any destructive command against a remote project.

The cloud project `azaria` has a database password and a secret API key. The owner holds both; neither is in the repository, in `.env` files, or in the browser. The browser uses only the publishable key. On 2026-11-22 an anonymous request to nine cloud tables was refused (401, code 42501).

## SMS reminders

The mNotify and Arkesel keys and the sender name are Edge Function secrets (`MNOTIFY_API_KEY`, `ARKESEL_API_KEY`, `SMS_SENDER_ID`); the browser never sees them. The function acts as the signed-in person to reserve a message (`rpc_sms_reserve` checks membership, Premium, a Ghana number, a debt and the 50 a month under a per-shop lock) and records the answer with the service role (`sms_finish`, closed to everyone else). The text is built on the server from the shop's own figures, so a member cannot use the shop's registered sender name to send words of their own. `sms_messages` has RLS on and no API grants.

## What a person sees when something fails

The app never shows the text of an error. That text is written for developers and can name the database's address (a failed sign-in once showed "Failed to fetch" with the address in brackets). `errorKey()` in `src/utils/errorMessage.ts` turns every failure into one of our own sentences from `src/i18n`: no connection, wrong email, username or password, sign-in unavailable, too many tries, and a general one for anything it does not recognise. A screen shows `t(errorKey(e))`, never `e.message`. Tests: `src/utils/__tests__/errorMessage.spec.ts` and `e2e/sign-in-errors.spec.ts`.

The database's address and its public key are in every copy of the app by design; what protects the data is sign-in and the row rules, not hiding the address. Showing it in an error was still wrong: it confuses people and tells them nothing they can act on.

## Reading aloud and QR codes

The listen button uses the phone's own voice (the browser's speech engine); the words are not sent to Azaria or to anyone else by the app. An account manager's QR code is worked out and drawn in the browser, and holds only their public join link. Easy mode and "tour seen" are kept in the phone's storage under the person's id, and hold no figure from the books.

## Changing a password

- **While signed in**, Profile asks for the current password. It is checked by the auth server (`require_current_password = true`), which refuses a change that has no current password or a wrong one, so the check cannot be skipped by calling the API directly. The app also checks it first so the person gets a plain sentence.
- After a change, every other phone signed in to the account is signed out.
- **From a reset email**, no current password is asked: the person proved who they are by opening the link sent to their address. This is the way back in for someone who forgot it.
- New passwords are at least 8 characters, in the app and on the auth server.
- These are settings of the auth server. `supabase/config.toml` sets them for the local stack; on the cloud project they are switched on in the Supabase dashboard (Authentication), not by a migration.

## Usernames and username sign-in

ADR-019. A person with an email may choose a username and sign in with it or with their email.

- **Storage.** `usernames` (one row per person, unique lowercase name), `reserved_usernames` (names nobody may take) and `username_sign_in_failures` (tries at signing in). All three have RLS on and no grants to anon or authenticated; only SECURITY DEFINER functions reach them. Signed-in people record and read their own name through `rpc_set_username` and `rpc_my_username`. A username is fixed once saved (`AZ_USERNAME_FIXED`).
- **No lookup or listing by the API.** There is no public lookup, search or list of usernames. `username_find`, `username_sign_in_gate` and `username_sign_in_ok` are open to the service role only; `username_find` returns a user id or null and never an email.
- **The Edge Function `username-sign-in`** receives a username and password, looks up the account with the service role, reads its email on the server, signs in and returns `{ session }` only. The browser never receives an email through it. It runs with `verify_jwt = false` because the caller has no session yet.
- **The same answer and about the same time** for a wrong username, a wrong password and a locked name or connection: HTTP 401 `AZ_BAD_LOGIN`, after at least 500 ms plus 0–120 ms jitter. An unknown name makes one dummy sign-in against a fixed non-existent address so the work looks alike. A name that breaks the username rules is treated as an unknown name.
- **Never logged or returned:** usernames, emails, passwords, sessions and tokens. The function logs nothing. No response on failure carries an email or the reason. The connection key stored in `username_sign_in_failures.key` is a SHA-256 hash of the service-role key and the client address, never the raw address.
- **Where the counts live:** `username_sign_in_failures`, one row per try in scopes `username`, `connection` and `global`. A provisional `username` and `connection` row is written before the password is checked and counts as a failure unless `username_sign_in_ok` removes it; the `global` row always stays. Locks: 5 tries per username in 15 minutes, 20 per connection in 15 minutes, 100 in total in 5 minutes (`busy`, HTTP 503). Rows older than 24 hours are pruned on the next try. One username is checked under an advisory lock so two tries cannot both pass the last slot.
- **Email sign-in is untouched by the locks.** They cover `username-sign-in` only; Supabase's own limits still apply to email sign-in and password resets.
- **Per-end-user IP limits (optional).** Create a new-style secret API key (`sb_secret_…`) in the Supabase dashboard, turn on IP address forwarding for Auth, and set the function secret `USERNAME_SIGN_IN_SECRET_KEY` to that key (with the owner's go-ahead). The function then signs in with that key and sends `sb-forwarded-for` with the end-user address, so Supabase Auth counts tries per phone or computer. The gates above stay active in both cases. Without the secret the function signs in with the anon key as before.
- **Forgot password stays email-only.** Text without an at sign shows a fixed sentence telling the person to use the email address on the account, without calling the server, so it reveals nothing about whether an account exists.

## Customer and supplier names on entries

- `rpc_recent_customers` checks shop membership and returns only the contact IDs of the five most recently used active customers in that shop. The app still lets the person choose any active customer.
- Paid-now expenses and stock purchases accept an optional supplier ID. The database checks that it belongs to an active supplier contact in the current shop, then stores it on the transaction. Supplier contacts may be added by shop staff through the existing contacts insert policy; amounts and money movements still go through the expense RPC.
- The supplier-aware RPC records its original operation answer and uses a derived operation ID for the underlying expense. Replaying the same operation cannot change the supplier. Expense descriptions remain plain text and the existing safe text rules apply.

## Review of 2026-12-05

A pass over the database, the app and the payment functions, asked for by the owner. What was looked at, and what was found.

**Already in place, checked again**

- Every table has row security on. Visitors without an account can read nothing and can call two functions only: a shared document by its secret link, and the first name behind an account manager's code.
- Every function that runs with the database's rights names its search path and checks the caller (member of the shop, platform admin with a named right, or superadmin).
- **Typed commands are text.** No function builds a query from typed text; search boxes escape `%`, `_` and `\`. A name, note or search that contains SQL, markup or a shell command is stored and shown as the characters typed (`0017_text_safety`, `0031_security_hardening`). The app has no place that renders stored text as HTML, and the site's content policy forbids inline scripts.
- Every write that records money carries an operation id, and a repeated id returns the first answer instead of saving twice. The payment webhook checks Paystack's signature on the raw body, sets the amount itself and counts each reference once.

**Closed by `20261210000100_security_hardening.sql`**

- Seven helper and trigger functions were executable by everyone, the Postgres default. None could do harm when called; all are now closed to visitors.
- A shop owner could change the shop's row directly (name, kind, country, time zone), past the function that validates and audits a rename, and with a time zone nobody checked. The direct grant and its policy are gone; the app never used them (ADR-002).
- A limit on the size of `business_preferences.settings` (8 KB) and on the length of a profile name (120).
- Cleaning triggers on the four tables that hold typed text but had none (`account_managers`, `commissions`, `shop_referrals`, `platform_admins`).

**Closed in the app**

- **A retry is the same entry.** Screens made a new operation id on every tap. If the connection dropped after the database had saved an entry but before its answer arrived, tapping Save again saved a second copy. `callRpc` now remembers the id of a write that got no answer and reuses it when exactly the same values are sent again within 15 minutes (`src/lib/supabase/operationId.ts`).
- Changing a password asks for the current one (above).
- Reading aloud is off until a person switches it on (Settings, Azaria Plus).

**Known and left as they are**

- An owner or manager can add any existing Azaria account to their own shop by its email, and is told when no account has that email. This gives the added person access to that shop, never the other way round. Sign-up already says when an email has an account (owner's decision of 2026-11-23).
- Reasons typed by admins are kept in the audit trail as typed (trimmed, length-limited); the audit trail is read only by admins and shown as text.
- Admins have no second sign-in step yet.

**For the owner, in the Supabase dashboard (cloud)**: require the current password to change a password; minimum password length 8; leaked-password protection (needs the Pro plan).

## If something looks wrong

Stop using the affected business, export a copy if an owner still can, and review `audit_events` for `transaction.reversed`, `membership.invited`, `export.created`, and every action that starts with `support.`. There is no hosted incident process yet because there is no production project.

## Error tracking

Errors in the browser are sent to Sentry when `VITE_SENTRY_DSN` is set at build time; without it nothing is sent. `src/lib/monitoring.ts` turns off user details, cookies, headers, request bodies and query strings, drops console lines and typed text, and cuts every web address down to its path, so a report carries no figures, customer names or emails. There is no session replay and no performance tracing. The Sentry hosts are listed in `connect-src` in `public/_headers`.
