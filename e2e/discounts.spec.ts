import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness, signUpWithPlus } from './helpers'

// Discounts on a sale (2026-12-14, Azaria Premium): one discount on the whole sale, as money or a percent.

async function addLine(page: Page, index: number, name: string, price: string) {
  await page.getByTestId('sale-lines-add').click()
  await page.getByLabel(`Item ${index}`, { exact: true }).fill(name)
  await page.getByTestId('sale-line-price').nth(index - 1).getByRole('textbox').fill(price)
}

test('a Premium shop takes 10% off two items; the receipt and Reports show it', async ({ page }) => {
  await signUpWithPlus(page, 'Zqd Discount Shop')
  await page.goto('/add/receipt')
  await addLine(page, 1, 'Rice 5 kg', '250')
  await addLine(page, 2, 'Oil 1 L', '50')
  await page.getByTestId('sale-discount-add').click()
  await page.getByTestId('sale-discount-percent').click()
  await page.getByLabel('Percent off').fill('10')
  await expect(page.getByTestId('sale-discount-to-pay')).toHaveText('GH₵270.00')
  await page.getByRole('button', { name: 'Make receipt' }).dblclick()
  await expect(page).toHaveURL(/\/documents\//, { timeout: 30_000 })

  await expect(page.getByTestId('document-lines')).toContainText('Subtotal')
  await expect(page.getByTestId('document-lines')).toContainText('GH₵300.00')
  await expect(page.getByTestId('document-discount')).toContainText('Discount (10%)')
  await expect(page.getByTestId('document-discount')).toContainText('GH₵30.00')
  await expect(page.getByText('GH₵270.00').first()).toBeVisible()

  await page.goto('/reports')
  await expect(page.getByTestId('report-after')).toContainText('Discounts given')
  await expect(page.getByTestId('report-after')).toContainText('GH₵30.00')
  await expect(page.getByText(/270\.00/).first()).toBeVisible()
})

test('an invoice with money off a typed amount, part paid, owes the rest of what is left', async ({ page }) => {
  await signUpWithPlus(page, 'Zqd Invoice Shop')
  await page.goto('/add/invoice')
  await page.getByLabel('Sale amount').fill('3000')
  await page.getByTestId('sale-discount-add').click()
  await page.getByLabel('Money off').fill('300')
  await expect(page.getByTestId('sale-discount-to-pay')).toHaveText('GH₵2,700.00')
  await page.getByLabel('Partly paid').check()
  await page.getByRole('textbox', { name: 'Money received' }).fill('1500')
  await page.getByLabel('Name').fill('Toyota Ghana')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Toyota Ghana', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Make invoice' }).click()
  await expect(page.getByText(/INV-\d+/).first()).toBeVisible({ timeout: 30_000 })
  await expect(page.getByTestId('document-discount')).toContainText('GH₵300.00')
  await expect(page.getByText('Customer owes')).toBeVisible()
  await expect(page.getByText('GH₵1,200.00').first()).toBeVisible()
})

test('too much off is refused on the screen, before anything is saved', async ({ page }) => {
  await signUpWithPlus(page, 'Zqd Too Much')
  await page.goto('/add/sale')
  await page.getByLabel('Sale amount').fill('100')
  await page.getByTestId('sale-discount-add').click()
  await page.getByLabel('Money off').fill('100')
  await expect(page.getByText('The discount must be less than the sale amount.').first()).toBeVisible()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toHaveCount(0)
  await page.getByTestId('sale-discount-remove').click()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
})

test('a shop without Premium is not offered a discount', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/sale')
  await expect(page.getByLabel('Sale amount')).toBeVisible()
  await expect(page.getByTestId('sale-discount-add')).toHaveCount(0)
})
