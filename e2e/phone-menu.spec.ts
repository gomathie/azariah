import AxeBuilder from '@axe-core/playwright'
import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// On a phone (owner, 2026-12-14): Home · Daybook · + · Reports · Menu. Customers is a button on the Daybook.
test('on a phone, Customers sits on the Daybook and Menu leads to the rest', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpAndCreateBusiness(page)
  const bar = page.locator('nav.fixed')
  await expect(bar.getByRole('link')).toHaveText(['Home', 'Daybook', 'Reports', 'Menu'])
  await expect(bar.getByRole('link', { name: 'Customers' })).toHaveCount(0)

  await bar.getByRole('link', { name: 'Daybook' }).click()
  await page.getByTestId('daybook-customers').click()
  await expect(page.getByRole('heading', { name: 'Customers' })).toBeVisible()
  // The Daybook tab stays marked on Customers, the screen it was reached from.
  await expect(bar.getByRole('link', { name: 'Daybook' })).toHaveClass(/is-active/)

  await bar.getByRole('link', { name: 'Menu' }).click()
  await expect(page).toHaveURL(/\/menu$/)
  const menu = page.getByRole('main')
  for (const name of ['Reports', 'Money accounts', 'Loans', 'Settings', 'Profile', 'Help', 'About Azaria']) {
    await expect(menu.getByRole('link', { name: new RegExp(`^${name}`) })).toBeVisible()
  }
  const problems = (await new AxeBuilder({ page }).analyze()).violations.filter((v) => v.impact === 'serious' || v.impact === 'critical')
  expect(problems.map((p) => p.id)).toEqual([])
  await menu.getByRole('link', { name: /^Settings/ }).click()
  await expect(page).toHaveURL(/\/settings$/)
  await expect(bar.getByRole('link', { name: 'Menu' })).toHaveClass(/is-active/)
  // Nothing on the Menu is wider than the phone.
  await bar.getByRole('link', { name: 'Menu' }).click()
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(393)
})

test('on a computer the side menu still has Customers, and the Daybook has no extra button', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 800 })
  await signUpAndCreateBusiness(page)
  await page.goto('/daybook')
  await expect(page.getByTestId('daybook-customers')).toBeHidden()
  await page.getByRole('link', { name: 'Customers', exact: true }).click()
  await expect(page.getByRole('heading', { name: 'Customers' })).toBeVisible()
})
