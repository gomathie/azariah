import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { openAdd, signUpAndCreateBusiness } from './helpers'

// Easy mode (Azaria Plus): the simple Home, a sale with the number pad and pictures, the saved
// sheet with Undo, the listen button and the short tour. Payments are off on the local stack,
// so every shop counts as having Plus, which is also how the live site stands today.

/** Replaces the phone's voice with a list the test can read. */
async function captureSpeech(page: Page) {
  await page.addInitScript(() => {
    const said: string[] = []
    ;(window as unknown as { __said: string[] }).__said = said
    class Utterance {
      lang = ''
      rate = 1
      voice = null
      text: string
      constructor(text: string) {
        this.text = text
      }
    }
    Object.defineProperty(window, 'SpeechSynthesisUtterance', { configurable: true, value: Utterance })
    Object.defineProperty(window, 'speechSynthesis', {
      configurable: true,
      value: { cancel() {}, getVoices: () => [], speak: (u: Utterance) => said.push(`${u.lang}: ${u.text}`) },
    })
  })
}
const said = (page: Page) => page.evaluate(() => (window as unknown as { __said: string[] }).__said)

async function turnOnEasyMode(page: Page) {
  await page.goto('/settings')
  await page.getByRole('switch', { name: 'Easy mode' }).click()
  await expect(page.getByRole('switch', { name: 'Easy mode' })).toHaveAttribute('aria-checked', 'true')
  await page.goto('/')
  await expect(page.getByTestId('simple-home')).toBeVisible()
}

/** Reading aloud is off until a person switches it on, in Settings under Azaria Plus. */
async function turnOnReadAloud(page: Page) {
  await page.goto('/settings')
  const toggle = page.getByTestId('group-plus').getByRole('switch', { name: 'Read aloud' })
  await toggle.click()
  await expect(toggle).toHaveAttribute('aria-checked', 'true')
}

async function serious(page: Page) {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
  return results.violations.filter((v) => v.impact === 'serious' || v.impact === 'critical').map((v) => `${v.id}: ${v.help}`)
}

test('a sale with the number pad is saved, said aloud, and can be undone, without a keyboard', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await captureSpeech(page)
  await signUpAndCreateBusiness(page)
  await turnOnReadAloud(page)
  await turnOnEasyMode(page)
  expect(await serious(page), 'simple home').toEqual([])

  await page.getByRole('link', { name: /I sold something/ }).click()
  const form = page.getByTestId('easy-sale')
  await expect(form).toBeVisible()
  for (const key of ['1', '2', '0']) await form.getByRole('button', { name: key, exact: true }).click()
  await expect(page.getByTestId('easy-amount')).toContainText('120')
  expect(await serious(page), 'easy sale').toEqual([])
  // Nothing on the page asked for the keyboard.
  expect(await page.evaluate(() => document.activeElement?.tagName)).not.toBe('INPUT')
  await form.getByRole('button', { name: 'Save' }).click()

  const sheet = page.getByTestId('saved-sheet')
  await expect(sheet.getByRole('heading', { name: 'Sale recorded' })).toBeVisible()
  await expect(page.getByTestId('saved-amount')).toContainText('120.00')
  expect(await said(page)).toContain('en-GB: Sale recorded. one hundred and twenty cedis.')

  await sheet.getByTestId('undo').click()
  await expect(sheet.getByRole('heading', { name: 'Removed' })).toBeVisible()
  await sheet.getByRole('button', { name: 'Done' }).click()
  await expect(page.getByTestId('simple-sold')).toContainText('0.00')

  // A second sale, kept this time, shows in today's figure.
  await page.getByRole('link', { name: /I sold something/ }).click()
  for (const key of ['4', '5', '.', '5']) await page.getByTestId('easy-sale').getByRole('button', { name: key === '.' ? 'Point' : key, exact: true }).click()
  await page.getByTestId('easy-sale').getByRole('button', { name: 'Save' }).click()
  await page.getByTestId('saved-sheet').getByRole('button', { name: 'Done' }).click()
  await expect(page.getByTestId('simple-sold')).toContainText('45.50')

  // The speaker on Home says the figure in words.
  await page.getByTestId('simple-home').getByTestId('listen').first().click()
  expect((await said(page)).at(-1)).toBe('en-GB: Sold today. forty-five cedis and fifty pesewas')

  // "More" opens the full Home, and the way back is offered.
  await page.getByTestId('simple-more').click()
  await expect(page.getByRole('heading', { name: 'Recent entries' })).toBeVisible()
  await page.getByTestId('simple-back').click()
  await expect(page.getByTestId('simple-home')).toBeVisible()
})

test('spending with the number pad is saved without a keyboard', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpAndCreateBusiness(page)
  await turnOnEasyMode(page)

  await page.getByRole('link', { name: /I spent money/ }).click()
  const form = page.getByTestId('easy-expense')
  await expect(form).toBeVisible()
  for (const key of ['3', '5']) await form.getByRole('button', { name: key, exact: true }).click()
  await expect(page.getByTestId('easy-expense-amount')).toContainText('35')
  expect(await page.evaluate(() => document.activeElement?.tagName)).not.toBe('INPUT')
  await form.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByText('Expense recorded')).toBeVisible()
})

test('a partly paid sale in easy mode records what the customer still owes', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await signUpAndCreateBusiness(page)
  await turnOnEasyMode(page)
  await page.getByRole('link', { name: /I sold something/ }).click()
  const form = page.getByTestId('easy-sale')
  for (const key of ['1', '0', '0']) await form.getByRole('button', { name: key, exact: true }).click()
  await form.getByRole('radio', { name: 'Partly paid' }).check()
  for (const key of ['6', '0']) await form.getByRole('button', { name: key, exact: true }).click()
  await expect(page.getByTestId('easy-received')).toContainText('60')
  await expect(form.getByText(/Customer owes/)).toContainText('40.00')
  await form.getByLabel('Name').fill('Kofi')
  await form.getByRole('button', { name: 'Add customer' }).click()
  await expect(form.getByRole('option', { name: 'Kofi', selected: true })).toBeAttached()
  await form.getByRole('button', { name: 'Save' }).click()
  await page.getByTestId('saved-sheet').getByRole('button', { name: 'Done' }).click()
  await expect(page.getByRole('link', { name: /Who owes me/ })).toContainText('40.00')
})

test('on the full form, the saved note in the daybook offers Undo', async ({ page }) => {
  await signUpAndCreateBusiness(page)
  await openAdd(page)
  await page.getByRole('link', { name: /Money in/ }).click()
  await page.getByLabel('Sale amount').fill('75')
  await page.getByRole('button', { name: 'Save' }).click()
  await expect(page.getByRole('status')).toContainText('Sale recorded')
  await page.getByTestId('undo').click()
  await expect(page.getByRole('status')).toContainText('Removed')
  await expect(page.getByTestId('undo')).toHaveCount(0)
  await page.goto('/')
  await expect(page.getByText('Money available').locator('..')).toContainText('0.00')
})

test('a new shop is offered the short tour, which can turn easy mode on', async ({ page }) => {
  await page.setViewportSize({ width: 393, height: 852 })
  await captureSpeech(page)
  await signUpAndCreateBusiness(page)
  await page.getByTestId('tour-offer').getByRole('link', { name: 'Show me' }).click()
  await expect(page.getByRole('heading', { level: 2, name: 'Record a sale' })).toBeVisible()
  expect(await serious(page), 'tour').toEqual([])
  await page.getByTestId('tour-next').click()
  await expect(page.getByRole('heading', { level: 2, name: 'Record money you spend' })).toBeVisible()
  expect((await said(page)).at(-1)).toContain('Record money you spend')
  await page.getByTestId('tour-next').click()
  await page.getByTestId('tour-next').click()
  await expect(page.getByRole('heading', { level: 2, name: 'Tap the speaker to listen' })).toBeVisible()
  await page.getByTestId('tour-easy').click()
  await expect(page.getByTestId('simple-home')).toBeVisible()
  // Seen once: it is not offered again.
  await expect(page.getByTestId('tour-offer')).toHaveCount(0)
})

test('in Twi the speaker is shown switched off, with the reason', async ({ page }) => {
  await captureSpeech(page)
  await signUpAndCreateBusiness(page)
  await page.goto('/settings/profile')
  await page.getByLabel('Language').selectOption('tw')
  await page.goto('/settings')
  await page.getByTestId('group-plus').getByTestId('listen-row').getByRole('switch').click()
  await page.goto('/')
  const speaker = page.getByTestId('listen').first()
  await expect(speaker).toBeDisabled()
  await expect(speaker).toHaveAttribute('aria-label', /Twi/)
})

test('read aloud is off until it is switched on under Azaria Plus in Settings', async ({ page }) => {
  await captureSpeech(page)
  await signUpAndCreateBusiness(page)
  await expect(page.getByRole('heading', { level: 1 }).first()).toBeVisible()
  await expect(page.getByTestId('listen')).toHaveCount(0)
  await page.goto('/settings')
  const toggle = page.getByTestId('group-plus').getByTestId('listen-row').getByRole('switch')
  await expect(toggle).toHaveAttribute('aria-checked', 'false')
  await toggle.click()
  await expect(toggle).toHaveAttribute('aria-checked', 'true')
  await page.goto('/')
  await expect(page.getByTestId('listen').first()).toBeVisible()
})
