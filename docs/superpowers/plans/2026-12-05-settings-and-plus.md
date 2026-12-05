# Settings, Profile and Paid-Plan Prompts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Load `.claude/skills/vue-supabase-offline-pwa/SKILL.md` before any task.

**Goal:** Settings and Profile become one tidy, grouped place where each thing lives once, and a shop that would gain from Azaria Plus is told so at the right moment, honestly and without nagging.

**Architecture:** Part A is front end only: a shared `SettingsRow` and grouped lists, with the duplicated links removed. Part B adds one small read (`rpc_billing_status` already returns what is needed) and three prompt surfaces that all ask one function, `plusPrompt()`, whether to show anything. Nothing in the browser grants Plus (ADR-010); while payments are off, no prompt is shown at all.

**Tech Stack:** Vue 3 + TS, Pinia, vue-i18n (en, fr, tw), Tailwind 4, Vitest, Playwright.

**Spec:** the owner's request of 2026-12-05 ("on the settings or profile pages things need to be optimized"; "about shop flow, how to encourage paid usage"), ADR-010, the Plus plan `2026-11-23-azaria-plus-easy-mode-paystack.md`.

## Review of the screens as they are (2026-12-05)

**Settings (`SettingsView.vue`)**
1. Nine links in one flat list with no groups, icons or hints: Business, People, Money accounts, Plus, Sync, Profile, Privacy, Help, About.
2. "Download all my data" is the only filled button on the page, so the rarest action looks like the main one.
3. Help and About are here, in Profile, and in the profile menu.

**Profile (`ProfileView.vue`)**
4. Shows the email and nothing else about the person: no name, no way to change the password while signed in.
5. Half the page is guide links that also sit in Settings and the profile menu.

**Business settings (`BusinessSettingsView.vue`)**
6. Name, country, currency and time zone are four plain paragraphs. The shop's name cannot be changed (a spelling mistake at set-up is permanent). The kind of shop is not shown.
7. Country code "GH" and "Africa/Accra" are shown raw.
8. Page widths differ: Settings `max-w-4xl`, Business `max-w-lg`, so rows jump in width on a computer.

**Upgrade (`UpgradeView.vue`)**
9. One sentence of introduction, then prices. It never says what Plus gives.
10. The free trial is a grey secondary button above the price list; the strongest offer is the quietest thing on the page.
11. Nothing elsewhere in the app mentions Plus except the customer-link button on a receipt.

## What Plus gives today

Only one thing is built: **customer links for invoices and receipts** (`/r/:token`). The easy-mode features of the Plus plan (phases 3–5) are not built. Prompts must sell only what exists; the benefits list is data, and a feature is added to it in the same change that ships the feature.

## How to encourage paid use (recommendation)

| Lever | What it is | Status in this plan |
|---|---|---|
| Say what Plus is | A benefits list on the upgrade screen, in plain words, with the price as "about GHS 1 a day". | Task 4 |
| Trial first | The free trial is the main button until it is used; paying comes after. | Task 4 |
| Ask at the moment of need | When a person taps a Plus feature without Plus, explain it there and offer the trial. One tap, not a trip through Settings. | Task 5 |
| One quiet reminder | A dismissible card on Home after the shop has real use (20 entries) and has never tried Plus. Dismissed means gone for 30 days. | Task 5 |
| Do not let it lapse silently | 7 days before the end, and during grace: a line on Home with "Renew". | Task 5 |
| A person who follows up | Account managers see which of their shops end soon (account managers plan, amendment 2026-12-05). They earn on renewals, so they chase them. | Other plan |
| Longer periods | 6 and 12 months already priced lower per month; show "saves GHS X". | Task 4 |

**Never behind Plus** (protects trust, and the product's purpose): recording sales and spending, seeing who owes, the daybook, basic reports, and "Download all my data".

**Owner's decision needed before more is gated:** which existing free features, if any, become Plus (candidates: PDF and Excel report downloads, more than one extra person on a shop, invoices). This plan gates nothing new.

## Global Constraints

- No prompt of any kind while `status.payments_on` is false or for a shop whose switch is off (ADR-010): the status already says so.
- Prompts are shown to the owner only (`status.can_pay`); staff cannot pay and must not be nagged.
- At most one Plus prompt on a screen. Dismissals are per shop, in `localStorage` (`azaria.plusPrompt.<shopId>`), wrapped in try/catch.
- No dark patterns: no countdown timers, no fake scarcity, every prompt has a plain "Not now".
- Copy in all three languages; plain words ("Try it free for 14 days", never "Unlock premium").
- Touch targets `min-h-12`; rows are links, not divs with click handlers.

## Live data (added 2026-12-05)

- Part A changes screens only, except the rename function, which is new and touches a shop's name only when its owner saves a new one. Old invoices and receipts keep the name they were issued with (`documents.business_name` is a copy), so renaming never rewrites a paper already sent.
- Part B shows nothing while payments are off, which is the live state today. Turning payments on stays a platform admin's decision (ADR-010).

## Review Focus

1. **Payments off** → Home, receipts and Settings show no Plus prompt and the Settings row reads "Free for now". Test `no_prompt_when_payments_off`.
2. **A staff member** never sees a prompt. Test `no_prompt_for_staff`.
3. **Dismissed yesterday** → hidden; **dismissed 31 days ago** → shown again; **storage blocked** → shown, no crash. Test `dismissal_lasts_30_days`.
4. **Trial already used** → the prompt offers paying, not a trial that will be refused. Test `prompt_after_trial_used`.
5. **Renaming the shop to an empty name or 121 characters** is refused before sending and by the database. Tests in Task 2.

---

## File Structure

| File | Responsibility |
|---|---|
| `src/components/ui/SettingsRow.vue` | One row: icon, title, hint, optional value on the right, chevron. |
| `src/features/settings/SettingsView.vue` | Grouped list. |
| `src/features/settings/ProfileView.vue` | The person: name, email, password, language, sign out. |
| `src/features/settings/BusinessSettingsView.vue` | Editable name; readable country and time zone. |
| `supabase/migrations/20261207000100_rename_business.sql` + test | `rpc_update_business_name` (only if no such function exists). |
| `src/features/billing/plusPrompt.ts` | `plusPrompt(input): 'none' | 'trial' | 'pay' | 'ending' | 'grace'` and dismissal helpers. |
| `src/features/billing/PlusPromptCard.vue`, `PlusBenefits.vue`, `benefits.ts` | Prompt card, benefits list, the list's data. |
| `src/features/billing/UpgradeView.vue`, `src/features/dashboard/HomeView.vue`, `src/features/documents/DocumentView.vue` | Surfaces. |

---

## Part A — Settings and Profile

### Task 1: Grouped Settings

Groups and rows (title — hint):

- **Your shop:** Shop details — "Name, phone, ways customers pay"; People — "Who can use this shop"; Money accounts — "Cash, MoMo and bank".
- **Azaria Plus:** one row with the state on the right ("Free for now" / "Until 4 March" / "Try it free").
- **This phone:** Language (value shown, opens the picker in place); Saved on this phone — "3 entries waiting to send" from the sync store.
- **You:** Profile — the email; Sign out.
- **Help:** User guide; Help; About Azaria; Privacy.
- **Your records** (owner only): "Download all my data" as a row with a hint, not a filled button.

- [ ] Unit test: owner sees six groups; staff sees no "Your records"; with payments off the Plus row reads "Free for now".
- [ ] `SettingsRow.vue` (`to?: RouteLocationRaw`; renders `RouterLink` or `button`), then `SettingsView.vue`. All settings pages use `max-w-2xl mx-auto`.

### Task 2: Shop details that can be corrected

- [ ] Check for an existing rename function; if none, migration `rpc_update_business_name(p_business_id uuid, p_name text) returns jsonb` (owner only, `clean_text`, 1–120 characters, audited as `business.renamed`), pgTAP: owner renames, manager refused, empty and 121 characters refused, support refused (`0016`).
- [ ] `BusinessSettingsView.vue`: name in an input with Save (owner); kind of shop shown; country as a name via `Intl.DisplayNames`; "Ghana time (Accra)" style time zone; currency as "Ghana cedi (GHS)". Phone and payment methods unchanged.

### Task 3: Profile is about the person

- [ ] Name (saved to `profiles.display_name` through the existing update path or a small `rpc_update_my_profile`), email (read only), "Change password" (current session; `supabase.auth.updateUser({ password })`, same rules as the reset screen), language, sign out. Guide and About links leave this page (they live in Settings → Help and the profile menu).
- [ ] Unit test for the password form rules; browser check at 360 px.

## Part B — Paid-plan prompts

### Task 4: An upgrade screen that says what you get

- [ ] `benefits.ts`: `PLUS_BENEFITS = [{ key: 'customerLinks', icon: 'paper' }]` with a comment: add an entry only when the feature ships. `PlusBenefits.vue` renders title and one line each from i18n.
- [ ] `UpgradeView.vue` order: state line → benefits → **trial as the primary button** while `trial_available` ("Try it free for N days. No payment now.") → plans with "about GHS X a day" and "saves GHS Y" on longer periods (computed with bigint from the listed prices, never typed in) → code → pay → history.
- [ ] Unit test: per-day and saving figures for the three seeded prices; trial button is primary only when available.

### Task 5: Prompts at the right moment

**Interface:** `plusPrompt({ status, entryCount, dismissedAt, now }): 'none' | 'trial' | 'pay' | 'ending' | 'grace'`.
Rules, first match wins: payments off or cannot pay → `none`; `in_grace` → `grace`; has Plus and 7 days or fewer left → `ending`; has Plus → `none`; dismissed within 30 days → `none`; fewer than 20 entries → `none`; `trial_available` → `trial`; else `pay`. `grace` and `ending` ignore dismissal for longer than 3 days.

- [ ] Unit tests: the four Review Focus cases plus one per rule.
- [ ] `PlusPromptCard.vue` (title, one line, main button to `/settings/plus`, "Not now"). Home shows it under the summary; `entryCount` comes from a count already on the dashboard payload or, if absent, the length-capped recent entries (20 is enough to know).
- [ ] `DocumentView.vue`: the customer-link button without Plus opens a small panel that explains customer links and offers the trial in place (calls `startTrial`, then creates the link) instead of only stating that Plus is needed.

### Task 6: Checks and documents

- [ ] `e2e/settings-and-reports.spec.ts`: update for the grouped list; add rename and language change.
- [ ] `docs/USER_GUIDE.md` + `.fr.md` (Settings section), `docs/CHANGELOG.md`, `docs/HANDOFF.md`, `AGENTS.md`.
- [ ] lint, type-check, unit, SQL suite, Playwright, build.

## Order

Part A (Tasks 1–3) ships alone and changes nothing about money. Part B needs payments on to be visible, so it can ship dark at any time.

## What was built (2026-12-05)

All six tasks are built and checked. Where the build differs from the text above:

- The Home card appears after 5 entries, not 20: Home already loads 5, so no extra read is needed.
- `rpc_update_business_name` takes a `p_client_operation_id` first, like every other write.
- Tests: `0025_rename_business.test.sql` (not `0016`), `plusPrompt.spec.ts`, `password.spec.ts`, `SettingsView.spec.ts`.
- Language is changed in Profile; Settings shows the current one and links there.
