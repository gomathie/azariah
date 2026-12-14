import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// How customers pay you (2026-12-14): a shop's bank and Mobile Money details, printed on invoices.

async function makeInvoice(page: Page, amount: string) {
  await page.goto('/add/invoice')
  await page.getByLabel('Sale amount').fill(amount)
  await page.getByLabel('Name').fill('Toyota Ghana')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Toyota Ghana', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Make invoice' }).click()
  await expect(page.getByText(/INV-\d+/).first()).toBeVisible({ timeout: 30_000 })
}

test('the bank and Mobile Money saved in Shop details appear on an unpaid invoice', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/settings/business')
  const section = page.getByTestId('pay-details')
  await expect(section.getByRole('heading', { name: 'How customers pay you' })).toBeVisible()

  // Half a bank is refused on the screen, before anything is sent.
  await section.getByLabel('Bank name').fill('GCB Bank')
  await section.getByRole('button', { name: 'Save how customers pay you' }).click()
  await expect(section.getByText('For a bank, fill in the bank name, the account name and the account number.')).toBeVisible()

  await section.getByLabel('Account name').fill('Wilford Visuals')
  await section.getByLabel('Account number').fill('1234 5678 9012')
  await section.getByLabel('Branch (optional)').fill('Accra Central')
  await section.getByLabel('Mobile Money number').fill('024 123 4567')
  await section.getByRole('button', { name: 'Save how customers pay you' }).dblclick()
  await expect(section.getByText('Saved. Your invoices now show it.')).toBeVisible()

  await page.reload()
  await expect(page.getByTestId('pay-details').getByLabel('Account number')).toHaveValue('1234 5678 9012')

  await makeInvoice(page, '2700')
  const payTo = page.getByTestId('document-pay-to')
  await expect(payTo).toContainText('Pay to')
  await expect(payTo).toContainText('Bank: GCB Bank, Accra Central')
  await expect(payTo).toContainText('Account name: Wilford Visuals')
  await expect(payTo).toContainText('Account number: 1234 5678 9012')
  await expect(payTo).toContainText('Mobile Money: 024 123 4567')
})

test('a shop with no details shows no Pay to, and a receipt never does', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await makeInvoice(page, '150')
  await expect(page.getByTestId('document-pay-to')).toHaveCount(0)

  await page.goto('/settings/business')
  await page.getByTestId('pay-details').getByLabel('Mobile Money number').fill('055 000 1111')
  await page.getByTestId('pay-details').getByRole('button', { name: 'Save how customers pay you' }).click()
  await expect(page.getByText('Saved. Your invoices now show it.')).toBeVisible()

  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('80')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible({ timeout: 30_000 })
  await expect(page.getByTestId('document-pay-to')).toHaveCount(0)
})
