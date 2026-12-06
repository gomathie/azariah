import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// Automated accessibility checks (WCAG 2.1 A and AA rules from axe-core) on the main screens.
// Only serious and critical problems fail the test; axe cannot find everything, so this is a
// floor, not a substitute for trying the app with a screen reader.

async function seriousProblems(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  return results.violations
    .filter((v) => v.impact === 'serious' || v.impact === 'critical')
    .map((v) => `${v.id} (${v.impact}): ${v.help} — ${v.nodes.slice(0, 3).map((n) => n.target.join(' ')).join(' | ')}`)
}

test('public pages have no serious accessibility problems', async ({ page }) => {
  await page.goto('/welcome')
  await expect(page.getByRole('heading', { level: 1 }).first()).toBeVisible()
  expect(await seriousProblems(page)).toEqual([])

  await page.goto('/r/AAAAAAAAAAAAAAAAAAAAAA')
  await expect(page.getByText('This link does not work')).toBeVisible()
  expect(await seriousProblems(page)).toEqual([])
})

test('everyday screens have no serious accessibility problems', async ({ page }) => {
  // Ten screens, each loaded and scanned in turn. Timed on 2026-12-07: no screen is slow (each loads in 1 to 2.5
  // seconds and is scanned in 1.5 to 4.5), but together with signing up they come to 45 to 60 seconds, the
  // usual limit. Three minutes, like the other long tests.
  test.setTimeout(180_000)
  await signUpAndCreateBusiness(page)
  // Each screen is checked once its own page heading is showing.
  const screens: [string, string][] = [
    ['/', 'Home'],
    ['/add/sale', 'Add sale'],
    ['/add/expense', 'Add expense'],
    ['/customers', 'Customers'],
    ['/reports', 'Reports'],
    ['/loans', 'Loans'],
    ['/loans/new', 'I took a loan'],
    ['/settings/business', 'Shop details'],
    ['/settings', 'Settings'],
    ['/settings/profile', 'Profile'],
  ]
  for (const [path, heading] of screens) {
    await page.goto(path)
    await expect(page.getByRole('heading', { level: 1, name: heading })).toBeVisible()
    expect(await seriousProblems(page), path).toEqual([])
  }
})

test('documents, daybook, accounts and the add panel have no serious accessibility problems', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('80')
  await page.getByLabel('What did you sell?').fill('Sugar')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Receipt' })).toBeVisible()
  await expect(page.getByText('Sugar')).toBeVisible()
  expect(await seriousProblems(page), 'receipt').toEqual([])

  for (const [path, heading] of [
    ['/daybook', 'Daybook'],
    ['/accounts', 'Money accounts'],
    ['/add', 'Add'],
  ] as const) {
    await page.goto(path)
    await expect(page.getByRole('heading', { level: 1, name: heading })).toBeVisible()
    expect(await seriousProblems(page), path).toEqual([])
  }
})

test('the phone add panel has no serious accessibility problems', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  await signUpAndCreateBusiness(page)
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await expect(page.getByRole('dialog')).toBeVisible()
  expect(await seriousProblems(page)).toEqual([])
})
