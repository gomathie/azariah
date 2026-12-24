import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// The 2026-11-22 browser checks for owner money, moving money and the account menu.

test('owner money and moving money change only the account balances', async ({ page }) => {
  await signUpAndCreateBusiness(page)

  await page.goto('/accounts/owner-money')
  await page.getByRole('radio', { name: 'I put my own money into the business' }).check()
  await page.getByLabel('Which account?').selectOption({ label: 'Cash' })
  await page.getByLabel('Amount').fill('500')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Owner money recorded')).toBeVisible()

  await page.goto('/accounts/transfer')
  await page.getByLabel('From').selectOption({ label: 'Cash' })
  await page.getByLabel('To', { exact: true }).selectOption({ label: 'Mobile Money' })
  await page.getByLabel('Amount').fill('200')
  await page.getByRole('button', { name: 'Save' }).click()
  // Saving a transfer leaves the form; wait for that before reading balances.
  await expect(page).not.toHaveURL(/\/accounts\/transfer/)

  await page.goto('/accounts')
  await expect(page.getByRole('link', { name: /Cash\s*GH₵300\.00/ })).toBeVisible()
  await expect(page.getByRole('link', { name: /Mobile Money\s*GH₵200\.00/ })).toBeVisible()

  // Neither is a sale: the sales report for the month stays at zero.
  await page.goto('/reports')
  await expect(page.getByText('Nothing recorded for this period.')).toBeVisible()
})

test('sign out from the account menu ends the session', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.getByRole('button', { name: 'Account menu' }).click()
  await page.getByRole('button', { name: 'Sign out' }).click()
  await expect(page).toHaveURL(/\/welcome/)
  await page.goto('/daybook')
  await expect(page).toHaveURL(/\/welcome/)
})

test('Save tapped before the accounts have arrived waits for them: owner money, moving money, expense', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  // A slow phone: the shop's accounts take two seconds to arrive.
  await page.route('**/rest/v1/money_accounts*', async (route) => {
    await new Promise((done) => setTimeout(done, 2000))
    await route.continue()
  })

  await page.goto('/accounts/owner-money')
  await page.getByLabel('Amount').fill('500')
  await expect(page.getByLabel('Which account?')).toHaveValue('')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Owner money recorded')).toBeVisible()

  await page.goto('/accounts/transfer')
  await page.getByLabel('Amount').fill('200')
  await expect(page.getByLabel('From')).toHaveValue('')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page).not.toHaveURL(/\/accounts\/transfer/)

  await page.goto('/add/expense')
  await page.getByLabel('Amount paid').fill('50')
  await page.getByLabel('What was it for?').fill('Transport')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Expense recorded')).toBeVisible()

  // Each was saved once, from and to the first accounts: 500 in, 200 moved, 50 spent.
  await page.goto('/accounts')
  await expect(page.getByRole('link', { name: /Cash\s*GH₵250\.00/ })).toBeVisible()
  await expect(page.getByRole('link', { name: /Mobile Money\s*GH₵200\.00/ })).toBeVisible()
})
