import { expect, test } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

test('record a partly paid sale and see it in the daybook', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await openAdd(page)
  await page.getByTestId('add-sale').click()

  await page.getByLabel('Sale amount').fill('100')
  await page.getByRole('radio', { name: 'Mobile Money' }).check()
  await page.getByRole('checkbox', { name: 'Only part was paid now' }).check()
  await page.getByLabel('Money received').fill('60')
  await page.getByLabel('Name').fill('Kofi')
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: 'Kofi', selected: true })).toBeAttached()
  await page.getByLabel('What did you sell?').fill('Oil')
  await page.getByRole('button', { name: 'Save' }).click()

  await expect(page.getByRole('status')).toContainText('Sale recorded')
  await expect(page.getByRole('listitem').filter({ hasText: 'Oil' })).toBeVisible()
  await expect(page.getByText('Customer owes')).toHaveCount(0)
})

test('on a phone, + opens a panel near the thumb and Back closes it', async ({ page }) => {
  // The panel is for phones; computers keep the Add page. Phone width on every project.
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpAndCreateBusiness(page)
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  const panel = page.getByRole('dialog')
  await expect(panel).toBeVisible()
  // The panel rises from the bottom: the first tile already reaches into the lower half, in thumb reach.
  const box = await panel.getByTestId('add-sale').boundingBox()
  const height = page.viewportSize()?.height ?? 0
  expect(box && box.y + box.height > height / 2).toBe(true)
  await page.screenshot({ path: 'test-results/add-panel.png' })
  // The less common choices are in view without opening anything.
  await expect(panel.getByRole('link', { name: 'Loans' })).toBeInViewport()
  // The phone's back button closes it and leaves the page underneath.
  await page.goBack()
  await expect(panel).toBeHidden()
  await expect(page).not.toHaveURL(/add=1/)
  // Close from the + button, now labelled Close.
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await page.getByRole('navigation').getByRole('button', { name: 'Close', exact: true }).click()
  await expect(panel).toBeHidden()
  // The × in the panel closes it too.
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await panel.getByTestId('add-sheet-close').click()
  await expect(panel).toBeHidden()
  // Choosing Expense goes straight to the form, with Save in view without scrolling.
  await page.getByRole('button', { name: 'Add', exact: true }).click()
  await panel.getByTestId('add-expense').click()
  await expect(page.getByRole('button', { name: 'Save' })).toBeInViewport()
})

test('Save tapped twice before the accounts have arrived saves one sale and one receipt, not two', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  // A slow phone: the shop's accounts take two seconds to arrive.
  await page.route('**/rest/v1/money_accounts*', async (route) => {
    await new Promise((done) => setTimeout(done, 2000))
    await route.continue()
  })

  await page.goto('/add/sale')
  await page.getByLabel('Sale amount').fill('25')
  await page.getByRole('button', { name: 'Save' }).dblclick()
  await expect(page.getByRole('status')).toContainText('Sale recorded')

  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('40')
  await page.getByRole('button', { name: 'Make receipt' }).dblclick()
  await expect(page).toHaveURL(/\/documents\//, { timeout: 30_000 })

  // 25 and 40 once each. A second copy of either would show here.
  await page.goto('/accounts')
  await expect(page.getByRole('link', { name: /Cash\s*GH₵65\.00/ })).toBeVisible()
})

