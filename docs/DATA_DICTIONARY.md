# Data dictionary

Amounts are minor units (`bigint`). GHS uses 2, so 100.00 is stored as 10000. A transaction `amount_minor` is always positive. The kind says what happened. A money movement is signed: money in is positive, money out is negative.

## Tables

| Table | What a row is |
|---|---|
| `profiles` | One row per signed-in user |
| `businesses` | Name, kind (`business_type`: retail, food, services, salon, pharmacy, events, other; the kind sets only the starting categories, and pharmacy also the Pharmacy tool), country, time zone, currency, minor unit. The kind is set at set-up; an admin with `edit_shops` can change it later through `rpc_admin_set_business_type`. |
| `business_memberships` | Who can open a business, and as which role |
| `business_preferences` | Extra settings for one business |
| `money_accounts` | Cash, Mobile Money, bank, or other |
| `categories` | Sale, everyday expense, or stock purchase |
| `contacts` | A customer or, with `kind` = `supplier`, a supplier |
| `payables` | The unpaid part of spending bought on credit: supplier, amount, the purchase entry. Members read; written only by `rpc_record_spend_on_credit` (ADR-021) |
| `payable_allocations` | How a supplier payment was applied to a payable |
| `transactions` | One business event. `contact_id` can name the customer on a sale/payment or supplier on spending; empty on a walk-in sale or spending with no known supplier. |
| `money_movements` | The signed change to one account |
| `receivables` | What a credit sale added to a customer's debt |
| `customer_deposits` | Money a customer paid ahead (ADR-014): `business_id`, `contact_id`, `amount_minor`, `currency_code`, `transaction_id` (the `deposit_received` entry, unique), `created_by`. Members read; only `rpc_record_deposit` writes. |
| `deposit_uses` | Each time part of a deposit paid a debt: `deposit_id`, `transaction_id` (the `deposit_used` entry), `amount_minor`. Written only by the database. |
| `credit_allocations` | How a payment, or a reversal, was applied to a receivable |
| `attachments` | Private paper photos for early feature `paper` (ADR-015): `business_id`, optional `transaction_id`, `storage_path` under bucket `papers` (`{business_id}/{id}.jpg|png`), `mime_type`, `size_bytes`, `created_by`. Members SELECT; writes only via `rpc_create_attachment` / `rpc_link_attachment`. |
| `audit_events` | Who did what, including reversals and exports |
| `sync_operations` | The client operation id and the stored result, so a retry does not post twice |
| `shop_people` | A person, the phone they use, and their role: `staff` or `manager` (shown as Admin). Staff is the default. Signing in still uses `business_memberships` |
| `documents` | One invoice or receipt for a sale or a payment. Amounts and the customer name are copied from that entry (or a validated customer selected when issuing the paper). Issuing a paper does not post money |
| `document_counters` | The last invoice number and the last receipt number for a business. Not readable from the app |

### Support access tables (2026-11-22)

| Table | What it holds |
|---|---|
| `platform_admins` | `user_id`, `is_super`, `rights` (any of `view_shops`, `edit_shops`, `suspend_shops`, `billing`), `note`, `added_by`, `created_at`. The support team. Not readable or writable through the API; a superadmin manages it through `rpc_admin_save_admin` and `rpc_admin_remove_admin`. |
| `support_sessions` | `admin_id`, `business_id`, `can_edit`, `opened_at`, `expires_at`. A shop an admin has open, for two hours. Not readable or writable through the API. |
| `business_payment_switches` | `business_id`, `payments_on`, `updated_at`, `updated_by`. Sets one shop apart from the general payments switch. No row means the shop follows the general switch. Not readable through the API. |
| `support_grants` | `business_id`, `granted_by`, `reason`, `created_at`, `expires_at`, `revoked_at`, `revoked_by`. History only since 2026-11-23: owners no longer grant access (ADR-011). Owners and managers of the shop can read their rows. |

Audit actions: `support.viewed`, `support.edit_opened`, `support.status_changed`, `support.searched`, `support.accounts_searched`, `admin.saved`, `admin.removed`, `billing.shop_payments_set`; older rows also hold `support.granted` and `support.revoked`.

### Billing tables (2026-11-23)

| Table | What it holds |
|---|---|
| `billing_products` | `code` (`plus_1m`, `plus_3m`, `plus_12m`), `months`, `amount_minor`, `currency_code`, `active`, `sort_order`. The periods on sale. Readable by any signed-in user; changed with SQL only. The seeded prices are placeholders. |
| `business_entitlements` | `business_id`, `plus_until`, `trial_used`, `updated_at`. One row per shop that ever had Plus. Members can read their own shop's row. Nobody can write it through the API. |
| `billing_payments` | `business_id`, `product_code`, `months`, `reference` (unique, `azp-` and 32 hex characters), `list_amount_minor`, `discount_code_id`, `percent_off`, `amount_minor`, `currency_code`, `status`, `channel`, `paid_at`, `created_by`. One row per attempt to pay. Owner and manager can read. |
| `discount_codes` | `code` (capitals and digits, 6 to 24), `percent_off` (1 to 100), `valid_until` (null means for ever), `max_uses` (null means no limit), `note`, `active`, `created_by`. Not readable through the API. |
| `billing_events` | `event_key` (unique), `event_type`, `reference`, `payload`, `received_at`, `processed_at`. What Paystack sent. The payload holds the payer's email and masked card or phone details, so no API role can read it. |
| `billing_settings` | One row. `payments_on` (false until the platform admin turns payments on for every shop), `updated_at`, `updated_by`. Not readable through the API; `rpc_billing_status` reports the switch. |

Payment status: `pending` when opened, `paid` once Paystack confirms it (or at once for a 100% code). `failed` is reserved; an abandoned checkout stays `pending` and is hidden from the owner after a day.

Audit actions added: `billing.trial_started`, `billing.paid`, `billing.discount_created`, `billing.discount_changed`.

### Email confirmation (2026-11-23)

- `email_confirmations`: one row per person whose email is proved. `user_id` (primary key, the Supabase Auth user), `email` (lower case; a row for an older address does not count), `confirmed_at`. Not tied to a shop. No grant and no policy: only `rpc_email_confirmation()` reads or writes it.
- `rpc_email_confirmation()` returns `{confirmed, email}` for the signed-in person. It writes the row only when the signed session shows the person came in through a code or link sent to the mailbox, or when Supabase's own confirmation email was followed.

### Loans (2026-12-05)

| Table | What it holds |
|---|---|
| `loans` | `business_id`, `lender_name` (1 to 120), `principal_minor`, `currency_code`, `taken_on`, `note`, `transaction_id` (the `loan_received` entry, unique), `created_by`. One row per loan. Members read; only `rpc_record_loan` writes. |
| `loan_repayments` | `business_id`, `loan_id`, `transaction_id` (the `loan_repayment` entry, unique), `principal_minor`. The part of a payment that came off the loan. Interest is not here; it is an `expense` entry. Members read; only `rpc_record_loan_repayment` writes. |

Transaction kinds added: `loan_received`, `loan_repayment`. Audit actions added: `loan.recorded`, `loan.repaid`. Error codes added: `AZ_EXCEEDS_LOAN`, `AZ_LOAN_HAS_REPAYMENTS`.

### Account managers (2026-12-05)

| Table | What it holds |
|---|---|
| `business_plus_switches` | Azaria Plus set for one shop by the team (ADR-010, amended): `business_id`, `plus_on`, `reason` (3 to 500), `updated_at`, `updated_by`. No row means the usual rule. No grants; only `rpc_admin_set_business_plus` writes. |
| `account_manager_settings` | One row: `default_percent` (5), `hold_days` (14), `min_payout_minor` (5000), `earning_months` (empty = no limit; 1 to 120 = months a shop earns for its manager, counted from `shop_referrals.assigned_at`). |
| `account_managers` | `user_id`, `code` (4 to 12 capitals and digits, unique), `percent` (null follows the default), `active`, `note`, `added_by`. |
| `shop_referrals` | One row per shop at most: `business_id`, `account_manager_id` (null when only a hint is kept), `percent` (null follows the manager), `source` (`code`, `link`, `admin`), `heard_from` (what the owner typed at set-up), `assigned_by`, `assigned_at`. |
| `commissions` | One row per paid payment of a linked shop: `payment_id` (unique), `account_manager_id`, `business_id`, `base_amount_minor`, `percent`, `amount_minor`, `currency_code`, `status` (`owed`, `paid_out`, `cancelled`), `payable_at`, `paid_out_at`, `paid_out_by`, `payout_reference`, `cancel_reason`. |

All four are closed to the API. Audit actions added: `account_manager.saved`, `.activated`, `.deactivated`, `.settings_saved`, `shop.referred`, `shop.referral_changed`, `commission.shop_rate_set`, `commission.earned`, `commission.paid_out`, `commission.cancelled`. Error code added: `AZ_CODE_TAKEN`.

### Other additions of 2026-12-05

- `rpc_update_business_name(p_client_operation_id, p_business_id, p_name)`: the owner corrects the shop's name. Audit action `business.renamed`. Papers already issued keep the name they were issued with.
- `rpc_admin_set_business_type(p_business_id, p_business_type, p_reason, p_client_operation_id)`: an admin with `edit_shops` corrects the shop's kind. Audit action `shop.type_changed`. Categories and entries stay.
- `rpc_admin_delete_shop(p_business_id, p_name, p_reason, p_client_operation_id)`: a superadmin deletes a shop and its books. Audit action `shop.deleted` with no shop id.
- `rpc_admin_dashboard()`, `rpc_admin_search_businesses(...)`, `rpc_admin_search_accounts(...)`: reads for the Admin console. Index `transactions_day_business_idx (business_date, business_id)`. The older `rpc_admin_overview`, `rpc_admin_list_businesses` and `rpc_admin_list_accounts` are still there and can be dropped once the new console is live.
- A shop's activity, everywhere: **active** = an entry in the last 7 days; **quiet** = has entries, none in the last 7 days; **never** = no entry.

### Product usage metrics (2026-12-29)

| Table | What it holds |
|---|---|
| `product_usage_daily` | One aggregate per shop, UTC day, and allow-listed feature or game key. Only `event_count` is retained; no person or raw event. RLS is enabled and API roles have no direct grants. Rows older than 180 days are pruned by later tracking writes. |

- `rpc_track_product_usage(p_client_operation_id, p_business_id, p_usage_kind, p_usage_key)`: signed-in shop member only; increments one allow-listed feature visit or game start and records the operation for replay.
- `rpc_admin_usage_summary(p_days)`: unrestricted platform admin only; returns global totals, top feature and game, and ranked counts for 1–90 days (30 by default). No shop identifiers or names are returned.

### Early features (2026-12-05, ADR-015)

All ten tables have `business_id`, RLS on and no grants; only their functions read and write them.

| Table | What a row is |
|---|---|
| `business_features` | One early feature switched on for one shop: `feature`, `enabled_at`, `enabled_by`. |
| `collect_settings` | How customers pay the shop: `momo_number`, `momo_name`, `remind_every_days` (1 to 60, 7 if unset). |
| `debt_reminders` | One reminder a person sent to one customer, with who and when. |
| `sms_messages` | One SMS reminder (ADR-015, Premium): `client_operation_id` (unique, the idempotency record), `phone` (233XXXXXXXXX), `body`, `status` (`sending`, `sent`, `failed`), `provider` (`mnotify`, `arkesel`), `provider_ref`, `month` (shop's time zone). `sending` and `sent` count against 50 a month. RLS on, no API grants; written by `rpc_sms_reserve` and `sms_finish`. |
| `customer_statement_shares` | A customer's "what you owe" link: `token`, `revoked_at`. |
| `business_branding` | `logo` (small PNG or JPEG as text), `colour` (`#rrggbb`), `hide_footer`. Logo and colour are open to every shop; `hide_footer` applies only with Plus. |
| `business_pay_details` | One row per shop: `bank_name`, `account_name`, `account_number`, `bank_branch`, `momo_number`, `momo_name`. A bank needs name, account name and number together; a Mobile Money name needs a number. RLS on, no API grants: read with `rpc_get_pay_details` (any member) and in `document_payload` as `pay_to` (invoices only); written by `rpc_set_pay_details` (owner or manager, idempotent, audited without the numbers). Free for every shop. |
| (changing a sale) | No table: `rpc_correct_sale` (owner or manager, idempotent) undoes the old sale through `rpc_reverse_transaction` with the reason typed by the app ("Changed") and records the corrected one through `rpc_create_sale_with_items`, in one transaction, with operation ids derived from the one sent; audit `sale.corrected`. Refused with `AZ_SALE_HAS_PAYMENTS` while a later payment or deposit is applied to the sale's debt (`sale_paid_later`, closed to API roles). `rpc_get_sale_for_change` (any member) returns the sale for the form and `blocked`. |
| `expense_lines` | What a spending entry bought (ADR-018): `name`, `quantity` (2 decimals), `unit_price_minor`, `line_minor`, optional `stock_item_id` (stock purchases only), `previous_cost_minor` (the item's buying price before, for undo). RLS on, no API grants; written only by `save_expense_lines` inside `rpc_record_expense` / `rpc_record_stock_purchase` (`p_lines`), read with `rpc_expense_lines`. Also: `stock_items.cost_minor` (buying price), movement kind `purchase_undone`, `rpc_recent_expense_descriptions`, `rpc_possible_double_expense`. |
| `sale_discounts` | One row per discounted sale, keyed by `transaction_id`: `subtotal_minor` (before the discount), `discount_minor` (above 0, below the subtotal), `percent` (numeric(5,2), empty when typed as money). The sale's own amount is what the customer pays. RLS on, no API grants: written once inside `rpc_create_sale_with_items` (Premium only), read in `document_payload` as `discount` and summed in `rpc_report_sales` as `discount_minor`. |
| `day_closes` | One count of the money: account, `expected_minor`, `counted_minor`, note, who and when. |
| `stock_items` | One item on the shelf: `name` (unique per shop among items not removed), optional `generic_name`, `unit_label`, `pack_size`, `quantity`, `low_at`. |
| `stock_batches` | One batch/lot of a stock item (`batch_no`, optional `expiry_date`, `is_active`). Balance derived from `stock_movements`. |
| `stock_movements` | One change to an item (and optional `batch_id`): `kind` (`in`, `sold`, `count`, `undone`, `expired`), `quantity`, who and when. `transaction_id` is set when a sale took the stock (`sold`) or when undoing that sale put it back (`undone`, pointing at the reversal). Written for a sale only by `rpc_create_sale_with_items`, which deducts active batches earliest-expiry-first (FEFO) when present. |
| `business_statement_shares` | A lender's link: `token`, `months`, `snapshot` (the figures kept that day), `revoked_at`. |
| `tax_settings` | `rate_percent` the owner typed (0 to 50). |

Functions: `rpc_my_features`; `rpc_admin_business_features`, `rpc_admin_set_business_feature`; `rpc_collect_list`, `rpc_save_collect_settings`, `rpc_log_reminder`, `rpc_share_customer_statement`, `rpc_stop_customer_statement`, `rpc_get_customer_statement_share`, `public_get_customer_statement`; `rpc_get_branding`, `rpc_save_branding`; `rpc_close_day`, `rpc_day_summary`; `rpc_week_summary`; `rpc_stock_list`, `rpc_save_stock_item`, `rpc_stock_move`, `rpc_remove_stock_item`; `rpc_pharmacy_dashboard`, `rpc_save_pharmacy_item`, `rpc_receive_pharmacy_batch`, `rpc_write_off_expired`; `rpc_business_statement`, `rpc_share_business_statement`, `rpc_stop_business_statement`, `public_get_business_statement`; `rpc_my_shops_summary`; `rpc_tax_summary`, `rpc_save_tax_rate`; `rpc_create_attachment`, `rpc_link_attachment`, `rpc_list_attachments` (early feature `paper`; private Storage bucket `papers`). Errors: `AZ_FEATURE_OFF`, `AZ_NAME_TAKEN`, `AZ_NOT_ENOUGH_STOCK`. `document_payload` now also returns `branding`, and `transactions` carries optional `prescription_ref` for pharmacy sales. Early features include `paper` (Scan a paper) and `pharmacy` (Pharmacy & expiry).

### Usernames (2026-12-21, ADR-019)

All three tables have RLS on and no grants to anon or authenticated; only SECURITY DEFINER functions reach them.

| Table | What it holds |
|---|---|
| `usernames` | One row per person who chose a username: `user_id` (primary key, `auth.users`, cascade on delete), `username` (unique, lowercase, 3 to 20 characters, letter first, then `a-z`, `0-9`, `.` and `_`), `created_at`. Fixed once saved. |
| `reserved_usernames` | Names nobody may take: `name` (primary key). Seeded with admin, administrator, support, azaria, azariabooks, help, root, system, official, staff, owner, moderator. |
| `username_sign_in_failures` | Tries at signing in with a username: `id` (identity), `scope` (`username`, `connection`, `global`), `key` (the name, a hashed connection key, or `all`), `failed_at`. A provisional `username` and `connection` row counts as a failure unless `username_sign_in_ok` removes it; the `global` row stays. |

Functions: `rpc_set_username(p_username, p_client_operation_id)` and `rpc_my_username()` (signed-in people, ADR-019; replay recorded in `sync_operations` with `business_id` null); `username_find(p_username)`, `username_sign_in_gate(p_username, p_connection_key)` and `username_sign_in_ok(p_attempt, p_connection)` (service role only). Error codes: `AZ_USERNAME_INVALID`, `AZ_USERNAME_RESERVED`, `AZ_USERNAME_TAKEN`, `AZ_USERNAME_FIXED`.

`rpc_recent_customers(p_business_id)` returns up to five recently used active customer IDs for that shop; it does not expose a cross-shop list.

## Status

- Transaction status: `posted` or `reversed`. A reversal is a new posted transaction of kind `reversal`. The original becomes `reversed`.
- Document kind: `invoice` or `receipt`. Document status: `issued` or `void`. Reversing the entry sets its papers to `void`. Numbers are not reused.
- Membership status: `active`, `invited`, or `removed`. Invites in the current function create an `active` row because the person must already have an account.
- Membership role: `owner`, `manager`, `staff`, `viewer`.

## Views

- `v_account_balances`: sum of movements for each account. There is no stored balance.
- `v_customer_balances`: receivable amount minus allocations, ignoring reversed receivables.
- `v_customer_deposits`: per customer, deposits minus what was used from them, counting only entries that still stand. A customer with nothing paid ahead has no row. The dashboard key `customer_deposits_minor` is its sum.
- `v_loan_balances`: one row per loan whose entry still stands, with `repaid_minor` (posted payments only) and `outstanding_minor`. An undone loan is absent.

- `v_payables`: each payable's amount, paid (posted payments only) and outstanding, for purchases that still stand.

## Added 2026-12-24

- `businesses.books_closed_on` (date, null = all open): nothing new can be dated on or before it.
- `business_memberships.may_change_closed`: a manager or staff member who may also undo or edit entries in closed days.
- `v_supplier_advances`: per posted supplier payment, what is not yet used on a debt (not readable through the API).
- `transactions.charge_for_id`: on a charge, the entry it was paid for.
- Entry kinds `supplier_payment` and `count_adjustment`.
- `day_closes.adjustment_transaction_id`: the entry that wrote a count difference into the books.

## Dates

`occurred_at` is UTC. `business_date` is that moment in the business time zone, set inside the RPC.
