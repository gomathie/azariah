import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// The pop-up that offers to put Azaria on the home screen. The browser's own install offer cannot be made to
// appear in a test, so the test sends the same event the browser sends and keeps note of whether it was used.

async function offerInstall(page: Page, answer: 'accepted' | 'dismissed') {
  await page.evaluate((outcome) => {
    const offer = Object.assign(new Event('beforeinstallprompt'), {
      prompt: async () => {
        ;(window as unknown as { installAsked: number }).installAsked = ((window as unknown as { installAsked?: number }).installAsked ?? 0) + 1
      },
      userChoice: Promise.resolve({ outcome }),
    })
    window.dispatchEvent(offer)
  }, answer)
}

test('someone who has not installed Azaria is offered it on Home, and one tap installs', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await expect(page.getByTestId('install-prompt')).toHaveCount(0)

  await offerInstall(page, 'accepted')
  const popup = page.getByTestId('install-prompt')
  await expect(popup).toBeVisible()
  await expect(popup.getByRole('heading', { name: 'Install the Azaria app (recommended)' })).toBeVisible()
  // It covers nothing: Home behind it still works, and nothing is wider than the screen.
  await expect(page.getByRole('heading', { name: 'Home', exact: true })).toBeVisible()
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true)
  const serious = (await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations.filter(
    (v) => v.impact === 'serious' || v.impact === 'critical',
  )
  expect(serious.map((v) => `${v.id}: ${v.nodes[0]?.target.join(' ')}`)).toEqual([])

  await popup.getByRole('button', { name: 'Install app' }).click()
  await expect.poll(() => page.evaluate(() => (window as unknown as { installAsked?: number }).installAsked)).toBe(1)
  await expect(popup).toHaveCount(0)

  // The profile menu no longer carries an install line.
  await page.getByRole('button', { name: 'Account menu' }).click()
  await expect(page.getByText('Install app')).toHaveCount(0)
})

test('Later puts the offer away, also after a reload, and it shows only on Home', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await offerInstall(page, 'accepted')
  const popup = page.getByTestId('install-prompt')
  await expect(popup).toBeVisible()

  // Not on a form, where it would sit over Save.
  await page.getByRole('link', { name: 'Daybook' }).first().click()
  await expect(page.getByRole('heading', { level: 1, name: 'Daybook' })).toBeVisible()
  await expect(popup).toHaveCount(0)
  await page.getByRole('link', { name: 'Home' }).first().click()
  await expect(popup).toBeVisible()

  await popup.getByRole('button', { name: 'Later' }).click()
  await expect(popup).toHaveCount(0)
  await page.reload()
  await expect(page.getByRole('heading', { name: 'Home', exact: true })).toBeVisible()
  await offerInstall(page, 'accepted')
  await expect(popup).toHaveCount(0)
})

test('saying no to the phone’s own question also puts the offer away', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await offerInstall(page, 'dismissed')
  const popup = page.getByTestId('install-prompt')
  await popup.getByRole('button', { name: 'Install app' }).click()
  await expect(popup).toHaveCount(0)
  await offerInstall(page, 'accepted')
  await expect(popup).toHaveCount(0)
})

test('Later lasts one day, and Settings still offers Install app in the meantime', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await offerInstall(page, 'accepted')
  const popup = page.getByTestId('install-prompt')
  await popup.getByRole('button', { name: 'Later' }).click()
  await expect(popup).toHaveCount(0)
  const until = Number(await page.evaluate(() => localStorage.getItem('azaria.install.later')))
  const day = 24 * 60 * 60 * 1000
  expect(until - Date.now()).toBeGreaterThan(day - 60_000)
  expect(until - Date.now()).toBeLessThanOrEqual(day)

  await page.goto('/settings')
  await offerInstall(page, 'accepted')
  const row = page.getByTestId('settings-install')
  await expect(row).toContainText('Install app')
  await expect(row).toContainText('Recommended')
  await row.click()
  await expect.poll(() => page.evaluate(() => (window as unknown as { installAsked?: number }).installAsked)).toBe(1)
  // Once installed, the line goes.
  await expect(row).toHaveCount(0)

  // A day later the pop-up is back on Home.
  await page.evaluate(() => localStorage.setItem('azaria.install.later', String(Date.now() - 1)))
  await page.goto('/')
  await offerInstall(page, 'accepted')
  await expect(popup).toBeVisible()
})
