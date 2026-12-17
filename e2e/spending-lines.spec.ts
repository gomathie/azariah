import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// Lines on spending (design 2026-12-15-spending-lines-design.md): a stock purchase that lists stock items adds them
// to the shelf and keeps what one cost; undoing it takes them back off. The full form asks what the money was for.

async function addStockItem(page: Page, name: string, quantity: string) {
  await page.goto('/tools/stock')
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill(name)
  await page.getByLabel('How many do you have now?').fill(quantity)
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('stock-row').filter({ hasText: name }).getByTestId('stock-quantity')).toHaveText(quantity)
}

const stockRow = (page: Page, name: string) => page.getByTestId('stock-row').filter({ hasText: name })
const savedTx = (page: Page) => new URL(page.url()).searchParams.get('tx')

test('a stock purchase adds to the shelf once, keeps the cost, and undo takes it back', async ({ page }) => {
  await signUpWithPlus(page, 'Zqe Spend Lines Shop')
  await addStockItem(page, 'Milo tin', '3')

  await page.goto('/add/expense')
  await page.getByTestId('expense-bought-stock').click()
  await page.getByTestId('sale-lines-pick').click()
  await page.getByTestId('sale-lines-stock-item').click()
  await page.getByTestId('sale-line-quantity').fill('12')
  await page.getByTestId('sale-line-price').getByRole('textbox').fill('20')
  await expect(page.getByTestId('sale-lines-total')).toContainText('240.00')
  // The lines fill in what it was for.
  await expect(page.getByTestId('expense-description').getByRole('textbox')).toHaveValue('Milo tin × 12')
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])

  await page.getByRole('button', { name: 'Save', exact: true }).dblclick()
  await expect(page).toHaveURL(/daybook/)
  const tx = savedTx(page)
  expect(tx).toBeTruthy()

  // Twelve added, not twenty-four: the double tap saved once. The cost of one is kept.
  await page.goto('/tools/stock')
  await expect(stockRow(page, 'Milo tin').getByTestId('stock-quantity')).toHaveText('15')
  await expect(stockRow(page, 'Milo tin').getByTestId('stock-cost')).toContainText('20.00')

  await page.goto(`/daybook/${tx}`)
  await expect(page.getByTestId('tx-bought-lines')).toContainText('Milo tin')
  await expect(page.getByTestId('tx-bought-lines')).toContainText('240.00')
  await page.getByLabel('Why are you reversing it?').fill('Wrong entry')
  await page.getByRole('button', { name: 'Reverse this entry' }).click()
  await expect(page.getByText('Reversed', { exact: true })).toBeVisible()

  await page.goto('/tools/stock')
  await expect(stockRow(page, 'Milo tin').getByTestId('stock-quantity')).toHaveText('3')
})

test('spending asks what it was for, offers recent words, lists typed lines, and asks before a likely double', async ({ page }) => {
  await signUpWithPlus(page, 'Zqe Spend Words Shop')

  await page.goto('/add/expense')
  // Day-to-day spending is the default, and its category is a dropdown, already filled in.
  await expect(page.getByTestId('expense-bought-stock').getByRole('checkbox')).not.toBeChecked()
  await expect(page.getByLabel('Category')).not.toHaveValue('')
  await page.getByLabel('Amount paid').fill('7')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page.getByText('Write a few words about what it was for.')).toBeVisible()
  await expect(page).toHaveURL(/add\/expense/)
  await page.getByTestId('expense-description').getByRole('textbox').fill('Water')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page).toHaveURL(/daybook/)

  // Same amount, same words, within the hour: asked first; Save again saves once.
  await page.goto('/add/expense')
  await page.getByLabel('Amount paid').fill('7')
  await page.getByTestId('expense-recent').filter({ hasText: 'Water' }).click()
  await expect(page.getByTestId('expense-description').getByRole('textbox')).toHaveValue('Water')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page.getByTestId('expense-double')).toContainText('Save it again?')
  await page.getByTestId('expense-double-save').dblclick()
  await expect(page).toHaveURL(/daybook/)
  await expect(page.getByText('Water')).toHaveCount(2)

  // Typed lines on day-to-day spending.
  await page.goto('/add/expense')
  await page.getByTestId('sale-lines-add').click()
  await page.getByTestId('sale-line-name').getByRole('textbox').fill('Transport')
  await page.getByTestId('sale-line-quantity').fill('2')
  await page.getByTestId('sale-line-price').getByRole('textbox').fill('10')
  await expect(page.getByTestId('sale-lines-total')).toContainText('20.00')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page).toHaveURL(/daybook/)
  await page.goto(`/daybook/${savedTx(page)}`)
  await expect(page.getByTestId('tx-bought-lines')).toContainText('Transport')
  await expect(page.getByTestId('tx-bought-lines')).toContainText('20.00')
})
