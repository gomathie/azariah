import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

test('a later payment clears what the customer owes and is not a new sale', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.getByRole('link', { name: 'Add' }).click()
  await page.getByRole('link', { name: /Money in/ }).click()
  await page.getByLabel('Sale amount').fill('100')
  await page.getByRole('radio', { name: 'Mobile Money' }).check()
  await page.getByRole('checkbox', { name: 'Only part was paid now' }).check()
  await page.getByLabel('Money received').fill('60')
  await page.getByLabel('Name').fill('Kofi')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Kofi', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'More options' }).click()
  await page.getByLabel('What did you sell?').fill('Oil')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')

  await page.getByRole('link', { name: 'Customers' }).click()
  // The daybook row also names the customer, so wait for the Customers page before choosing them.
  await expect(page.getByRole('heading', { name: 'Customers' })).toBeVisible()
  await page.getByRole('link', { name: 'Kofi' }).click()
  await page.getByRole('link', { name: 'Record payment' }).click()
  await page.getByLabel('Amount received').fill('40')
  await page.getByLabel('Received into').selectOption({ label: 'Cash' })
  await page.getByRole('button', { name: 'Save' }).click()

  await expect(page.getByRole('status')).toContainText('Payment recorded')
  await expect(page.getByText('Still owes').first()).toContainText('0.00')
})