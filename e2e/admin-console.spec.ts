import { execFileSync } from 'node:child_process'
import AxeBuilder from '@axe-core/playwright'
import { expect as baseExpect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// These tests sign up, save a sale and then act in the console. In a full run on a busy computer a step can take
// longer than the usual 10 seconds, so each check waits up to 30 seconds and each test may take three minutes.
const expect = baseExpect.configure({ timeout: 30_000 })
test.describe.configure({ timeout: 180_000 })

// The admin console, with a throwaway platform admin made in the LOCAL database only.
// There is no screen that makes someone an admin (ADR-011: only a superadmin or whoever holds the
// database can), so the test asks the local database container directly. It refuses to run
// against anything but the local stack.

const DB_CONTAINER = 'supabase_db_azaria'

function makeLocalSuperAdmin(email: string) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts become admins')
  execFileSync('docker', [
    'exec',
    DB_CONTAINER,
    'psql',
    '-U',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-c',
    `insert into public.platform_admins (user_id, note, is_super) select id, 'e2e', true from auth.users where email = '${email}' on conflict (user_id) do update set is_super = true`,
  ])
}

async function openConsole(page: Page) {
  // Each run has its own shop name. With one shared name, two runs side by side opened the same shop from the
  // search and undid each other's suspension.
  const shop = `Zqe Console ${Date.now().toString(36)}${Math.floor(Math.random() * 1e6)}`
  const { email } = await signUpAndCreateBusiness(page, shop)
  makeLocalSuperAdmin(email)
  await page.goto('/add/sale')
  await page.getByLabel('Sale amount').fill('25')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Sale recorded')).toBeVisible()
  // The admin flag is read when the app starts.
  await page.goto('/support')
  await expect(page.getByRole('heading', { level: 1, name: 'Admin console' })).toBeVisible()
  return { email, shop }
}

test.skip(!!process.env.CI, 'needs the local database container')

test('the dashboard shows figures and links into filtered lists', async ({ page }) => {
  await openConsole(page)
  await expect(page.getByText('Active this week')).toBeVisible()
  await expect(page.getByText('New shops, last 30 days')).toBeVisible()
  await expect(page.getByRole('heading', { name: 'Newest shops' })).toBeVisible()
  await expect(page.getByTestId('tile-money')).toBeVisible()

  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])

  await page.getByRole('link', { name: /Active this week/ }).click()
  await expect(page).toHaveURL(/section=shops/)
  await expect(page).toHaveURL(/activity=active/)
  await expect(page.getByRole('button', { name: 'Active', exact: true })).toHaveAttribute('aria-pressed', 'true')
})

test('shops can be searched and filtered, and a shop is acted on from its panel', async ({ page }) => {
  const { shop } = await openConsole(page)
  await page.goto('/support?section=shops')
  await page.getByLabel('Shop name or owner email').fill(shop)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByTestId('shop-count')).toHaveText('1 shop')

  await page.getByRole('button', { name: 'Not started', exact: true }).click()
  await expect(page).toHaveURL(/activity=never/)
  await page.getByRole('button', { name: 'Not started', exact: true }).click()
  await expect(page).not.toHaveURL(/activity=/)

  await page.getByRole('button', { name: new RegExp(shop) }).first().click()
  const panel = page.getByRole('dialog')
  await expect(panel.getByRole('heading', { name: shop })).toBeVisible()
  // Checked on the panel itself: the page behind it is dimmed and cannot be reached while it is open.
  const serious = (
    await new AxeBuilder({ page }).include('[role="dialog"]').withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  ).violations.filter((v) => v.impact === 'serious' || v.impact === 'critical')
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])

  // Suspend, then bring back, from the panel.
  await panel.getByRole('button', { name: 'Suspend shop' }).click()
  await panel.getByLabel(/Reason/).fill('browser test')
  await panel.getByRole('button', { name: 'Suspend shop' }).click()
  await expect(panel.getByText('Suspended').first()).toBeVisible()
  await panel.getByRole('button', { name: 'Reactivate shop' }).click()
  await panel.getByLabel(/Reason/).fill('browser test over')
  await panel.getByRole('button', { name: 'Reactivate shop' }).click()
  await expect(panel.getByRole('button', { name: 'Suspend shop' })).toBeVisible()

  // Kind of shop: a different kind and a reason, then the list shows the new kind.
  await panel.getByTestId('shop-kind-change').click()
  await panel.getByLabel('Kind of shop').selectOption('salon')
  await panel.getByLabel('Reason').fill('Wrong kind at set-up')
  await panel.getByRole('button', { name: 'Save kind' }).click()
  await expect(panel.getByText('Salon / barber / beauty')).toBeVisible()

  // Escape closes the panel and Back does not reopen a closed one by surprise.
  await page.keyboard.press('Escape')
  await expect(page.getByRole('dialog')).toHaveCount(0)
  // A computer lists shops in a table, a phone in a plain list.
  await expect(page.getByRole('row', { name: new RegExp(shop) }).or(page.getByRole('listitem').filter({ hasText: shop }))).toContainText('Salon / barber / beauty')
})

test('a superadmin deletes a shop after typing its name and a reason, and a second tap does not run again', async ({ page }) => {
  const { shop } = await openConsole(page)
  await page.goto('/support?section=shops')
  await page.getByLabel('Shop name or owner email').fill(shop)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByTestId('shop-count')).toHaveText('1 shop')
  await page.getByRole('button', { name: new RegExp(shop) }).first().click()
  const panel = page.getByRole('dialog')
  await panel.getByTestId('shop-delete').click()
  const form = page.getByTestId('shop-delete-form')
  const confirm = form.getByRole('button', { name: 'Delete this shop' })
  await expect(confirm).toBeDisabled()
  await form.getByLabel(/to confirm/).fill('Someone else')
  await expect(confirm).toBeDisabled()
  await form.getByLabel(/to confirm/).fill(shop)
  await form.getByLabel('Why are you deleting it?').fill('browser test shop')
  await confirm.click()
  await expect(page.getByTestId('shop-deleted')).toContainText(`${shop} was deleted.`)
  await expect(page.getByTestId('shop-count')).toHaveText('0 shops')
})

/** Run SQL on the LOCAL database and return the first column of each row. */
function localRows(sql: string): string[] {
  return execFileSync('docker', ['exec', DB_CONTAINER, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-tA', '-c', sql])
    .toString()
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean)
}

/** Shops made straight in the local database for this test's own throwaway account. */
function localShops(email: string, names: string[]): string[] {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  return names.flatMap((name) =>
    localRows(
      `insert into public.businesses (name, business_type, country_code, timezone, currency_code, minor_unit, created_by)
       select '${name.replace(/'/g, "''")}', 'retail', 'GH', 'Africa/Accra', 'GHS', 2, id from auth.users where email = '${email}' returning id`,
    ).filter((line) => /^[0-9a-f-]{36}$/.test(line)),
  )
}

test('a superadmin reviews duplicate shops, deletes the empty copies, and deletes several chosen shops at once', async ({ page }) => {
  const { email, shop } = await openConsole(page)
  const copies = localShops(email, [`${shop.toLowerCase()} `, shop.toUpperCase()])
  await page.goto('/support?section=shops')
  const dupes = page.getByTestId('duplicates')
  await dupes.getByRole('button', { name: 'Review' }).click()
  // Other leftovers in the local database may show here too: only this test's copies stay ticked.
  const ticked = dupes.locator('input[type=checkbox]:checked')
  for (let i = (await ticked.count()) - 1; i >= 0; i--) {
    const row = ticked.nth(i).locator('xpath=ancestor::label[1]')
    const id = ((await row.getAttribute('data-testid')) ?? '').replace('dupe-', '')
    if (!copies.includes(id)) await ticked.nth(i).uncheck()
  }
  for (const id of copies) await expect(dupes.getByTestId(`dupe-${id}`).getByRole('checkbox')).toBeChecked()
  await expect(dupes.getByText('Keep').first()).toBeVisible()
  await dupes.getByTestId('dupes-delete').click()
  const form = dupes.getByTestId('bulk-delete-form')
  await form.getByLabel('Type 2 to confirm').fill('2')
  await form.getByLabel('Why are you deleting it?').fill('duplicate copies')
  await form.getByRole('button', { name: 'Delete these 2 shops' }).click()
  await expect(page.getByTestId('shop-deleted')).toContainText('2 shops were deleted.')
  expect(localRows(`select count(*) from public.businesses where id in ('${copies.join("','")}')`)).toEqual(['0'])

  // Select mode: two more shops for this account, chosen in the list and deleted together.
  const tag = `Zqe Bulk ${Date.now().toString(36)}`
  const extra = localShops(email, [`${tag} A`, `${tag} B`])
  await page.getByLabel('Shop name or owner email').fill(tag)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByTestId('shop-count')).toHaveText('2 shops')
  await page.getByTestId('shops-select').click()
  for (const name of [`${tag} A`, `${tag} B`]) await page.getByRole('button', { name: new RegExp(name) }).filter({ visible: true }).first().click()
  await expect(page.getByTestId('bulk-bar')).toContainText('2 shops chosen')
  await page.getByTestId('bulk-delete').click()
  const bulk = page.getByTestId('bulk-bar').getByTestId('bulk-delete-form')
  const confirm = bulk.getByRole('button', { name: 'Delete these 2 shops' })
  await bulk.getByLabel('Type 2 to confirm').fill('3')
  await expect(confirm).toBeDisabled()
  await bulk.getByLabel('Type 2 to confirm').fill('2')
  await bulk.getByLabel('Why are you deleting it?').fill('browser test shops')
  await confirm.click()
  await expect(page.getByTestId('shop-deleted')).toContainText('2 shops were deleted.')
  await expect(page.getByTestId('shop-count')).toHaveText('0 shops')
  expect(localRows(`select count(*) from public.businesses where id in ('${extra.join("','")}')`)).toEqual(['0'])
})

test('accounts can be narrowed to those with no shop', async ({ page }) => {
  await openConsole(page)
  await page.goto('/support?section=accounts')
  await page.getByRole('button', { name: 'No shop yet' }).click()
  await expect(page).toHaveURL(/filter=no_shop/)
  await expect(page.getByText(/\d+ accounts?/)).toBeVisible()
})

/** A throwaway account with no shop, made in the LOCAL database only. */
function makeLocalAccount(email: string) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  execFileSync('docker', [
    'exec',
    DB_CONTAINER,
    'psql',
    '-U',
    'postgres',
    '-v',
    'ON_ERROR_STOP=1',
    '-c',
    `insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
     values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '${email}', crypt('password123', gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}', '{}', now(), now())`,
  ])
}

test('a superadmin deletes an account with no shop, after typing its email and a reason', async ({ page }) => {
  const { email: admin } = await openConsole(page)
  const email = `zqe-delete-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.test`
  makeLocalAccount(email)
  await page.goto('/support?section=accounts')
  await page.getByLabel('Email').first().fill(email)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByText('1 account', { exact: true })).toBeVisible()

  await page.getByTestId('account-delete').filter({ visible: true }).click()
  const form = page.getByTestId('account-delete-form').filter({ visible: true })
  const confirm = form.getByRole('button', { name: 'Delete this account' })
  // Nothing can be deleted until the email is typed exactly.
  await expect(confirm).toBeDisabled()
  await form.getByLabel(/to confirm/).fill('someone-else@example.test')
  await expect(confirm).toBeDisabled()
  await form.getByLabel(/to confirm/).fill(email)
  await form.getByLabel('Why are you deleting it?').fill('browser test account')
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])
  await confirm.click()
  await expect(page.getByTestId('account-deleted')).toContainText(`${email} was deleted.`)
  await expect(page.getByText('0 accounts', { exact: true })).toBeVisible()

  // The admin's own account, a team account, offers no delete.
  await page.getByLabel('Email').first().fill(admin)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByText('1 account', { exact: true })).toBeVisible()
  await expect(page.getByTestId('account-delete')).toHaveCount(0)
})
