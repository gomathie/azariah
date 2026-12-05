import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import AxeBuilder from '@axe-core/playwright'
import { expect, test } from '@playwright/test'
import { PASSWORD, signUpAndCreateBusiness, uniqueEmail } from './helpers'

// Account managers end to end, against the LOCAL database only. Nobody can make themselves an
// account manager or a superadmin from a screen (ADR-011, ADR-013), so the test asks the local
// database container directly, and only for throwaway @example.test accounts.

const DB_CONTAINER = 'supabase_db_azaria'

function localSql(sql: string) {
  execFileSync('docker', ['exec', DB_CONTAINER, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-c', sql])
}

/** Makes a throwaway account a superadmin and an account manager with the given code. */
function makeManager(email: string, code: string) {
  if (!email.endsWith('@example.test') || !/^[A-Z0-9]{4,12}$/.test(code)) throw new Error('only throwaway test accounts')
  localSql(
    `insert into public.platform_admins (user_id, note, is_super) select id, 'e2e', true from auth.users where email = '${email}' on conflict (user_id) do update set is_super = true;` +
      `insert into public.account_managers (user_id, code) select id, '${code}' from auth.users where email = '${email}' on conflict (user_id) do update set code = excluded.code, active = true;`,
  )
}

const newCode = () => `E2E${Math.random().toString(36).slice(2, 8).toUpperCase().replace(/[^A-Z0-9]/g, 'X').padEnd(6, 'X')}`

test.skip(!!process.env.CI, 'needs the local database container')

test('a shop that signs up through a manager link is theirs, and what a shop says reaches the superadmin', async ({ page, browser }) => {
  test.setTimeout(120_000)
  const code = newCode()
  const stamp = Date.now().toString(36)
  const linked = `Zqj Linked ${stamp}`
  const named = `Zqj Named ${stamp}`
  const { email } = await signUpAndCreateBusiness(page, 'Zqj Manager Shop')
  makeManager(email, code)

  // 1. A new person opens the manager's link, signs up, and sets up a shop without touching the field.
  const visitor = await browser.newContext()
  const guest = await visitor.newPage()
  await guest.goto(`/join/${code.toLowerCase()}`)
  await expect(guest.getByRole('heading', { level: 1 })).toContainText('invited')
  await guest.getByTestId('join-start').click()
  await guest.getByLabel('Email').fill(uniqueEmail('e2e-joined'))
  await guest.getByLabel('Password', { exact: true }).fill(PASSWORD)
  await guest.getByRole('button', { name: 'Create account' }).click()
  await expect(guest).toHaveURL(/\/onboarding/)
  await expect(guest.getByLabel(/Who told you about Azaria/)).toHaveValue(code)
  await guest.getByLabel('Business name').fill(linked)
  await guest.getByRole('button', { name: 'Create business' }).click()
  await expect(guest.getByRole('heading', { name: 'Home' })).toBeVisible()
  await visitor.close()

  // 2. Another person has no link and types who told them.
  const second = await browser.newContext()
  const other = await second.newPage()
  await other.goto('/signup')
  await other.getByLabel('Email').fill(uniqueEmail('e2e-named'))
  await other.getByLabel('Password', { exact: true }).fill(PASSWORD)
  await other.getByRole('button', { name: 'Create account' }).click()
  await expect(other).toHaveURL(/\/onboarding/)
  await expect(other.getByLabel(/Who told you about Azaria/)).toHaveValue('')
  await other.getByLabel('Business name').fill(named)
  await other.getByLabel(/Who told you about Azaria/).fill(`Ama ${stamp}, 024 555 0101`)
  await other.getByRole('button', { name: 'Create business' }).click()
  await expect(other.getByRole('heading', { name: 'Home' })).toBeVisible()
  await second.close()

  // 3. The manager's page lists the linked shop, on a phone, with no serious accessibility problem.
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto('/partner')
  await expect(page.getByRole('heading', { level: 1, name: 'Account manager' })).toBeVisible()
  await expect(page.getByTestId('partner-code')).toHaveText(code)
  await expect(page.getByTestId('partner-shop').filter({ hasText: linked })).toBeVisible()
  await expect(page.getByTestId('partner-shop').filter({ hasText: named })).toHaveCount(0)
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])

  // 4. The superadmin sees what the second shop said, and assigns it with a reason.
  await page.setViewportSize({ width: 1280, height: 800 })
  await page.goto('/support?section=managers')
  await expect(page.getByTestId('manager-row').filter({ hasText: code })).toBeVisible()
  const card = page.getByTestId('unassigned-shop').filter({ hasText: named })
  await expect(card).toContainText(`Ama ${stamp}, 024 555 0101`)
  await expect(card.getByRole('button', { name: 'Assign' })).toBeDisabled()
  await card.getByLabel('Account manager').selectOption({ label: `${email} (${code})` })
  await card.getByLabel(/Reason/).fill('Checked by phone')
  await card.getByRole('button', { name: 'Assign' }).click()
  await expect(page.getByText(`${named} now has an account manager.`)).toBeVisible()
  await expect(page.getByTestId('unassigned-shop').filter({ hasText: named })).toHaveCount(0)

  await page.goto('/partner')
  await expect(page.getByTestId('partner-shop').filter({ hasText: named })).toBeVisible()
})

test('a manager has a QR code of their link and can download a statement', async ({ page }) => {
  const code = newCode()
  const { email } = await signUpAndCreateBusiness(page, 'Zqj Paper Shop')
  makeManager(email, code)
  await page.reload()
  await page.goto('/partner')
  await expect(page.getByTestId('partner-code')).toHaveText(code)
  // The code is drawn on the phone: dark squares inside a white border.
  const qr = page.getByTestId('partner-qr')
  await expect(qr).toHaveAttribute('aria-label', new RegExp(code))
  expect(((await qr.locator('path').getAttribute('d')) ?? '').length).toBeGreaterThan(500)

  const [picture] = await Promise.all([page.waitForEvent('download'), page.getByRole('button', { name: 'Save the picture' }).click()])
  expect(picture.suggestedFilename()).toBe(`azaria-${code}.png`)

  const [statement] = await Promise.all([page.waitForEvent('download'), page.getByTestId('partner-statement').click()])
  expect(statement.suggestedFilename()).toBe(`azaria-statement-${code}.pdf`)
  const path = await statement.path()
  expect(readFileSync(path).subarray(0, 5).toString()).toBe('%PDF-')
})

test('an ordinary shop owner has no account manager page', async ({ page }) => {
  await signUpAndCreateBusiness(page, 'Zqj Ordinary Shop')
  await page.goto('/partner')
  await expect(page).toHaveURL(/\/$/)
  await expect(page.getByRole('heading', { name: 'Home' })).toBeVisible()
})
