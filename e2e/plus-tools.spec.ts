import { execFileSync } from 'node:child_process'
import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpWithPlus } from './helpers'

// Plus tools (ADR-015, amended 2026-12-13): a shop with Azaria Plus has every tool; pharmacy only for a pharmacy
// or when the team switches it on.
// Only the team can switch one on, so the test asks the LOCAL database container directly, the way
// the admin console test makes its admin. It refuses anything but a throwaway test account.

const DB_CONTAINER = 'supabase_db_azaria'
const ALL = [
  'collect',
  'branding',
  'oversight',
  'weekly_summary',
  'stock',
  'loan_record',
  'branches',
  'tax',
  'paper',
]

function psql(sql: string) {
  execFileSync('docker', ['exec', DB_CONTAINER, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-c', sql])
}

function switchOnLocally(email: string, features: string[]) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  const list = features.map((f) => `'${f}'`).join(',')
  psql(
    `insert into public.business_features (business_id, feature)
     select m.business_id, f from public.business_memberships m join auth.users u on u.id = m.user_id, unnest(array[${list}]) f
     where u.email = '${email}' on conflict do nothing`,
  )
}

/** The team switches Plus off for this account's shop, or back to the usual rule. Local database only. */
function plusLocally(email: string, on: boolean) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts')
  psql(
    on
      ? `delete from public.business_plus_switches where business_id in (select m.business_id from public.business_memberships m join auth.users u on u.id = m.user_id where u.email = '${email}')`
      : `insert into public.business_plus_switches (business_id, plus_on, reason)
         select m.business_id, false, 'e2e: no Plus' from public.business_memberships m join auth.users u on u.id = m.user_id
         where u.email = '${email}' on conflict (business_id) do update set plus_on = false`,
  )
}

function makeLocalSuperAdmin(email: string) {
  if (!email.endsWith('@example.test')) throw new Error('only throwaway test accounts become admins')
  psql(
    `insert into public.platform_admins (user_id, note, is_super) select id, 'e2e', true from auth.users where email = '${email}' on conflict (user_id) do update set is_super = true`,
  )
}

async function noSeriousProblems(page: Page) {
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])
}

/** A sale of 100 with 60 paid now, so Kofi owes 40. */
async function creditSale(page: Page) {
  await page.goto('/add/sale')
  await page.getByLabel('Sale amount').fill('100')
  await page.getByRole('checkbox', { name: 'Only part was paid now' }).check()
  await page.getByLabel('Money received').fill('60')
  await page.getByLabel('Name').fill('Kofi')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Kofi', selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
}

// An 8 by 8 red PNG.
const TINY_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGM4o6SEFTEMLQkAvM5EAT6yk8sAAAAASUVORK5CYII=',
  'base64',
)

test.skip(!!process.env.CI, 'needs the local database container')

test('a Plus shop has every tool on Home at once; a shop without Plus has none', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Tools Shown')
  // The shop keeps Plus (signUpWithPlus); nothing else needs switching on.
  const row = page.getByTestId('home-tools')
  await expect(row.getByTestId('home-tool-stock')).toBeVisible()
  await expect(row.getByTestId('home-tool-collect')).toBeVisible()
  await expect(row.getByTestId('home-tool-pharmacy')).toHaveCount(0)
  await row.getByTestId('home-tool-stock').click()
  await expect(page).toHaveURL(/\/tools\/stock$/)

  plusLocally(email, false)
  await page.reload()
  await page.goto('/')
  await expect(page.getByRole('heading', { level: 1 }).first()).toBeVisible()
  await expect(page.getByTestId('home-tools')).toHaveCount(0)
  await page.goto('/tools/tax')
  await expect(page).toHaveURL(/\/$/)
  plusLocally(email, true)
})

test('get your money back: the list, where to pay, and the page the customer opens', async ({ page, browser, context, browserName }) => {
  test.skip(browserName !== 'chromium')
  await context.grantPermissions(['clipboard-read', 'clipboard-write'])
  const { email } = await signUpWithPlus(page, 'Zqe Collect Shop')
  switchOnLocally(email, ['collect'])
  await creditSale(page)

  await page.goto('/tools/collect')
  await expect(page.getByTestId('collect-total')).toContainText('40.00')
  await expect(page.getByTestId('collect-due')).toContainText('1 customer to remind today')
  await expect(page.getByTestId('collect-row')).toContainText('Kofi')
  await expect(page.getByTestId('collect-row')).toContainText('Not reminded yet')

  await page.getByTestId('collect-edit').click()
  await page.getByLabel('Mobile money number').fill('0244000111')
  await page.getByLabel('Name on the mobile money account').fill('Zqe Shop')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Mobile money 0244000111. Remind every 7 days.')).toBeVisible()
  await noSeriousProblems(page)

  // Kofi has no phone number, so the reminder is copied for the owner to paste.
  await page.getByRole('button', { name: 'Copy the reminder' }).click()
  await expect(page.getByText('Copied. Paste it in a message to the customer.')).toBeVisible()
  const text = await page.evaluate(() => navigator.clipboard.readText())
  expect(text).toContain('Hello Kofi. You owe Zqe Collect Shop')
  expect(text).toContain('40.00')
  expect(text).toContain('Pay by mobile money to 0244000111 (Zqe Shop).')
  const link = text.match(/https?:\/\/\S+\/c\/[A-Za-z0-9_-]+/)![0]
  // Reminded today, so Kofi is no longer due.
  await expect(page.getByTestId('collect-due')).toContainText('0 customers to remind today')
  await expect(page.getByTestId('collect-row')).toContainText('Reminded on')

  // The customer, not signed in, sees what they owe and where to pay, and nothing else of the shop.
  const customer = await browser.newContext()
  const customerPage = await customer.newPage()
  await customerPage.goto(new URL(link).pathname)
  await expect(customerPage.getByText('Hello Kofi')).toBeVisible()
  await expect(customerPage.getByTestId('shared-owed')).toContainText('40.00')
  await expect(customerPage.getByTestId('shared-pay')).toContainText('0244000111')
  await expect(customerPage.getByRole('link', { name: /Home|Daybook/ })).toHaveCount(0)
  await noSeriousProblems(customerPage)
  await customerPage.goto('/c/AAAAAAAAAAAAAAAAAAAAAA')
  await expect(customerPage.getByText('This link does not work')).toBeVisible()
  await customer.close()
})

test('get your money back: a reminder by SMS when the team has set SMS up', async ({ page, browserName }) => {
  test.skip(browserName !== 'chromium')
  const { email } = await signUpWithPlus(page, 'Zqe Sms Shop')
  switchOnLocally(email, ['collect'])
  await creditSale(page)
  psql(
    `update public.contacts set phone = '024 111 2222' where name = 'Kofi' and business_id in
     (select m.business_id from public.business_memberships m join auth.users u on u.id = m.user_id where u.email = '${email}')`,
  )
  // The SMS service needs mNotify and Arkesel accounts, so the function's answers are played here.
  const sends: Record<string, unknown>[] = []
  await page.route('**/functions/v1/sms-send', async (route) => {
    const body = route.request().postDataJSON() as Record<string, unknown>
    if (body.action === 'status') return route.fulfill({ json: { configured: true, used: 3, limit: 50 } })
    sends.push(body)
    await new Promise((r) => setTimeout(r, 300))
    return route.fulfill({ json: { state: 'sent', used: 4, limit: 50 } })
  })

  await page.goto('/tools/collect')
  await expect(page.getByTestId('sms-left')).toContainText('SMS left this month: 47 of 50')
  await page.getByTestId('sms-open').click()
  await expect(page.getByTestId('sms-preview')).toContainText('Hello Kofi, you owe Zqe Sms Shop GHS 40.00.')
  await page.getByTestId('sms-send').dblclick()
  await expect(page.getByTestId('sms-sent')).toContainText('SMS sent.')
  await expect(page.getByTestId('sms-left')).toContainText('SMS left this month: 46 of 50')
  expect(sends).toHaveLength(1)
  expect(sends[0]).toMatchObject({ action: 'send', lang: 'en' })
  expect(String(sends[0].client_operation_id)).toMatch(/^[0-9a-f-]{36}$/)
})

test('your name on your receipts: a logo and a colour appear on a receipt', async ({ page }) => {
  await signUpWithPlus(page, 'Zqe Brand Shop')
  await page.goto('/settings/business')
  await page.getByTestId('branding-file').setInputFiles({ name: 'logo.png', mimeType: 'image/png', buffer: TINY_PNG })
  await expect(page.getByTestId('branding-preview').locator('img')).toBeVisible()
  // The owner taps the colour circle itself.
  await page.locator('label', { has: page.getByRole('radio', { name: 'Blue' }) }).click()
  await expect(page.getByRole('radio', { name: 'Blue' })).toBeChecked()
  await page.getByRole('switch', { name: /Hide/ }).click()
  await page.getByRole('button', { name: 'Save logo and colour' }).click()
  await expect(page.getByText('Saved. Your invoices and receipts now carry your look.')).toBeVisible()
  await noSeriousProblems(page)

  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('50')
  await page.getByLabel('What did you sell?').fill('Soap')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()
  await expect(page.getByTestId('document-logo')).toBeVisible()
  await expect(page.getByTestId('document-made-with')).toHaveCount(0)
})

test("your shop's day and your week in words", async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Day Shop')
  switchOnLocally(email, ['oversight', 'weekly_summary'])
  await creditSale(page)

  await page.goto('/tools/day')
  await expect(page.getByTestId('day-date')).toHaveText('Today')
  await expect(page.getByTestId('day-sales')).toContainText('100.00')
  await expect(page.getByText('Nobody counted the money on this day.')).toBeVisible()
  // 60 came in as cash; the owner counts 50, so 10 is missing.
  await page.getByLabel('What you counted').fill('50')
  await page.getByRole('button', { name: 'Save the count' }).click()
  await expect(page.getByTestId('day-count').getByText(/10\.00 is missing/)).toBeVisible()
  await expect(page.getByTestId('day-count-line')).toContainText('The book says')
  await noSeriousProblems(page)
  await page.getByTestId('day-before').click()
  await expect(page.getByTestId('day-sales')).toContainText('0.00')

  await page.goto('/tools/week')
  const sentences = page.getByTestId('week-sentences')
  await expect(sentences).toContainText('this week, in 1 sale.')
  await expect(sentences).toContainText('1 customer still owes you')
  await expect(sentences).not.toContainText(/profit/i)
  await noSeriousProblems(page)
})

test('stock: add an item, sell some, and see it run low', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Stock Shop')
  switchOnLocally(email, ['stock'])
  await page.goto('/tools/stock')
  await expect(page.getByText('No items yet')).toBeVisible()
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill('Rice 5 kg')
  await page.getByLabel('How many do you have now?').fill('10')
  await page.getByLabel('Warn me when this many are left').fill('3')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('stock-quantity')).toHaveText('10')
  await expect(page.getByTestId('stock-low')).toHaveCount(0)

  await page.getByTestId('stock-sold').click()
  await page.getByLabel('How many were sold?').fill('8')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('stock-quantity')).toHaveText('2')
  await expect(page.getByTestId('stock-low')).toContainText('1 item is running low.')
  await expect(page.getByTestId('stock-row')).toContainText('8 sold in the last 30 days')
  await noSeriousProblems(page)

  // More cannot be sold than is on the shelf.
  await page.getByTestId('stock-sold').click()
  await page.getByLabel('How many were sold?').fill('5')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('alert')).toBeVisible()
  await expect(page.getByTestId('stock-quantity')).toHaveText('2')
})

test('stock: a sale that says what was sold takes it off the shelf, and undoing it puts it back', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Stock Sale Shop')
  // Every Plus shop has Stock (20261219000100); the switch below only keeps the test independent of that rule.
  switchOnLocally(email, ['stock'])
  await page.goto('/tools/stock')
  await page.getByTestId('stock-add').click()
  await page.getByLabel('Name of the item').fill('Rice 5 kg')
  await page.getByLabel('How many do you have now?').fill('3')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('stock-quantity')).toHaveText('3')

  // A selling price on the item fills in when it is picked on a sale (ADR-018).
  await page.getByTestId('stock-set-price').click()
  await page.getByLabel(/Selling price of one/).fill('45')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('stock-price')).toContainText('45.00')

  await page.goto('/add/sale')
  await page.getByTestId('sale-lines-pick').click()
  await expect(page.getByTestId('sale-lines-stock-item')).toContainText('3 left')
  await page.getByTestId('sale-lines-stock-item').click()
  await expect(page.getByTestId('sale-line-price').getByRole('textbox')).toHaveValue('45.00')
  const more = page.getByRole('button', { name: 'One more Rice 5 kg' })
  await more.click()
  await expect(page.getByTestId('sale-lines-total')).toContainText('90.00')
  // No more can be taken than the shelf holds.
  await more.click()
  await expect(more).toBeDisabled()
  await page.getByRole('button', { name: 'One less Rice 5 kg' }).click()
  await noSeriousProblems(page)
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page).toHaveURL(/daybook/)
  // The item says what was sold.
  await expect(page.getByText('Rice 5 kg').first()).toBeVisible()

  await page.goto('/tools/stock')
  await expect(page.getByTestId('stock-quantity')).toHaveText('1')
  await expect(page.getByTestId('stock-row')).toContainText('2 sold in the last 30 days')

  // A second sale takes the last one; undoing it from the saved note puts that one back.
  await page.goto('/add/sale')
  await page.getByTestId('sale-lines-pick').click()
  await expect(page.getByTestId('sale-lines-stock-item')).toContainText('1 left')
  await page.getByTestId('sale-lines-stock-item').click()
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
  await page.getByTestId('undo').click()
  await expect(page.getByRole('status')).toContainText('Removed')
  await page.goto('/tools/stock')
  await expect(page.getByTestId('stock-quantity')).toHaveText('1')
  await expect(page.getByTestId('stock-row')).toContainText('2 sold in the last 30 days')
})

test('record for a lender: a link shows the kept figures until it is stopped', async ({ page, browser }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Lender Shop')
  switchOnLocally(email, ['loan_record'])
  await creditSale(page)
  await page.goto('/tools/statement')
  await expect(page.getByText('Money available now')).toBeVisible()
  // A new shop shows only the months since it began.
  await expect(page.getByTestId('statement-month')).toHaveCount(1)
  await noSeriousProblems(page)
  await page.getByTestId('statement-make').click()
  const link = (await page.getByTestId('statement-link').textContent())!.trim()
  expect(link).toMatch(/\/s\/[A-Za-z0-9_-]{22,}$/)

  const lender = await browser.newContext()
  const lenderPage = await lender.newPage()
  await lenderPage.goto(new URL(link).pathname)
  await expect(lenderPage.getByRole('heading', { name: 'Business statement' })).toBeVisible()
  await expect(lenderPage.getByText('Zqe Lender Shop')).toBeVisible()
  await expect(lenderPage.getByTestId('lender-made')).toContainText('Kept by Azaria on')
  await expect(lenderPage.locator('main')).toContainText('100.00')
  await noSeriousProblems(lenderPage)

  await page.getByTestId('statement-stop').click()
  await expect(page.getByTestId('statement-make')).toBeVisible()
  await lenderPage.goto(new URL(link).pathname)
  await expect(lenderPage.getByText('This link does not work')).toBeVisible()
  await lender.close()
})

test('all your shops, and the tax helper', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Many Shop')
  switchOnLocally(email, ['branches', 'tax'])
  await creditSale(page)

  await page.goto('/tools/shops')
  await expect(page.getByTestId('shop-card')).toHaveCount(1)
  await expect(page.getByTestId('shop-card')).toContainText('Zqe Many Shop')
  await expect(page.getByTestId('shop-card')).toContainText('100.00')
  await expect(page.getByTestId('shop-add')).toBeVisible()
  await noSeriousProblems(page)

  await page.goto('/tools/tax')
  await expect(page.getByTestId('tax-sales')).toContainText('100.00')
  await expect(page.getByTestId('tax-estimate')).toHaveText('—')
  await page.getByLabel('Your rate, in percent').fill('3')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('tax-estimate')).toContainText('3.00')
  await expect(page.getByText(/Ask GRA or an accountant/)).toBeVisible()
  await noSeriousProblems(page)
})

test('scan a paper: attach on spending and confirm a draft before save', async ({ page, browserName }) => {
  test.skip(browserName !== 'chromium')
  test.setTimeout(180_000)
  const { email } = await signUpWithPlus(page, 'Zqe Paper Shop')

  switchOnLocally(email, ['paper'])
  await page.goto('/')
  await page.getByTestId('home-tools').getByRole('link', { name: 'See all' }).click()
  await expect(page.getByTestId('tool-paper')).toBeVisible()

  await page.goto('/add/expense')
  await expect(page.getByTestId('paper-attach')).toBeVisible()
  await page.getByTestId('paper-attach-file').setInputFiles({
    name: 'slip.png',
    mimeType: 'image/png',
    buffer: TINY_PNG,
  })
  await expect(page.getByTestId('paper-attach').locator('img')).toBeVisible()
  await page.getByLabel('Amount paid').fill('12.50')
  await page.getByLabel('What was it for?').fill('Transport')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Expense recorded')).toBeVisible()

  await page.goto('/tools/paper')
  await expect(page.getByRole('heading', { name: 'Scan a paper' })).toBeVisible()
  await page.getByTestId('paper-file').setInputFiles({
    name: 'note.png',
    mimeType: 'image/png',
    buffer: TINY_PNG,
  })
  // Tiny solid PNG has no text; the draft still opens so the person can type.
  await expect(page.getByTestId('paper-save')).toBeVisible({ timeout: 120_000 })
  await page.getByLabel('Amount', { exact: true }).fill('7.00')
  await page.getByTestId('paper-save').click()
  await expect(page).toHaveURL(/\/daybook\//, { timeout: 30_000 })
})

test('the team switches the pharmacy tool on for a shop that is not a pharmacy', async ({ page }) => {
  const { email } = await signUpWithPlus(page, 'Zqe Switch Shop')
  makeLocalSuperAdmin(email)
  await page.goto('/support?section=shops')
  await page.getByLabel('Shop name or owner email').fill(email)
  await page.getByRole('button', { name: 'Search' }).click()
  // Wait for the search to narrow the list to this account's one shop before opening it.
  await expect(page.getByTestId('shop-count')).toHaveText('1 shop')
  await page.getByRole('button', { name: /Zqe Switch Shop/ }).first().click()
  const panel = page.getByRole('dialog')
  const pharmacy = panel.getByTestId('feature-pharmacy')
  await expect(pharmacy).toHaveAttribute('aria-checked', 'false')
  await page.keyboard.press('Escape')
  await page.goto('/tools')
  await expect(page.getByTestId('tool-stock')).toBeVisible()
  await expect(page.getByTestId('tool-pharmacy')).toHaveCount(0)

  await page.goto('/support?section=shops')
  await page.getByLabel('Shop name or owner email').fill(email)
  await page.getByRole('button', { name: 'Search' }).click()
  await expect(page.getByTestId('shop-count')).toHaveText('1 shop')
  await page.getByRole('button', { name: /Zqe Switch Shop/ }).first().click()
  const again = page.getByRole('dialog').getByTestId('feature-pharmacy')
  await again.click()
  await expect(again).toHaveAttribute('aria-checked', 'true')
  await page.keyboard.press('Escape')
  await page.goto('/tools')
  await expect(page.getByTestId('tool-pharmacy')).toBeVisible()
})

test('every tool on a phone-size and a computer-size screen', async ({ page }, testInfo) => {
  const { email } = await signUpWithPlus(page, 'Sunrise Mini Mart')
  switchOnLocally(email, ALL)
  await creditSale(page)
  await page.goto('/')
  await expect(page.getByTestId('home-tools')).toBeVisible()
  await page.screenshot({ path: testInfo.outputPath('home.png'), fullPage: true })
  for (const path of [
    'tools',
    'tools/collect',
    'tools/day',
    'tools/week',
    'tools/stock',
    'tools/statement',
    'tools/shops',
    'tools/tax',
    'tools/paper',
  ]) {
    await page.goto(`/${path}`)
    await expect(page).toHaveURL(new RegExp(`/${path}$`))
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    await expect(page.getByText('Loading')).toHaveCount(0)
    // Nothing is wider than the screen.
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)
    expect(overflow, path).toBeLessThanOrEqual(1)
    await page.screenshot({ path: testInfo.outputPath(`${path.replace('/', '-')}.png`), fullPage: true })
  }
})
