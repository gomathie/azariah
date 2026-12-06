import { expect as baseExpect, test } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

// These tests make many saves in a row. In a full run on a busy computer a save can take longer than the usual
// 10 seconds, so each check waits up to 30 seconds and each test may take three minutes.
const expect = baseExpect.configure({ timeout: 30_000 })
test.describe.configure({ timeout: 180_000 })

// A loan is money in that is not a sale; paying it back is money out that is not spending.
// Only the interest counts as spending (ADR-012).

test('a loan is recorded, part is paid back with interest, and Home shows what is left', async ({ page }) => {
  await signUpAndCreateBusiness(page)

  await openAdd(page)
  // On a phone the less frequent choices are folded under "Other things".
  const more = page.getByRole('button', { name: 'Other things' })
  if (await more.isVisible()) await more.click()
  await page.getByRole('link', { name: /Loans/ }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Loans' })).toBeVisible()
  await expect(page.getByText('No loans yet')).toBeVisible()

  await page.getByRole('link', { name: 'I took a loan' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'I took a loan' })).toBeVisible()
  await page.getByLabel('Who lent you the money?').fill('Kofi Boateng')
  await page.getByLabel('How much did you borrow?').fill('1000')
  await page.getByRole('button', { name: 'Save' }).click()

  await expect(page.getByText('Loan recorded')).toBeVisible()
  await expect(page.getByTestId('loans-total')).toContainText('1,000.00')

  await page.getByRole('link', { name: /Kofi Boateng/ }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Kofi Boateng' })).toBeVisible()
  await page.getByRole('link', { name: 'Pay back' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Pay back' })).toBeVisible()
  await page.getByLabel('How much did you pay?').fill('300')
  await page.getByLabel('How much of this was interest or charges?').fill('50')
  await expect(page.getByTestId('loan-split')).toContainText('250.00 comes off the loan')
  await expect(page.getByTestId('loan-split')).toContainText('50.00 is saved as spending')
  await page.getByRole('button', { name: 'Save' }).click()

  await expect(page.getByText('Payment recorded')).toBeVisible()
  await expect(page.getByTestId('loan-outstanding')).toContainText('750.00')

  // Home: the loan is owed, it is not a sale, and only the interest is spending.
  await page.goto('/')
  await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible()
  await expect(page.getByTestId('home-loans')).toContainText('750.00')

  await page.goto('/daybook')
  await expect(page.getByRole('heading', { level: 1, name: 'Daybook' })).toBeVisible()
  await expect(page.getByText('Loan received — Kofi Boateng')).toBeVisible()
  await expect(page.getByText('Loan paid back — Kofi Boateng')).toBeVisible()
  await expect(page.getByText('Expense — Interest: Kofi Boateng')).toBeVisible()
})

test('paying back more than is owed is stopped before it is sent', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/loans/new')
  await page.getByLabel('Who lent you the money?').fill('Susu group')
  await page.getByLabel('How much did you borrow?').fill('200')
  await page.getByLabel('Where did the money go?').selectOption({ label: 'I already received this money' })
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Loan recorded')).toBeVisible()

  await page.getByRole('link', { name: /Susu group/ }).click()
  await page.getByRole('link', { name: 'Pay back' }).click()
  await page.getByLabel('How much did you pay?').fill('250')
  await expect(page.getByText(/This is more than the .*200\.00 still to pay/)).toBeVisible()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page).toHaveURL(/\/repay$/)
})

test('Save tapped before the accounts have arrived waits for them, on both loan forms', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  // A slow phone: the shop's accounts take two seconds to arrive.
  await page.route('**/rest/v1/money_accounts*', async (route) => {
    await new Promise((done) => setTimeout(done, 2000))
    await route.continue()
  })

  await page.goto('/loans/new')
  await page.getByLabel('Who lent you the money?').fill('Early Saver')
  await page.getByLabel('How much did you borrow?').fill('400')
  await expect(page.getByLabel('Where did the money go?')).toHaveValue('')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Loan recorded')).toBeVisible()
  await expect(page.getByText('This field is required.')).toHaveCount(0)

  await page.getByRole('link', { name: /Early Saver/ }).click()
  await page.getByRole('link', { name: 'Pay back' }).click()
  await page.getByLabel('How much did you pay?').fill('100')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Payment recorded')).toBeVisible()
  await expect(page.getByTestId('loan-outstanding')).toContainText('300.00')
})
