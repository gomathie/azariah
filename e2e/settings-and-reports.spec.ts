import { expect, test } from '@playwright/test'
import { keepPlusLocally, openAdd, PASSWORD, signUpAndCreateBusiness } from './helpers'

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

test('help opens, and privacy opens from About', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/help')
  await expect(page.getByRole('heading', { name: 'Help', level: 1 })).toBeVisible()
  // Privacy is reached from About.
  await page.goto('/about')
  await page.getByTestId('about-privacy').click()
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

test('settings are grouped, and the owner can correct the shop name and their own name', async ({ page }) => {
  await signUpAndCreateBusiness(page, 'Sunrise Mni Mart')
  await page.goto('/settings')
  for (const group of ['Your shop', 'This phone', 'You', 'Help', 'Your records']) {
    await expect(page.getByRole('heading', { level: 2, name: group, exact: true })).toBeVisible()
  }
  // A new shop is on the free plan while payments are off: Plus says who to ask, with nothing to buy (2026-12-14).
  await expect(page.getByTestId('group-plus')).toHaveCount(0)
  await expect(page.getByTestId('group-plus-ask')).toContainText('Speak to your Azaria account manager to turn on Azaria Premium for you.')
  await expect(page.getByTestId('group-plus-ask').getByRole('listitem')).toHaveCount(10)
  await expect(page.getByTestId('group-plus-ask').getByRole('link')).toHaveCount(0)

  await page.getByRole('link', { name: /Shop details/ }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Shop details' })).toBeVisible()
  await expect(page.getByText('Ghana', { exact: true })).toBeVisible()
  // Staff is reached from the shop's own page.
  await expect(page.getByTestId('shop-people').getByRole('link', { name: /Staff/ })).toBeVisible()
  await page.getByLabel('Shop name').fill('Sunrise Mini Mart')
  await page.getByRole('button', { name: 'Save name' }).click()
  await expect(page.getByText('Name saved.')).toBeVisible()
  await page.reload()
  await expect(page.getByLabel('Shop name')).toHaveValue('Sunrise Mini Mart')

  await page.goto('/settings/profile')
  await page.getByLabel('Your name').fill('Ama Serwaa')
  await page.getByRole('button', { name: 'Save name' }).click()
  await expect(page.getByText('Name saved.')).toBeVisible()

  // Without the current password nothing is changed; a wrong one is refused.
  await page.getByLabel('New password', { exact: true }).fill('password-456')
  await page.getByLabel('Type the new password again').fill('password-456')
  await page.getByRole('button', { name: 'Update password' }).click()
  await expect(page.getByText('Type your current password first.')).toBeVisible()
  await page.getByLabel('Current password').fill('not-my-password')
  await page.getByRole('button', { name: 'Update password' }).click()
  await expect(page.getByText('The current password is not right.')).toBeVisible()

  await page.getByLabel('Current password').fill(PASSWORD)
  await page.getByLabel('Type the new password again').fill('password-457')
  await page.getByRole('button', { name: 'Update password' }).click()
  await expect(page.getByText('The two passwords are not the same.')).toBeVisible()
  await page.getByLabel('Type the new password again').fill('password-456')
  await page.getByRole('button', { name: 'Update password' }).click()
  await expect(page.getByText('Password changed.')).toBeVisible()
})

test('a visitor reads About, with its parts laid out, and can start from there', async ({ page }) => {
  await page.goto('/about')
  await expect(page.getByRole('heading', { name: 'About Azaria', level: 1 })).toBeVisible()
  await expect(page.getByRole('heading', { name: 'Five questions, every day' })).toBeVisible()
  await expect(page.locator('[data-kind="questions"] ol > li')).toHaveCount(5)
  await expect(page.getByText('It is not a bank', { exact: false })).toBeVisible()
  // Nothing runs off the side of the screen.
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true)
  const { default: AxeBuilder } = await import('@axe-core/playwright')
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])
  await page.getByTestId('about-signup').click()
  await expect(page).toHaveURL(/signup|sign-up|register/)
})

test('a shop that kept Plus sees the Azaria Plus group, free for now', async ({ page }) => {
  const { email } = await signUpAndCreateBusiness(page)
  keepPlusLocally(email)
  await page.goto('/settings')
  await expect(page.getByRole('heading', { level: 2, name: 'Azaria Premium', exact: true })).toBeVisible()
  await expect(page.getByTestId('group-plus')).toContainText('Free for now')
  await expect(page.getByTestId('group-plus-ask')).toHaveCount(0)
})
