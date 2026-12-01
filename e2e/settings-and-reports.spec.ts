import { expect, test } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

// Plan Task 19 (help, privacy, settings, French core screens) and the 2026-11-22 browser checks
// for customers and reports, which until now were only checked by hand.

test('customers can be added and edited', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/customers')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await page.getByLabel('Name').fill('Akosua Mensah')
  await page.getByLabel('Phone').fill('024 555 0101')
  await page.getByRole('button', { name: 'Save customer' }).click()
  await expect(page.getByText('Akosua Mensah added.')).toBeVisible()

  await page.getByRole('button', { name: 'Edit Akosua Mensah' }).click()
  await page.getByLabel('Name').fill('Akosua Mensah-Boateng')
  await page.getByRole('button', { name: 'Save customer' }).click()
  await expect(page.getByText('Akosua Mensah-Boateng updated.')).toBeVisible()
  await expect(page.getByRole('link', { name: /Akosua Mensah-Boateng/ })).toBeVisible()
})

test('Bank can be switched on for payments, then off again while empty', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/settings/business')
  await page.getByRole('switch', { name: 'Bank' }).click()
  await expect(page.getByText('Bank is on')).toBeVisible()

  await page.goto('/add/sale')
  await expect(page.getByRole('radio', { name: 'Bank' })).toBeVisible()

  await page.goto('/settings/business')
  await page.getByRole('switch', { name: 'Bank' }).click()
  await expect(page.getByText('Bank is off.')).toBeVisible()
  await page.goto('/add/sale')
  await expect(page.getByRole('radio', { name: 'Cash' })).toBeVisible()
  await expect(page.getByRole('radio', { name: 'Bank' })).toHaveCount(0)
})

test('help and privacy pages open from settings', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/help')
  await expect(page.getByRole('heading', { name: 'Help', level: 1 })).toBeVisible()
  await page.goto('/settings/privacy')
  await expect(page.getByRole('heading', { name: 'Privacy and data', level: 1 })).toBeVisible()
})

test('switching to French changes the core screens', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/settings/profile')
  await page.getByLabel('Language').selectOption({ label: 'Français' })
  await expect(page.getByRole('heading', { name: 'Profil', level: 1 })).toBeVisible()
  await page.goto('/')
  await expect(page.getByRole('navigation').getByText('Accueil', { exact: true }).first()).toBeVisible()
  await page.goto('/add')
  await expect(page.getByRole('link', { name: /Entrée d’argent/ }).first()).toBeVisible()
})

test('a sale shows in the sales report, which downloads as PDF and Excel', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await openAdd(page)
  await page.getByRole('link', { name: /Money in/ }).first().click()
  await page.getByLabel('Sale amount').fill('125')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')

  await page.goto('/reports')
  await expect(page.getByText(/125\.00/).first()).toBeVisible()

  const [pdf] = await Promise.all([page.waitForEvent('download'), page.getByRole('button', { name: 'Download PDF' }).click()])
  expect(pdf.suggestedFilename()).toMatch(/\.pdf$/)
  const [excel] = await Promise.all([page.waitForEvent('download'), page.getByRole('button', { name: 'Download Excel' }).click()])
  expect(excel.suggestedFilename()).toMatch(/\.xlsx$/)
})
