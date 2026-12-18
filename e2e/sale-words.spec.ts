import AxeBuilder from '@axe-core/playwright'
import { expect, test } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// "What did you sell?" after the amount with words to tap, and Other expense when no category is chosen
// (owner, 2026-12-19; ADR-018 amended).

test('the sale form asks what was sold after the amount and offers the words again; spending starts on Other expense', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpWithPlus(page, 'Zqe Sale Words Shop')

  await page.goto('/add/sale')
  const words = page.getByLabel('What did you sell?')
  const top = async (box: typeof words) => (await box.boundingBox())!.y
  expect(await top(page.getByLabel('Sale amount'))).toBeLessThan(await top(words))
  expect(await top(words)).toBeLessThan(await top(page.getByTestId('sale-lines-add')))
  await page.getByLabel('Sale amount').fill('12')
  await words.fill('Bread')
  await page.getByTestId('sale-save').click()
  await expect(page).toHaveURL(/daybook/)

  await page.goto('/add/sale')
  await page.getByTestId('sale-suggestion').filter({ hasText: 'Bread' }).click()
  await expect(words).toHaveValue('Bread')
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])

  await page.goto('/add/expense')
  await expect(page.getByLabel('Category').locator('option:checked')).toHaveText('Other expense')

  // Easy mode asks the same, and the words are saved with the sale.
  await page.goto('/settings')
  await page.getByRole('switch', { name: 'Easy mode' }).click()
  await page.goto('/add/sale')
  const form = page.getByTestId('easy-sale')
  await form.getByRole('button', { name: '9', exact: true }).click()
  await form.getByTestId('sale-suggestion').filter({ hasText: 'Bread' }).click()
  await form.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page.getByRole('dialog')).toBeVisible()
  await page.goto('/daybook')
  await expect(page.getByRole('link').filter({ hasText: 'Bread' })).toHaveCount(2)
})
