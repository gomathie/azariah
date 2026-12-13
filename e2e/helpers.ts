import { execFileSync } from 'node:child_process'
import { expect, type Page } from '@playwright/test'

/**
 * Puts this throwaway account's shop on the kept-Plus list (20261220000100), as if it existed on 2026-12-14,
 * so a test can use Plus while payments are off. A new shop is on the free plan. LOCAL database only.
 */
export function keepPlusLocally(email: string) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  execFileSync('docker', ['exec', 'supabase_db_azaria', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-c',
    `insert into public.business_free_plus (business_id)
     select m.business_id from public.business_memberships m join auth.users u on u.id = m.user_id
     where u.email = '${email}' on conflict do nothing`])
}

export function uniqueEmail(prefix = 'e2e') {
  return `${prefix}-${Date.now()}-${Math.random().toString(36).slice(2, 8)}@example.test`
}

export const PASSWORD = 'password-123'

const SLOW = 30_000

/** Sign up a fresh user and create a business; ends on the Home screen. */
export async function signUpAndCreateBusiness(page: Page, businessName = "Ama's Provision Shop") {
  const email = uniqueEmail()
  await page.goto('/signup')
  await page.getByLabel('Email').fill(email)
  await page.getByLabel('Password', { exact: true }).fill(PASSWORD)
  await page.getByRole('button', { name: 'Create account' }).click()

  // Making an account and a shop are the slowest steps when many tests run side by side: each waits up to
  // 30 seconds instead of the usual 10.
  await expect(page).toHaveURL(/\/onboarding/, { timeout: SLOW })
  await page.getByLabel('Business name').fill(businessName)
  await page.getByRole('button', { name: 'Create business' }).click()

  // Set-up asks only for the name and the kind of shop, then goes straight to Home.
  await expect(page).toHaveURL(/\/$/, { timeout: SLOW })
  await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible({ timeout: SLOW })
  // A new account is reminded to confirm its email. Put it off so it does not cover the screen.
  const reminder = page.getByRole('dialog')
  await reminder.waitFor({ timeout: 8000 }).catch(() => {})
  if (await reminder.isVisible()) await reminder.getByRole('button', { name: 'Later', exact: true }).click()
  return { email }
}

/** As signUpAndCreateBusiness, then the shop keeps Plus (see keepPlusLocally) and the page reloads to read it. */
export async function signUpWithPlus(page: Page, businessName?: string) {
  const made = await signUpAndCreateBusiness(page, businessName)
  keepPlusLocally(made.email)
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible({ timeout: SLOW })
  return made
}

/** Opens Add: on a phone the + button opens a panel; on a computer the side menu opens the Add page. */
export async function openAdd(page: Page) {
  const button = page.getByRole('button', { name: 'Add', exact: true })
  if (await button.isVisible()) await button.click()
  else await page.getByRole('link', { name: 'Add', exact: true }).click()
}
