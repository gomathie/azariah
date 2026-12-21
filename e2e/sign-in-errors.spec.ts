import { expect, test } from '@playwright/test'
import { uniqueEmail } from './helpers'

// A failure is told in our own words. The text of the error itself (which can carry the
// address of the database) must never reach the screen.

test('a wrong password gets a plain sentence', async ({ page }) => {
  await page.goto('/login')
  await page.getByLabel('Email or username').fill(uniqueEmail('nobody'))
  await page.getByLabel('Password', { exact: true }).fill('not-the-password')
  await page.getByRole('button', { name: 'Sign in' }).click()
  await expect(page.getByText('The email, username or password is not right. Check them and try again.')).toBeVisible()
})

test('when the sign-in service cannot be reached, no technical text is shown', async ({ page }) => {
  await page.goto('/login')
  await page.route('**/auth/v1/**', (route) => route.abort('failed'))
  await page.getByLabel('Email or username').fill(uniqueEmail('nobody'))
  await page.getByLabel('Password', { exact: true }).fill('not-the-password')
  await page.getByRole('button', { name: 'Sign in' }).click()
  await expect(page.getByText('No connection. Check your network and try again.')).toBeVisible({ timeout: 20000 })
  const shown = await page.locator('body').innerText()
  expect(shown).not.toMatch(/fetch|supabase|127\.0\.0\.1|localhost|https?:\/\//i)
})
