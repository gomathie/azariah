import { expect, test } from '@playwright/test'
import { PASSWORD, signUpAndCreateBusiness } from './helpers'

test.describe('onboarding', () => {
  test('visitor is sent to the welcome screen', async ({ page }) => {
    await page.goto('/')
    await expect(page).toHaveURL(/\/welcome/)
    await expect(page.getByRole('heading', { name: 'Welcome to Azaria' })).toBeVisible()
  })

  test('new user signs up, creates a business and lands on Home; session survives reload', async ({ page }) => {
    const { email } = await signUpAndCreateBusiness(page)

    await page.reload()
    await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible()

    // Sign out and back in: the business is remembered, no second onboarding.
    await page.goto('/settings')
    await expect(page.getByRole('heading', { name: 'Settings' })).toBeVisible()
    await page.evaluate(() => localStorage.clear())
    await page.context().clearCookies()
    await page.goto('/login')
    await page.getByLabel('Email').fill(email)
    await page.getByLabel('Password', { exact: true }).fill(PASSWORD)
    await page.getByRole('button', { name: 'Sign in' }).click()
    await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible()
  })

  test('business name is required', async ({ page }) => {
    await page.goto('/signup')
    await page.getByLabel('Email').fill(`req-${Date.now()}@example.test`)
    await page.getByLabel('Password', { exact: true }).fill(PASSWORD)
    await page.getByRole('button', { name: 'Create account' }).click()
    await expect(page).toHaveURL(/\/onboarding/)
    await page.getByRole('button', { name: 'Create business' }).click()
    await expect(page.getByRole('alert')).toContainText('required')
  })
})

test('an account with one shop is told how to add another instead of being offered the form', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/onboarding')
  const limit = page.getByTestId('shop-limit')
  await expect(limit).toBeVisible()
  // A new shop is on the free plan while payments are off: the note says to ask the team, with no Plus link.
  await expect(limit).toContainText('ask the Azaria team')
  await expect(limit.getByRole('link', { name: 'See Azaria Premium' })).toHaveCount(0)
  await expect(page.getByLabel('Business name')).toHaveCount(0)
  await limit.getByRole('link', { name: 'Back to my shop' }).click()
  await expect(page.getByRole('heading', { name: 'Home', exact: true })).toBeVisible()
})

test('a new shop is on the free plan: Settings says who turns Plus on, with nothing to buy, and the logo is free', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/settings')
  await expect(page.getByTestId('group-shop')).toBeVisible()
  await expect(page.getByTestId('group-plus')).toHaveCount(0)
  await expect(page.getByTestId('easy-row')).toHaveCount(0)
  await expect(page.getByTestId('group-plus-ask')).toContainText('account manager')
  await expect(page.getByRole('link', { name: /Azaria Premium/ })).toHaveCount(0)
  // The logo and colour for invoices and receipts are on Shop details itself, with no Plus switch beside them.
  await page.goto('/settings/business')
  await expect(page.getByTestId('shop-branding').getByRole('heading', { name: 'Your name on your receipts' })).toBeVisible()
  await expect(page.getByTestId('branding-file')).toBeAttached()
  await expect(page.getByRole('button', { name: 'Save logo and colour' })).toBeVisible()
  await expect(page.getByText('Azaria Premium')).toHaveCount(0)
  // The old address of the logo page still lands on Shop details.
  await page.goto('/tools/branding')
  await expect(page).toHaveURL(/\/settings\/business$/)
})
