import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// Changing a saved sale (design 2026-12-14-change-sale-design.md): the owner opens the sale filled in, fixes a
// count, and saves; the old sale is undone and the corrected one recorded, in one step.

async function addStockItem(page: Page, name: string, quantity: string, price: string) {
  await page.goto('/tools/stock')
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill(name)
  await page.getByLabel('How many do you have now?').fill(quantity)
  await page.getByRole('button', { name: 'Save' }).click()
  const row = page.getByTestId('stock-row').filter({ hasText: name })
  await expect(row.getByTestId('stock-quantity')).toHaveText(quantity)
  await row.getByTestId('stock-set-price').click()
  await page.getByLabel(/Selling price of one/).fill(price)
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(row.getByTestId('stock-price')).toContainText(price)
}

const savedTx = (page: Page) => new URL(page.url()).searchParams.get('tx')

test('the owner changes a saved sale: new total, old sale undone, stock right, and a double tap saves once', async ({ page }) => {
  await signUpWithPlus(page, 'Zqe Change Sale Shop')
  await addStockItem(page, 'Milo tin', '5', '25')

  await page.goto('/add/sale')
  await page.getByTestId('sale-lines-pick').click()
  await page.getByTestId('sale-lines-stock-item').click()
  await page.getByRole('button', { name: 'One more Milo tin' }).click()
  await expect(page.getByTestId('sale-lines-total')).toContainText('50.00')
  await page.getByTestId('sale-save').click()
  await expect(page).toHaveURL(/daybook/)
  const oldTx = savedTx(page)
  expect(oldTx).toBeTruthy()

  await page.goto(`/daybook/${oldTx}`)
  await page.getByTestId('change-sale').click()
  await expect(page.getByRole('heading', { name: 'Change sale' })).toBeVisible()
  // The form opens filled in with what the sale had.
  await expect(page.getByTestId('sale-line')).toHaveCount(1)
  await expect(page.getByTestId('sale-line-quantity')).toHaveValue('2')
  await expect(page.getByTestId('sale-lines-total')).toContainText('50.00')
  await page.getByRole('button', { name: 'One more Milo tin' }).click()
  await expect(page.getByTestId('sale-lines-total')).toContainText('75.00')
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])

  const save = page.getByTestId('sale-save')
  await expect(save).toHaveText('Save changes')
  await save.dblclick()
  await expect(page).toHaveURL(/daybook/)
  const newTx = savedTx(page)
  expect(newTx).not.toBe(oldTx)

  await page.goto(`/daybook/${newTx}`)
  await expect(page.getByText('75.00').first()).toBeVisible()
  await page.goto(`/daybook/${oldTx}`)
  await expect(page.getByText('Reversed', { exact: true })).toBeVisible()
  await expect(page.getByTestId('change-sale')).toHaveCount(0)

  // Three tins sold, not five: the double tap changed the sale once.
  await page.goto('/tools/stock')
  await expect(page.getByTestId('stock-row').filter({ hasText: 'Milo tin' }).getByTestId('stock-quantity')).toHaveText('2')

  // An undone sale opened for change says so instead of showing the form.
  await page.goto(`/add/sale?change=${oldTx}`)
  await expect(page.getByTestId('change-sale-wait')).toContainText(/already/i)
})
