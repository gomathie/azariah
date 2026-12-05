import { expect, test } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

test('a sale saved offline syncs once and stays a single daybook row', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await openAdd(page)
  await page.getByRole('link', { name: /Money in/ }).click()
  await expect(page.getByRole('radio', { name: 'Cash' })).toBeAttached()

  await page.context().setOffline(true)
  await page.getByLabel('Sale amount').fill('15')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Saved on this device')).toBeVisible()

  // The bar at the top keeps saying that the entry is on this phone only.
  await expect(page.getByTestId('sync-reminder')).toContainText('1 entry is saved on this phone only')

  // Back online the app sends it by itself; nobody has to remember to press Sync.
  await page.context().setOffline(false)
  await expect(page.getByTestId('sync-reminder')).toHaveCount(0)
  await page.goto('/daybook')
  await expect(page.getByRole('listitem')).toHaveCount(1)

  await page.reload()
  await expect(page.getByRole('listitem')).toHaveCount(1)
})

test('signing out with an unsent entry asks first', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await openAdd(page)
  await page.getByRole('link', { name: /Money in/ }).click()
  await expect(page.getByRole('radio', { name: 'Cash' })).toBeAttached()
  await page.context().setOffline(true)
  await page.getByLabel('Sale amount').fill('15')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByTestId('sync-reminder')).toContainText('saved on this phone only')

  let asked = ''
  page.once('dialog', async (dialog) => {
    asked = dialog.message()
    await dialog.dismiss()
  })
  await page.getByRole('button', { name: 'Account menu' }).click()
  await page.getByRole('button', { name: 'Sign out' }).click()
  await expect.poll(() => asked).toContain('has not been sent')
  // "Cancel" keeps the person signed in, with the entry still waiting.
  await expect(page.getByTestId('sync-reminder')).toBeVisible()
  await page.context().setOffline(false)
  await expect(page.getByTestId('sync-reminder')).toHaveCount(0)
})
