import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createClient, type Session } from '@supabase/supabase-js'
import { expect, test } from '@playwright/test'
import { PASSWORD, signUpAndCreateBusiness } from './helpers'

// Sign in with a username OR an email (ADR-019). The Edge Function `username-sign-in` is played here:
// it is not deployed locally, so a real session for the throwaway account is made with supabase-js and
// handed back as the function's answer, and the app's own setSession is what actually signs in.

function envValue(name: string): string {
  const text = readFileSync(resolve(process.cwd(), '.env'), 'utf8')
  const line = text.split(/\r?\n/).find((l) => l.startsWith(`${name}=`))
  if (!line) throw new Error(`Missing ${name} in .env`)
  return line
    .slice(name.length + 1)
    .trim()
    .replace(/^['"]|['"]$/g, '')
}

async function realSession(email: string, password: string): Promise<Session> {
  const client = createClient(envValue('VITE_SUPABASE_URL'), envValue('VITE_SUPABASE_PUBLISHABLE_KEY'), {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  const { data, error } = await client.auth.signInWithPassword({ email, password })
  if (error || !data.session) throw new Error(`could not sign in the throwaway account: ${error?.message ?? 'no session'}`)
  return data.session
}

test('choose a username in Profile, then sign in with it through the function', async ({ page }) => {
  const { email } = await signUpAndCreateBusiness(page)
  const username = `e2e.${Date.now().toString(36)}${Math.floor(Math.random() * 1000)}`.slice(0, 20)

  await page.goto('/settings/profile')
  await expect(page.getByRole('heading', { name: 'Profile' })).toBeVisible()
  await expect(page.getByText('You can choose your username once. It cannot be changed later.')).toBeVisible()
  await page.getByLabel('Username').fill(username)
  await page.getByRole('button', { name: 'Save username' }).click()
  await expect(page.getByText('Username saved. You can now sign in with it.')).toBeVisible()
  await expect(page.getByLabel('Username')).toHaveCount(0)

  // Sign out on this phone, then come back to the sign-in screen.
  await page.evaluate(() => localStorage.clear())
  await page.context().clearCookies()
  await page.goto('/login')

  const session = await realSession(email, PASSWORD)
  const sent: Record<string, unknown>[] = []
  await page.route('**/functions/v1/username-sign-in', async (route) => {
    sent.push(route.request().postDataJSON() as Record<string, unknown>)
    return route.fulfill({ json: { session } })
  })

  await page.getByLabel('Email or username').fill(username)
  await page.getByLabel('Password', { exact: true }).fill(PASSWORD)
  await page.getByRole('button', { name: 'Sign in' }).click()
  await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible({ timeout: 30_000 })
  expect(sent).toHaveLength(1)
  expect(sent[0]).toEqual({ username, password: PASSWORD })
})

test('a wrong username or password gets the one sentence', async ({ page }) => {
  await page.route('**/functions/v1/username-sign-in', (route) =>
    route.fulfill({ status: 401, json: { error: 'AZ_BAD_LOGIN' } }),
  )
  await page.goto('/login')
  await page.getByLabel('Email or username').fill('nobody.here')
  await page.getByLabel('Password', { exact: true }).fill('not-the-password')
  await page.getByRole('button', { name: 'Sign in' }).click()
  await expect(
    page.getByText('The email, username or password is not right. Check them and try again.'),
  ).toBeVisible()
})

test('Forgot password with a username asks for the email without asking the server', async ({ page }) => {
  let recoverCalls = 0
  await page.route('**/auth/v1/recover**', (route) => {
    recoverCalls += 1
    return route.fulfill({ json: {} })
  })
  await page.goto('/reset-password')
  await page.getByLabel('Email', { exact: true }).fill('kofi.shop')
  await page.getByRole('button', { name: 'Send reset link' }).click()
  await expect(
    page.getByText(
      'Enter the email address on your account. If you sign in with a username, type the email that belongs to it.',
    ),
  ).toBeVisible()
  expect(recoverCalls).toBe(0)
})
