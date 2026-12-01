import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

test('a receipt made offline is provisional, then becomes a numbered receipt after sync', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/receipt')
  await expect(page.getByLabel('Received into')).toBeVisible()
  await expect(page.getByRole('option', { name: 'Mobile Money' })).toBeAttached()
  // Let the form finish loading the provisional page in the background, as it does on any phone
  // that was online a moment ago (the installed app has every screen already).
  await page.waitForFunction(() =>
    performance.getEntriesByType('resource').some((entry) => entry.name.includes('ProvisionalReceiptView')),
  )

  await page.context().setOffline(true)
  await page.getByLabel('Amount received').fill('245')
  await page.getByLabel('Received into').selectOption({ label: 'Mobile Money' })
  await page.getByLabel('What did you sell?').fill('Rice and oil')
  await page.getByRole('button', { name: 'Make receipt' }).click()

  // Provisional: clearly marked, no number, nothing invented.
  await expect(page).toHaveURL(/\/documents\/provisional\//)
  await expect(page.getByText('Provisional', { exact: true })).toBeVisible()
  await expect(page.getByText('Given after sync')).toBeVisible()
  await expect(page.getByText('Mobile Money')).toBeVisible()
  await expect(page.getByText(/RCT-\d/)).toHaveCount(0)
  await expect(page.getByText(/not in your books yet/i)).toBeVisible()

  // Back online: the sale syncs and the numbered receipt is issued.
  await page.context().setOffline(false)
  await page.getByRole('button', { name: 'Sync' }).click()
  await expect(page.getByText('numbered receipt is ready')).toBeVisible()
  await page.getByRole('button', { name: 'Open the numbered receipt' }).click()
  await expect(page).toHaveURL(/\/documents\/(?!provisional)/)
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()
  await expect(page.getByText('Paid', { exact: true })).toBeVisible()
  await expect(page.getByText('Rice and oil')).toBeVisible()
})
