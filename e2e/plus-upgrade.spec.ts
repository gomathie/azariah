import { expect, test, type Page, type Route } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

/**
 * Upgrade screen (Plus plan task 2.5). Local payments are off, so the real status would only show
 * "free for now". This test answers rpc_billing_status itself so the pay / trial / Check controls
 * can be checked without a Paystack account.
 */

const PRODUCTS = [
  { code: 'plus_1m', months: 1, amount_minor: 3000, currency_code: 'GHS' },
  { code: 'plus_3m', months: 3, amount_minor: 8000, currency_code: 'GHS' },
  { code: 'plus_12m', months: 12, amount_minor: 30000, currency_code: 'GHS' },
]

function mockBillingStatus(page: Page, over: Record<string, unknown> = {}) {
  return page.route('**/rest/v1/rpc/rpc_billing_status', async (route: Route) => {
    if (route.request().method() !== 'POST') {
      await route.continue()
      return
    }
    const body = {
      payments_on: true,
      plus_until: null,
      has_plus: false,
      plus_set: null,
      in_grace: false,
      trial_available: true,
      can_pay: true,
      products: PRODUCTS,
      payments: [
        {
          reference: 'azp-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          months: 1,
          amount_minor: 3000,
          list_amount_minor: 3000,
          percent_off: 0,
          currency_code: 'GHS',
          status: 'pending',
          channel: null,
          paid_at: null,
          created_at: new Date().toISOString(),
        },
      ],
      ...over,
    }
    await route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(body) })
  })
}

test('upgrade screen shows benefits, trial, periods, and Check on a pending payment', async ({ page }) => {
  await signUpAndCreateBusiness(page, 'Zqe Plus Screen')
  await mockBillingStatus(page)
  await page.goto('/settings/plus')
  await expect(page.getByRole('heading', { name: 'Azaria Premium' })).toBeVisible()
  await expect(page.getByText('What Premium gives you')).toBeVisible()
  await expect(page.getByText('Azaria reads to you')).toBeVisible()
  await expect(page.getByTestId('plus-trial')).toBeVisible()
  await expect(page.getByRole('radio', { name: /1 month/ })).toBeVisible()
  await expect(page.getByRole('button', { name: 'Check my payment' })).toBeVisible()
})

test('while payments are off the upgrade screen says Plus is free for now', async ({ page }) => {
  await signUpAndCreateBusiness(page, 'Zqe Plus Free')
  await page.goto('/settings/plus')
  await expect(page.getByRole('heading', { name: 'Azaria Premium' })).toBeVisible()
  await expect(page.getByText('Azaria is free for now')).toBeVisible()
})
