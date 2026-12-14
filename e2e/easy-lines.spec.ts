import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Locator, type Page } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// Item lines in easy mode (design 2026-12-14-easy-mode-lines-design.md): tap stock items, give a price to one that
// has none, add something not in stock, and the amount is their total. Every Premium shop has Stock.

async function addStockItem(page: Page, name: string, quantity: string, price?: string) {
  await page.goto('/tools/stock')
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill(name)
  await page.getByLabel('How many do you have now?').fill(quantity)
  await page.getByRole('button', { name: 'Save' }).click()
  const row = page.getByTestId('stock-row').filter({ hasText: name })
  await expect(row.getByTestId('stock-quantity')).toHaveText(quantity)
  if (price) {
    await row.getByTestId('stock-set-price').click()
    await page.getByLabel(/Selling price of one/).fill(price)
    await page.getByRole('button', { name: 'Save' }).click()
    await expect(row.getByTestId('stock-price')).toContainText(price)
  }
}

async function turnOnEasyMode(page: Page) {
  await page.goto('/settings')
  await page.getByRole('switch', { name: 'Easy mode' }).click()
  await expect(page.getByRole('switch', { name: 'Easy mode' })).toHaveAttribute('aria-checked', 'true')
}

async function pressKeys(scope: Locator, keys: string) {
  for (const key of keys) await scope.getByRole('button', { name: key === '.' ? 'Point' : key, exact: true }).click()
}

test('in easy mode, items tapped from stock and one other item make the amount; stock goes down', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpWithPlus(page, 'Zqe Easy Lines Shop')
  await addStockItem(page, 'Rice 5 kg', '3', '45')
  await addStockItem(page, 'Sugar', '5')
  await turnOnEasyMode(page)

  await page.goto('/add/sale')
  const form = page.getByTestId('easy-sale')
  await form.getByTestId('easy-lines-open').click()
  const rice = form.getByTestId('easy-line-stock').filter({ hasText: 'Rice 5 kg' })
  await expect(rice).toContainText('45.00')
  await rice.getByRole('button', { name: 'One more Rice 5 kg' }).click()
  await rice.getByRole('button', { name: 'One more Rice 5 kg' }).click()
  await expect(rice.getByTestId('easy-line-count')).toHaveText('2')
  await expect(page.getByTestId('easy-amount')).toContainText('90.00')
  await expect(page.getByTestId('easy-amount')).toContainText('from the items')
  // The pad no longer types the amount.
  await expect(form.getByRole('group', { name: 'Number pad' })).toHaveCount(0)

  // Sugar has no price: the first + asks for the price of one, for this sale only.
  const sugar = form.getByTestId('easy-line-stock').filter({ hasText: 'Sugar' })
  await expect(sugar).toContainText('No price yet')
  await sugar.getByRole('button', { name: 'One more Sugar' }).click()
  const ask = page.getByRole('dialog', { name: 'Price of one Sugar' })
  await expect(ask).toContainText('For this sale only')
  await expect(ask.getByTestId('easy-line-confirm')).toBeDisabled()
  await pressKeys(ask, '12')
  await ask.getByTestId('easy-line-confirm').click()
  await expect(sugar.getByTestId('easy-line-count')).toHaveText('1')
  await expect(sugar).toContainText('12.00')

  // Something not in stock: its name, then its price on the pad.
  await form.getByTestId('easy-line-add-other').click()
  const other = page.getByRole('dialog', { name: 'Something not in your stock' })
  await other.getByLabel('What is it?').fill('Delivery')
  await pressKeys(other, '10')
  await other.getByTestId('easy-line-confirm').click()
  await expect(form.getByTestId('easy-line-other')).toContainText('Delivery')
  await expect(page.getByTestId('easy-lines-total')).toContainText('112.00')
  await expect(page.getByTestId('easy-amount')).toContainText('112.00')

  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])

  await form.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('saved-amount')).toContainText('112.00')
  await page.getByTestId('saved-sheet').getByRole('button', { name: 'Done' }).click()

  // The two stock items came off the shelf; the other item moved nothing.
  await page.goto('/tools/stock')
  await expect(page.getByTestId('stock-row').filter({ hasText: 'Rice 5 kg' }).getByTestId('stock-quantity')).toHaveText('1')
  await expect(page.getByTestId('stock-row').filter({ hasText: 'Sugar' }).getByTestId('stock-quantity')).toHaveText('4')
  // The item names say what was sold.
  await page.goto('/daybook')
  await expect(page.getByText(/Rice 5 kg/).first()).toBeVisible()
})

test('in easy mode, removing the last item gives back the pad, and the full form keeps the items', async ({ page }) => {
  await signUpWithPlus(page, 'Zqe Easy Lines Switch')
  await turnOnEasyMode(page)
  await page.goto('/add/sale')
  const form = page.getByTestId('easy-sale')
  await form.getByTestId('easy-lines-open').click()
  await form.getByTestId('easy-line-add-other').click()
  const other = page.getByRole('dialog', { name: 'Something not in your stock' })
  await other.getByLabel('What is it?').fill('Delivery')
  await pressKeys(other, '10')
  await other.getByTestId('easy-line-confirm').click()
  await expect(page.getByTestId('easy-amount')).toContainText('10.00')

  await form.getByRole('button', { name: 'One less Delivery' }).click()
  await expect(form.getByTestId('easy-line-other')).toHaveCount(0)
  await expect(form.getByRole('group', { name: 'Number pad' })).toBeVisible()
  await expect(page.getByTestId('easy-amount')).not.toContainText('from the items')

  // Cancel leaves nothing behind.
  await form.getByTestId('easy-line-add-other').click()
  await page.getByTestId('easy-line-cancel').click()
  await expect(page.getByRole('dialog')).toHaveCount(0)

  await form.getByTestId('easy-line-add-other').click()
  await other.getByLabel('What is it?').fill('Delivery')
  await pressKeys(other, '10')
  await other.getByTestId('easy-line-confirm').click()
  await form.getByRole('button', { name: 'Use the full form' }).click()
  await expect(page.getByTestId('sale-line')).toHaveCount(1)
  await expect(page.getByTestId('sale-line-name').getByRole('textbox')).toHaveValue('Delivery')
  await expect(page.getByTestId('sale-lines-total')).toContainText('10.00')
})
