import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { signUpAndCreateBusiness, signUpWithPlus } from './helpers'

// Design 2026-12-24-account-book-design.md: day totals, choosing the date, charges, supplier debts, the count
// difference and closing the books. The money rules are covered by supabase/tests 0060 to 0065.

async function noSeriousAccessibility(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  expect(results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => v.id)).toEqual([])
}

async function shot(page: Page, name: string) {
  const dir = process.env.SHOT_DIR
  if (dir) await page.screenshot({ path: `${dir}/${test.info().project.name}-${name}.png`, fullPage: true })
}

test('buying on credit, paying the supplier, day totals and closing the books', async ({ page }) => {
  test.setTimeout(180_000)
  await signUpWithPlus(page, 'Zqe Account Book Shop')

  // Bought yesterday, part paid now.
  await page.goto('/add/expense')
  await page.getByLabel('Amount paid').fill('100')
  await page.getByTestId('expense-description').getByRole('textbox').fill('Rice bags')
  await page.getByTestId('entry-date').getByRole('radio', { name: 'Yesterday' }).check()
  await page.getByRole('radio', { name: 'Paid part' }).check()
  await page.getByLabel('Supplier name').fill('Kofi Wholesale')
  await page.getByLabel('Amount paid now').fill('40')
  await noSeriousAccessibility(page)
  await shot(page, 'expense-part-paid')
  await page.getByRole('button', { name: 'Save', exact: true }).dblclick()
  await expect(page).toHaveURL(/daybook/)
  await expect(page.getByTestId('day-totals').first()).toBeVisible()
  await shot(page, 'daybook')

  await page.goto('/')
  await expect(page.getByTestId('home-suppliers')).toContainText('60.00')
  await shot(page, 'home')
  await page.getByTestId('home-suppliers').click()
  await expect(page.getByTestId('suppliers-total')).toContainText('60.00')
  await page.getByRole('link', { name: /Kofi Wholesale/ }).click()
  await page.getByLabel('Amount you are paying').fill('25')
  await page.getByTestId('supplier-pay').dblclick()
  await expect(page.getByText('Payment recorded')).toBeVisible()
  await expect(page.getByTestId('supplier-owed')).toContainText('35.00')
  await noSeriousAccessibility(page)
  await shot(page, 'supplier')

  await page.goto('/settings/close-books')
  page.on('dialog', (dialog) => dialog.accept())
  const yesterday = new Date(Date.now() - 86_400_000).toISOString().slice(0, 10)
  await page.getByLabel('Close everything up to and including').fill(yesterday)
  await page.getByRole('button', { name: 'Close the books' }).click()
  await expect(page.getByTestId('books-state')).toContainText('Closed up to and including')
  await noSeriousAccessibility(page)
  await shot(page, 'close-books')

  // The owner may still undo a closed entry; a manager or staff would need the right.
  await page.goto('/suppliers')
  await page.getByRole('link', { name: /Kofi Wholesale/ }).click()
  await page.getByRole('link', { name: /Rice bags/ }).click()
  await expect(page.getByTestId('closed-day')).toContainText('This day is closed')
  await expect(page.getByRole('button', { name: 'Reverse this entry' })).toBeVisible()

  // Paying a new supplier ahead.
  await page.goto('/suppliers')
  await page.getByTestId('pay-ahead').click()
  await page.getByLabel('Supplier name').fill('Ama Foods')
  await page.getByLabel('Amount you are paying').fill('15')
  await page.getByRole('button', { name: 'Pay supplier' }).dblclick()
  await expect(page.getByTestId('supplier-ahead')).toContainText('15.00')
  await noSeriousAccessibility(page)

  // A closed day refuses a new entry.
  await page.goto('/add/expense')
  await page.getByLabel('Amount paid').fill('5')
  await page.getByTestId('expense-description').getByRole('textbox').fill('Water')
  await page.getByTestId('entry-date').getByRole('radio', { name: 'Yesterday' }).check()
  await page.getByRole('button', { name: 'Save', exact: true }).click()
  await expect(page.getByRole('alert')).toContainText(/closed/i)
})

test('a count difference is written into the books', async ({ page }) => {
  test.setTimeout(120_000)
  // Counting is free: this shop is on the free plan.
  await signUpAndCreateBusiness(page, 'Zqe Count Shop')
  await page.goto('/count-money')
  await page.getByLabel('What you counted').fill('12')
  await page.getByRole('button', { name: 'Save the count' }).click()
  page.on('dialog', (dialog) => dialog.accept('Coins found'))
  await page.getByTestId('write-down').click()
  await expect(page.getByText('Written into the books')).toBeVisible()
  await expect(page.getByTestId('write-down')).toHaveCount(0)
  await noSeriousAccessibility(page)
  await shot(page, 'day-count')
})
