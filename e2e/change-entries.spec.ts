import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// Changing other saved entries (design 2026-12-18-change-entries-design.md): the form opens filled in; saving undoes
// the old entry and records the corrected one in one step. Staff rules are covered by supabase/tests/0056.

const savedTx = (page: Page) => new URL(page.url()).searchParams.get('tx')
const stockRow = (page: Page, name: string) => page.getByTestId('stock-row').filter({ hasText: name })

test('the owner changes spending: new amount, old entry undone, and a double tap saves once', async ({ page }) => {
  test.setTimeout(150_000)
  await signUpWithPlus(page, 'Zqe Change Spend Shop')
  await page.goto('/add/expense')
  await page.getByLabel('Amount paid').fill('50')
  await page.getByTestId('expense-description').getByRole('textbox').fill('Transport')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page).toHaveURL(/daybook/)
  const oldTx = savedTx(page)
  expect(oldTx).toBeTruthy()

  await page.goto(`/daybook/${oldTx}`)
  await page.getByTestId('change-entry').click()
  await expect(page.getByRole('heading', { name: 'Change entry' })).toBeVisible()
  await expect(page.getByLabel('Amount paid')).toHaveValue('50.00')
  await expect(page.getByTestId('expense-description').getByRole('textbox')).toHaveValue('Transport')
  await page.getByLabel('Amount paid').fill('30')
  await page.getByTestId('expense-description').getByRole('textbox').fill('Transport to market')
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])
  const save = page.getByTestId('expense-save')
  await expect(save).toHaveText('Save changes')
  await save.dblclick()
  await expect(page).toHaveURL(/daybook/)
  const newTx = savedTx(page)
  expect(newTx).not.toBe(oldTx)

  await page.goto(`/daybook/${newTx}`)
  await expect(page.getByText('Transport to market')).toBeVisible()
  await expect(page.getByText('30.00').first()).toBeVisible()
  await page.goto(`/daybook/${oldTx}`)
  await expect(page.getByText('Reversed', { exact: true })).toBeVisible()
  await expect(page.getByTestId('change-entry')).toHaveCount(0)
  // One undo and one new entry: the double tap did not change it twice.
  await page.goto('/daybook')
  await expect(page.getByRole('link').filter({ hasText: 'Transport to market' })).toHaveCount(1)
})

test('changing a stock purchase puts the corrected count on the shelf', async ({ page }) => {
  test.setTimeout(150_000)
  await signUpWithPlus(page, 'Zqe Change Stock Shop')
  await page.goto('/tools/stock')
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill('Milo tin')
  await page.getByLabel('How many do you have now?').fill('3')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(stockRow(page, 'Milo tin').getByTestId('stock-quantity')).toHaveText('3')

  await page.goto('/add/expense')
  await page.getByTestId('expense-bought-stock').click()
  await page.getByTestId('sale-lines-pick').click()
  await page.getByTestId('sale-lines-stock-item').click()
  await page.getByTestId('sale-line-quantity').fill('12')
  await page.getByTestId('sale-line-price').getByRole('textbox').fill('20')
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page).toHaveURL(/daybook/)
  const tx = savedTx(page)

  await page.goto(`/daybook/${tx}`)
  await page.getByTestId('change-entry').click()
  await expect(page.getByTestId('sale-line-quantity')).toHaveValue('12')
  await expect(page.getByTestId('expense-bought-stock')).toBeChecked()
  await page.getByTestId('sale-line-quantity').fill('10')
  await expect(page.getByTestId('sale-lines-total')).toContainText('200.00')
  await page.getByTestId('expense-save').click()
  await expect(page).toHaveURL(/daybook/)

  await page.goto('/tools/stock')
  await expect(stockRow(page, 'Milo tin').getByTestId('stock-quantity')).toHaveText('13')
})

test("the owner turns owner's money in into money out, and lands on the new entry", async ({ page }) => {
  test.setTimeout(150_000)
  await signUpWithPlus(page, 'Zqe Change Owner Shop')
  await page.goto('/accounts/owner-money')
  await page.getByLabel('I put my own money into the business').check()
  await page.getByLabel('Amount').fill('25')
  await page.getByTestId('owner-save').click()
  await expect(page).toHaveURL(/accounts/)

  await page.goto('/daybook')
  await page.getByRole('link').filter({ hasText: '25.00' }).first().click()
  await expect(page).toHaveURL(/daybook\/[0-9a-f-]{36}$/)
  const oldUrl = page.url()
  await page.getByTestId('change-entry').click()
  await expect(page.getByRole('heading', { name: 'Change entry' })).toBeVisible()
  await expect(page.getByLabel('Amount')).toHaveValue('25.00')
  await page.getByLabel('I took money out for myself').check()
  await page.getByTestId('owner-save').dblclick()
  await expect(page).toHaveURL(/daybook\/[0-9a-f-]{36}$/)
  expect(page.url()).not.toBe(oldUrl)
  await page.goto(oldUrl)
  await expect(page.getByText('Reversed', { exact: true })).toBeVisible()
})
