import { execFileSync } from 'node:child_process'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness, signUpWithPlus } from './helpers'

// A slow phone: what a form needs (the shop's accounts, the customer list) arrives two seconds late, and the
// person taps Save at once, or twice. Each entry must be saved once, and no tap may be lost or answered with
// an error that marks nothing. See docs/HANDOFF.md, 2026-12-06.

const DB_CONTAINER = 'supabase_db_azaria'

/** Holds back every read that matches, by two seconds. Writes pass at once. */
async function slow(page: Page, pattern: string) {
  await page.route(pattern, async (route) => {
    if (route.request().method() === 'GET') await new Promise((done) => setTimeout(done, 2000))
    await route.continue()
  })
}

/** A sale of 100 with 60 paid in cash, so Kofi owes 40. */
async function creditSale(page: Page) {
  await page.goto('/add/sale')
  await page.getByLabel('Sale amount').fill('100')
  await page.getByRole('checkbox', { name: 'Only part was paid now' }).check()
  await page.getByLabel('Money received').fill('60')
  await page.getByLabel('Name').fill('Kofi')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Kofi', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
}

test('a payment saved with two quick taps before the accounts arrive is recorded once', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await creditSale(page)
  await page.goto('/customers')
  await page.getByRole('link', { name: 'Kofi' }).click()

  await slow(page, '**/rest/v1/money_accounts*')
  await page.getByRole('link', { name: 'Record payment' }).click()
  await page.getByLabel('Amount received').fill('15')
  await page.getByRole('button', { name: 'Save' }).dblclick()

  await expect(page.getByRole('status')).toContainText('Payment recorded')
  // 40 owed, 15 paid once. Paid twice would leave 10.
  await expect(page.getByTestId('still-owes')).toContainText('25.00')
})

test('an invoice made with two quick taps before the accounts arrive records one sale', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await slow(page, '**/rest/v1/money_accounts*')

  await page.goto('/add/invoice')
  await page.getByLabel('Sale amount').fill('90')
  await page.getByRole('radio', { name: 'Paid in full' }).check()
  await page.getByLabel('Name').fill('Esi Addo')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Esi Addo', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Make invoice' }).dblclick()
  await expect(page.getByText(/INV-\d+/).first()).toBeVisible({ timeout: 30_000 })

  // 90 once, into the first account. A second copy would show here.
  await page.goto('/accounts')
  await expect(page.getByRole('link', { name: /Cash\s*GH₵90\.00/ })).toBeVisible()
})

test('the closing count saved before the accounts arrive is not lost', async ({ page }) => {
  test.skip(!!process.env.CI, 'needs the local database container')
  const { email } = await signUpWithPlus(page, 'Zqe Slow Day Shop')
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  // Only the Azaria team can switch a tool on, so the LOCAL database is asked directly.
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
     select m.business_id, 'oversight' from public.business_memberships m join auth.users u on u.id = m.user_id
     where u.email = '${email}' on conflict do nothing`,
  ])
  await creditSale(page)

  await slow(page, '**/rest/v1/v_account_balances*')
  await page.goto('/tools/day')
  // 60 came in as cash; the owner counts 50, so 10 is missing.
  await page.getByLabel('What you counted').fill('50')
  await page.getByRole('button', { name: 'Save the count' }).click()
  await expect(page.getByTestId('day-count').getByText(/10\.00 is missing/)).toBeVisible()
})

test('a customer with a name already in the book is refused, even before the list has arrived', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/customers')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await page.getByLabel('Name').fill('Akosua Mensah')
  await page.getByRole('button', { name: 'Save customer' }).click()
  await expect(page.getByText('Akosua Mensah added.')).toBeVisible()

  await slow(page, '**/rest/v1/contacts*')
  await page.goto('/customers')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await page.getByLabel('Name').fill('akosua mensah')
  await page.getByRole('button', { name: 'Save customer' }).click()
  await expect(page.getByText('You already have a customer with this name.')).toBeVisible()
  await expect(page.getByText(/added\.$/)).toHaveCount(0)
  await expect(page.getByRole('link', { name: /Akosua Mensah/i })).toHaveCount(1)
})
