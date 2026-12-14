import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// Sale lines (ADR-018): every shop can list what it sold, with a price on each line.

async function addLine(page: Page, index: number, name: string, price: string, more = 0) {
  await page.getByTestId('sale-lines-add').click()
  await page.getByLabel(`Item ${index}`, { exact: true }).fill(name)
  for (let i = 0; i < more; i++) await page.getByRole('button', { name: `One more ${name}` }).click()
  await page.getByTestId('sale-line-price').nth(index - 1).getByRole('textbox').fill(price)
}

test('a shop without Plus sells two typed items; the amount is their total and the receipt lists them', async ({ page }) => {
  await signUpAndCreateBusiness(page, 'Sunrise Mini Mart')
  await page.goto('/add/sale')
  await expect(page.getByLabel('Sale amount')).toBeVisible()
  await addLine(page, 1, 'Rice 5 kg', '250', 1)
  await addLine(page, 2, 'Sugar', '23')
  // The typed amount gives way to the total of the lines.
  await expect(page.getByLabel('Sale amount')).toHaveCount(0)
  await expect(page.getByTestId('sale-line-amount').first()).toContainText('500.00')
  await expect(page.getByTestId('sale-lines-total')).toContainText('523.00')
  await page.getByRole('button', { name: 'Save' }).dblclick()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
  // With no description typed, the names say what was sold. One sale, not two.
  await expect(page.getByRole('listitem').filter({ hasText: 'Rice 5 kg, Sugar' })).toHaveCount(1)
  await page.goto('/accounts')
  await expect(page.getByRole('link', { name: /Cash\s*GH₵523\.00/ })).toBeVisible()

  await page.goto('/add/receipt')
  await addLine(page, 1, 'Milo tin', '45', 2)
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page).toHaveURL(/\/documents\//, { timeout: 30_000 })
  const lines = page.getByTestId('document-line')
  await expect(lines).toHaveCount(1)
  await expect(lines.first()).toContainText('Milo tin')
  await expect(lines.first()).toContainText('3 × GH₵45.00')
  await expect(lines.first()).toContainText('GH₵135.00')
  await expect(page.getByTestId('document-lines')).toContainText('Total')
  // How it was paid sits low on the slip, with the stamp beside it.
  await expect(page.getByTestId('document-paid')).toContainText('Paid by cash')
  await expect(page.getByTestId('document-paid')).toContainText('Paid')
  const lineBox = await lines.first().boundingBox()
  const paidBox = await page.getByTestId('document-paid').boundingBox()
  expect(paidBox!.y).toBeGreaterThan(lineBox!.y)
})

test('an invoice with items and nothing paid yet shows what the customer owes', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/invoice')
  await addLine(page, 1, 'Cement bag', '95', 3)
  await addLine(page, 2, 'Nails 1 kg', '30')
  await page.getByLabel('Name').fill('Kojo Mensah')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Kojo Mensah', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Make invoice' }).click()
  await expect(page.getByText(/INV-\d+/).first()).toBeVisible({ timeout: 30_000 })
  await expect(page.getByTestId('document-line')).toHaveCount(2)
  await expect(page.getByText('Customer owes')).toBeVisible()
  await expect(page.getByText('GH₵410.00').first()).toBeVisible()
})

test('an item line can be removed, and the amount can be typed again', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/sale')
  await addLine(page, 1, 'Bread', '12')
  await page.getByTestId('sale-line-remove').click()
  await expect(page.getByTestId('sale-line')).toHaveCount(0)
  await expect(page.getByLabel('Sale amount')).toHaveValue('')
  await page.getByLabel('Sale amount').fill('15')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
})

test('a line without a price is not saved', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/sale')
  await page.getByTestId('sale-lines-add').click()
  await page.getByLabel('Item 1', { exact: true }).fill('Bread')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Give each item a name, how many and a price, or remove it.')).toBeVisible()
  await expect(page).toHaveURL(/\/add\/sale/)
})

test('on a small phone the item lines fit the screen', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 })
  await signUpAndCreateBusiness(page)
  await page.goto('/add/sale')
  await addLine(page, 1, 'A very long item name that goes on and on past the edge', '1250000')
  await addLine(page, 2, 'Sugar', '23', 2)
  const wide = await page.evaluate(() => document.documentElement.scrollWidth)
  expect(wide).toBeLessThanOrEqual(360)
})
