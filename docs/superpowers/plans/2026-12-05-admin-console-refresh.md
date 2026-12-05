# Admin Console Refresh (dashboard and shops) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Load `.claude/skills/vue-supabase-offline-pwa/SKILL.md` before any task.

**Goal:** The admin console opens on a dashboard that says what changed and what needs a person, and the shops list becomes a filterable table with one place to act on a shop.

**Architecture:** One new read function, `rpc_admin_dashboard`, returns counts, 30 days of daily figures and short "needs attention" lists, all counted in the database. `rpc_admin_list_businesses` gains filters and a total. The screens are rebuilt from small shared pieces (`StatTile`, `Sparkline`, `FilterChips`, `ShopDrawer`); charts are inline SVG, no chart library. Account managers (plan `2026-12-01-account-managers.md`, amended 2026-12-05) plug into the same shop drawer and add one column and one filter.

**Tech Stack:** Supabase Postgres (SECURITY DEFINER, pgTAP), Vue 3 + TS, Tailwind 4, Vitest, Playwright.

**Spec:** the owner's request of 2026-12-05 ("do a detailed review of the admin panel and build a plan to improve it and modernize the dashboard and shops view"), ADR-010, ADR-011.

## Review of the console as it is (2026-12-05)

Read from `src/features/support/*` and migrations `20261123000400`–`000700`.

**Overview**
1. Eight tiles of equal weight. "Team: 2" is as loud as "Shops: 140". Nothing says what is good, bad or new.
2. Counts only. No direction: an admin cannot see whether sign-ups rose or fell this week.
3. No money. With payments on, nobody can see what was collected, how many payments are stuck, or whose Plus ends soon.
4. No "needs attention". Shops that signed up and never recorded anything, accounts with no shop, pending payments: each needs a person, and each is invisible.
5. No recent activity. New shops and recent admin actions are a search away.

**Shops**
6. A column of tall cards capped at `max-w-4xl`, on a computer too. About three shops fit on a screen.
7. Search only, and only after pressing the button. No filter by status, Plus, activity or kind of shop; no count of results.
8. Every card carries the payments switch, three buttons and a hidden form. Rare actions crowd the list and a stray tap changes whether a shop pays.
9. The kind of shop and the sign-up date are fetched and never shown. "Last entry" is a date with no signal (active, quiet, never).
10. Suspending opens a form inside the card; on a phone it pushes the list down.

**Accounts and the rest**
11. Accounts has the same tall cards and no filter for "no shop yet" or "email not confirmed", the two groups worth chasing.
12. Section buttons use `role="tab"` with no tab panels: wrong for screen readers. They are navigation.
13. No account manager view (not built yet).

## Decisions taken (owner can overturn)

| # | Question | Decision | Why |
|---|---|---|---|
| A1 | Money on the dashboard | Shown only to admins with the `billing` right: collected in the last 30 days, payments pending, Plus ending in 7 days. | Money facts follow the money right (ADR-011). |
| A2 | Shop books on the dashboard | None. Counts and dates only, as today. | ADR-011: books are read only after opening the shop, and that is audited. |
| A3 | "Active" | A shop with an entry in the last 7 days. "Quiet": none for 30 days. "Never": no entry at all. | One meaning everywhere. |
| A4 | Where shop actions live | In a drawer opened from the row (side panel on a computer, bottom panel on a phone). The list has no switches. | One place to act; no stray taps. |
| A5 | Charts | Small inline SVG lines, drawn by a 30-line component. | A chart library would add weight to every admin load. |

## Global Constraints

- Every admin function starts with `perform public.assert_platform_admin(...)` and names the right it needs (ADR-011). Money keys are computed only when `public.platform_admin_can('billing')` (or the existing equivalent) is true; otherwise they are absent from the result.
- Lists: keyset pagination, page of 25, cap 50. Filters are typed parameters; search text is escaped before `ilike`.
- No shop money, customer or entry leaves the database in any console read.
- Admin copy in `en.json`, `fr.json`, `tw.json` under `support.*`.
- The console must work at 360 px wide and with a keyboard alone; `e2e/accessibility.spec.ts` gains the console once a local platform admin exists (owner's call, see AGENTS.md "Next").
- Migrations local until the owner says to push. Do not commit.

## Live data (added 2026-12-05)

The live Admin console is in use. Changes go out in two steps so it never breaks between a database push and a site deploy.

- **Add first, remove later.** The new `rpc_admin_list_businesses` signature is added *beside* the old three-argument one (Postgres allows both), and `rpc_admin_overview` stays. A later migration, pushed only after the new site is live, drops the old ones. This replaces the "dropped in the same migration" wording in Tasks 1 and 2.
- Everything in this plan reads. No shop row, payment or right is changed by a migration.
- New counts run over all shops; check each with `explain analyze` on a copy with 100k entries before pushing, and add an index only if the plan shows a full scan of `transactions`.

## Review Focus

1. **An admin without `billing`** gets a dashboard with no money keys, and the tiles for them are not rendered. Test `dashboard_hides_money_without_right`.
2. **A filter combined with search and "load more"** returns each shop once, in order. Test `filters_page_without_repeats`.
3. **A shop with no entries at all** is "Never", not "Quiet", and appears under "signed up, not started". Test `never_is_not_quiet`.
4. **Zero shops, zero payments** (a new database): the dashboard renders zeros and flat lines, no errors. Unit test `dashboard_empty_state`.
5. **A search term with `%`, `_` or a quote** matches literally. Test in `0017_text_safety.test.sql`.

---

## File Structure

| File | Responsibility |
|---|---|
| `supabase/migrations/20261206000100_admin_dashboard.sql` | `rpc_admin_dashboard`, new `rpc_admin_list_businesses` signature. |
| `supabase/tests/0025_admin_dashboard.test.sql` | pgTAP. |
| `src/features/support/api.ts` | Types and wrappers. |
| `src/features/support/ui/StatTile.vue`, `Sparkline.vue`, `FilterChips.vue`, `StatusPill.vue` | Shared pieces. |
| `src/features/support/DashboardPanel.vue` | Replaces `OverviewPanel.vue`. |
| `src/features/support/ShopsPanel.vue`, `ShopDrawer.vue` | Table, filters, drawer. |
| `src/features/support/AccountsPanel.vue` | Same table treatment and two filters. |
| `src/features/support/SupportConsoleView.vue` | Wider layout, real navigation semantics. |

---

### Task 1: Dashboard figures in the database

**Interfaces (produces):**

```
rpc_admin_dashboard() returns jsonb
{ shops: { total, active_7d, quiet_30d, never, suspended, new_7d, new_prev_7d },
  accounts: { total, new_7d, new_prev_7d, no_shop, unconfirmed },
  series: { days: [date x30], new_shops: [int x30], active_shops: [int x30] },
  attention: { not_started: [{ id, name, owner_email, created_at }] /* created 3–30 days ago, no entry, max 5 */,
               not_started_count, no_shop_count },
  recent_shops: [{ id, name, business_type, created_at }] /* 5 */,
  payments_on: boolean, team: int,
  money?: { collected_30d_minor, currency_code, paid_30d, pending_over_1d, plus_active, plus_ending_7d,
            ending: [{ id, name, plus_until }] /* max 5 */ } }   -- only with the billing right
```

- [ ] Tests first (`0025`): the three Review Focus database cases, plus `series_has_30_days`, `not_admin_refused`.
- [ ] Write the function (one `generate_series` of days left-joined to grouped counts; `active_shops` counts distinct shops per `business_date`). `rpc_admin_overview` stays until the screen no longer calls it, then is dropped in the same migration that ships the screen.
- [ ] `npx supabase test db` passes.

### Task 2: Shop list filters

**Interfaces (produces):**

```
rpc_admin_list_businesses(p_search text default null, p_limit int default 25, p_before timestamptz default null,
                          p_status text default null      /* 'active' | 'suspended' */,
                          p_plan text default null        /* 'plus' | 'free' */,
                          p_activity text default null    /* 'active' | 'quiet' | 'never' */,
                          p_kind text default null        /* a business_type */)
returns jsonb { total: int, rows: [...existing row..., activity: 'active' | 'quiet' | 'never'] }
```

The old three-argument function is dropped in the same migration; `listShops` in `api.ts` changes in the same commit. The result changes from an array to `{ total, rows }`; the wrapper accepts both for one release so a console opened against an older database still lists shops.

- [ ] Tests: `filters_page_without_repeats`, one test per filter, `bad_filter_value_is_invalid_input`.
- [ ] Function, grants, tests pass.

### Task 3: Shared pieces

- [ ] `Sparkline.vue` props `{ values: number[]; label: string }`: an SVG polyline, `role="img"` with `aria-label` = label; a flat line when every value is 0. Unit test: 30 zeros render one flat path; `[0, 5, 10]` puts the last point at the top.
- [ ] `StatTile.vue` props `{ label; value; delta?: number; hint?; tone?: 'good' | 'warn'; to? }`: big number, a "+12 on last week" line built from `delta`, optional sparkline slot. `delta` 0 or undefined shows no arrow.
- [ ] `FilterChips.vue` (`v-model`, options, `aria-pressed` buttons) and `StatusPill.vue`.

### Task 4: Dashboard screen

Layout, top to bottom:
1. **Needs attention** (only when something does): "7 shops signed up and have not started", "3 accounts have no shop", "2 payments pending for more than a day", "4 shops' Plus ends this week". Each is a link that opens the shops or accounts list already filtered.
2. **Four headline tiles:** Shops (with new this week against the week before), Active this week (with a 30-day line), Accounts, and Collected in 30 days (billing right) or Payments on/off.
3. **Two panels side by side on a computer:** "New shops, last 30 days" (line and total) and "Newest shops" (five rows, each opens the drawer).
4. Small print row: suspended, team, payments switch state.

- [ ] Unit test `dashboard_empty_state` and `money_tiles_hidden_without_key`.
- [ ] Build `DashboardPanel.vue`; remove `OverviewPanel.vue` and its i18n keys that are no longer used.

### Task 5: Shops table and drawer

- [ ] **List.** Search box that searches 300 ms after typing stops; chips for Status, Plus, Activity; "128 shops" count. At `md` and up a table (Shop and owner, Kind, Activity pill with last entry date, Plus until, Signed up); below `md` two-line rows with the same facts. A row is one button that opens the drawer. Filters live in the address (`?section=shops&activity=never`) so dashboard links and Back work.
- [ ] **Drawer** (`ShopDrawer.vue`, `role="dialog"`, focus trapped, Esc and Back close it): facts; Open / Open to edit; payments switch with the "same as everyone" line (moved from the card unchanged); Suspend or Reactivate with the reason form; account manager line once that plan lands.
- [ ] `AccountsPanel.vue`: same table treatment; chips "No shop yet" and "Email not confirmed" (needs `p_filter` on `rpc_admin_list_accounts`; add it in the Task 2 migration).
- [ ] `SupportConsoleView.vue`: `max-w-6xl`; navigation is `<nav>` of links with `aria-current="page"`, not tabs.

### Task 6: Checks and documents

- [ ] Phone (360 px) and computer browser run of every section with a local platform admin.
- [ ] `docs/ADMIN_GUIDE.md` + `.fr.md`, `docs/CHANGELOG.md`, `docs/HANDOFF.md`, `AGENTS.md`.
- [ ] lint, type-check, unit, SQL suite, build.

## Order

Tasks 1 and 2 (database) can ship first; the old screens keep working because `listShops` accepts both shapes. Tasks 3–5 are one release. Account managers Task 7 (console tab) should be built after Task 5 so it uses the drawer and table pieces.

## What was built (2026-12-05)

All six tasks are built and checked. Where the build differs from the text above:

- New function names instead of new signatures: `rpc_admin_search_businesses` and `rpc_admin_search_accounts` return `{ total, rows }`. A second `rpc_admin_list_businesses` with more optional values would have made the live console's three-value call ambiguous. The old functions and `rpc_admin_overview` stay until a later drop.
- Activity: active = an entry in the last 7 days; quiet = has entries, none in the last 7 days; never = no entry. (A1 said 30 days for quiet; one threshold is simpler.)
- `money.collected_30d` is a list per currency, not one amount.
- Search runs when the button is pressed, not 300 ms after typing.
- The line component is `ui/SparkLine.vue` (the linter wants two-word names). The test file is `0026_admin_dashboard.test.sql`.
- The account manager part of the shop panel is built (superadmin only). An account manager column and filter in the table are not.
