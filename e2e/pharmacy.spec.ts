import { execFileSync } from 'node:child_process'
import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness, signUpWithPlus } from './helpers'

const DB_CONTAINER = 'supabase_db_azaria'

function switchPharmacyOn(email: string) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  execFileSync('docker', [
    'exec',
    DB_CONTAINER,
    'psql',
    '-U',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-c',
    `insert into public.business_features (business_id, feature)
     select m.business_id, 'pharmacy' from public.business_memberships m join auth.users u on u.id = m.user_id
     where u.email = '${email}' on conflict do nothing`,
  ])
}

async function noSeriousProblems(page: Page) {
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])
}

test.skip(!!process.env.CI, 'needs the local database container')

test('selecting pharmacy at setup seeds pharmacy categories immediately', async ({ page }) => {
  const email = `zqe-pharm-${Date.now().toString(36)}@example.test`
  await page.goto('/signup')
  await page.getByLabel('Email').fill(email)
  await page.getByLabel('Password').fill('TestPass123!')
  await page.getByRole('button', { name: 'Create account' }).click()
  await expect(page).toHaveURL(/\/onboarding/, { timeout: 30_000 })

  await page.getByLabel('Business name').fill('Zqe Care Pharmacy')
  await page.getByLabel('What do you do?').selectOption('pharmacy')
  await page.getByRole('button', { name: 'Create business' }).click()
  await expect(page).toHaveURL(/\/$/, { timeout: 30_000 })
  // A new account is reminded to confirm its email; put it off so it does not cover the form (as in helpers.ts).
  const reminder = page.getByRole('dialog')
  await reminder.waitFor({ timeout: 8000 }).catch(() => {})
  if (await reminder.isVisible()) await reminder.getByRole('button', { name: 'Later', exact: true }).click()

  await page.goto('/add/sale')
  await page.getByRole('button', { name: 'More options' }).click()
  await expect(page.getByLabel('Category').locator('option', { hasText: 'Prescriptions' })).toBeAttached()
})

test('pharmacy batches, expiry radar, pack conversion and prescription ref stay gated until switched on', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Pharma Plus')
  await page.goto('/tools/pharmacy')
  await expect(page).toHaveURL(/\/$/)

  switchPharmacyOn(email)
  await page.goto('/tools/pharmacy')
  await expect(page.getByTestId('pharmacy-summary')).toBeVisible()
  await noSeriousProblems(page)

  await page.getByTestId('pharmacy-add-item').click()
  await page.getByLabel('Medicine or item name').fill('Panadol 500mg')
  await page.getByLabel('Generic name (optional)').fill('Paracetamol')
  await page.getByLabel('Selling unit').fill('Card')
  await page.getByLabel('Units per pack').fill('10')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Medicine saved.')).toBeVisible()

  await page.getByTestId('pharmacy-receive-btn').click()
  await page.getByLabel('Batch number').fill('BN-2026A')
  await page.getByLabel('Boxes / packs').fill('1')
  await expect(page.getByTestId('pharmacy-unit-preview')).toContainText('10 Card')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('pharmacy-batch-row')).toContainText('BN-2026A')

  await page.goto('/add/sale')
  await expect(page.getByTestId('sale-rx-ref')).toBeVisible()
  await page.getByTestId('sale-rx-ref').locator('input').fill('RX-901')
  await page.getByLabel('Sale amount').fill('25')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Sale recorded')).toBeVisible()
})
