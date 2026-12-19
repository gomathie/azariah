import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

// Invoices and receipts beside Reports (owner, 2026-12-19). Which invoices count as paid is covered by
// supabase/tests/0058; this follows one person through the three tabs.

async function makeInvoice(page: Page, customer: string, amount: string) {
  await page.goto('/add/invoice')
  await page.getByLabel('Sale amount').fill(amount)
  await page.getByLabel('Name').fill(customer)
  await page.getByRole('button', { name: 'Add customer' }).click()
  await expect(page.getByRole('option', { name: customer, selected: true })).toBeAttached()
  await page.getByRole('button', { name: 'Make invoice' }).click()
  await expect(page.getByText(/INV-\d+/).first()).toBeVisible()
}

test('invoices have their own tab: found by customer, not paid, and opened', async ({ page }) => {
  test.setTimeout(150_000)
  await signUpAndCreateBusiness(page, 'Zdl List Shop')
  await page.goto('/reports')
  await page.getByTestId('tab-invoices').click()
  await expect(page.getByText('No invoices yet.')).toBeVisible()

  await makeInvoice(page, 'Kofi Mensah', '120')
  await makeInvoice(page, 'Abena Osei', '80')

  await page.goto('/reports?tab=invoices')
  const list = page.getByTestId('document-list')
  await expect(list.getByRole('listitem')).toHaveCount(2)
  await expect(list.getByRole('listitem').first()).toContainText('Abena Osei')
  await expect(list.getByRole('listitem').first()).toContainText('INV-0002')
  await expect(list.getByRole('listitem').first()).toContainText('Not paid')
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])
  await page.screenshot({ path: 'test-results/document-list.png' })

  await page.getByRole('button', { name: 'Paid', exact: true }).click()
  await expect(page.getByText('Nothing found.')).toBeVisible()
  await page.getByRole('button', { name: 'Not paid', exact: true }).click()
  await page.getByRole('searchbox', { name: 'Customer or number' }).fill('kofi')
  await expect(list.getByRole('listitem')).toHaveCount(1)
  await list.getByRole('link').click()
  await expect(page).toHaveURL(/\/documents\//)
  await expect(page.getByText('INV-0001').first()).toBeVisible()

  // Back returns to the Invoices tab, not to Reports.
  await page.goBack()
  await expect(page.getByTestId('tab-invoices')).toHaveAttribute('aria-current', 'page')

  await page.getByTestId('tab-receipts').click()
  await expect(page.getByText('No receipts yet.')).toBeVisible()
  await page.getByTestId('tab-reports').click()
  await expect(page.getByLabel('Report', { exact: true })).toBeVisible()
})
