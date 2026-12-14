import { expect, test } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

test('money paid ahead is kept as a deposit and pays for the next sale', async ({ page }) => {
  await signUpAndCreateBusiness(page)

  // A customer who owes nothing brings 50. (On a phone Customers is reached from the Daybook, so go there directly.)
  await page.goto('/customers')
  await expect(page.getByRole('heading', { name: 'Customers' })).toBeVisible()
  await page.getByRole('button', { name: 'Add customer' }).click()
  await page.getByLabel('Name').fill('Kofi')
  await page.getByRole('button', { name: 'Save customer' }).click()
  await page.getByRole('link', { name: 'Kofi' }).click()
  await page.getByRole('link', { name: 'Record payment' }).click()
  await page.getByLabel('Amount received').fill('50')
  await page.getByLabel('Received into').selectOption({ label: 'Cash' })
  await page.getByRole('button', { name: 'Save' }).click()

  // Two questions, then the extra is kept for the customer instead of being refused.
  const dialog = page.getByRole('dialog')
  await expect(dialog).toContainText('Kofi owes nothing.')
  await dialog.getByRole('button', { name: /Yes, I received/ }).click()
  await dialog.getByTestId('keep-deposit').click()
  await expect(page.getByRole('status')).toContainText('Deposit kept for the customer')
  await expect(page.getByTestId('paid-ahead')).toContainText('50.00')

  // Kofi buys for 30 and does not pay now: the deposit pays it.
  await openAdd(page)
  await page.getByRole('link', { name: /Money in/ }).click()
  await page.getByLabel('Sale amount').fill('30')
  await page.getByRole('radio', { name: /Not paid yet/ }).check()
  await page.getByLabel('Customer', { exact: true }).selectOption({ label: 'Kofi' })
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')

  await page.getByRole('link', { name: 'Customers' }).click()
  await expect(page.getByRole('heading', { name: 'Customers' })).toBeVisible()
  await expect(page.getByRole('link', { name: /Kofi/ })).toContainText('Paid ahead')
  await page.getByRole('link', { name: /Kofi/ }).click()
  await expect(page.getByTestId('paid-ahead')).toContainText('20.00')
  await expect(page.getByText('Still owes')).toHaveCount(0)

  // The daybook shows both entries in plain words.
  await page.getByRole('link', { name: 'Daybook' }).click()
  await expect(page.getByText('Deposit from customer').first()).toBeVisible()
  await expect(page.getByText('Paid from deposit').first()).toBeVisible()
})
