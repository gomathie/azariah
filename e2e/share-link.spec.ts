import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness } from './helpers'

test('a customer link shows one real document without sign-in, until sharing stops', async ({ page, browser }) => {
  await signUpAndCreateBusiness(page)
  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('245')
  await page.getByLabel('Received into').selectOption({ label: 'Mobile Money' })
  await page.getByLabel('What did you sell?').fill('Rice and oil')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()

  // Payments are off locally, so every shop has Plus and can make a link.
  await page.getByRole('button', { name: 'Make a customer link' }).click()
  const linkText = page.getByText(/\/r\/[A-Za-z0-9_-]{22}$/)
  await expect(linkText).toBeVisible()
  const link = (await linkText.textContent())!.trim()
  const path = new URL(link).pathname

  // A stranger with the link, not signed in, sees that document and can download it.
  const customer = await browser.newContext()
  const customerPage = await customer.newPage()
  await customerPage.goto(path)
  await expect(customerPage.getByText('Rice and oil')).toBeVisible()
  await expect(customerPage.getByText('Paid', { exact: true })).toBeVisible()
  await expect(customerPage.getByText('Mobile Money')).toBeVisible()
  await expect(customerPage.getByRole('link', { name: /Home|Daybook/ })).toHaveCount(0)
  const [download] = await Promise.all([
    customerPage.waitForEvent('download'),
    customerPage.getByRole('button', { name: 'Download PDF' }).click(),
  ])
  expect(download.suggestedFilename()).toMatch(/^RCT-\d+\.pdf$/)

  // Made-up links, including a document number, show nothing.
  await customerPage.goto('/r/RCT-0001')
  await expect(customerPage.getByText('This link does not work')).toBeVisible()
  await customerPage.goto('/r/AAAAAAAAAAAAAAAAAAAAAA')
  await expect(customerPage.getByText('This link does not work')).toBeVisible()

  // Stop sharing: the old link dies for good.
  await page.getByRole('button', { name: 'Stop sharing' }).click()
  await expect(page.getByRole('button', { name: 'Make a customer link' })).toBeVisible()
  await customerPage.goto(path)
  await expect(customerPage.getByText('This link does not work')).toBeVisible()
  await expect(customerPage.getByText('Rice and oil')).toHaveCount(0)
  await customer.close()
})
