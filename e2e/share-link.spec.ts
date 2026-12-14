import { expect, test } from '@playwright/test'
import { signUpAndCreateBusiness, signUpWithPlus } from './helpers'

test('a customer link shows one real document without sign-in, until sharing stops', async ({ page, browser }) => {
  await signUpWithPlus(page)
  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('245')
  await page.getByLabel('Received into').selectOption({ label: 'Mobile Money' })
  await page.getByLabel('What did you sell?').fill('Rice and oil')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()

  // The shop keeps Plus (signUpWithPlus), so it can make a link.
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

test('without the link functions, the panel hides and WhatsApp sends the document as text', async ({ page }) => {
  // A browser that cannot hand a file to another app, as on most computers.
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'canShare', { value: undefined, configurable: true })
  })
  // As on a database that does not have share links yet.
  await page.route('**/rest/v1/rpc/rpc_get_document_share', (route) =>
    route.fulfill({ status: 404, contentType: 'application/json', body: '{"message":"function not found"}' }),
  )
  // Keep the test off the real WhatsApp site.
  await page.context().route(/https:\/\/(wa\.me|api\.whatsapp\.com)\//, (route) =>
    route.fulfill({ status: 200, contentType: 'text/html', body: '<p>WhatsApp</p>' }),
  )
  await signUpAndCreateBusiness(page)
  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('80')
  await page.getByLabel('What did you sell?').fill('Sugar')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()
  await expect(page.getByRole('heading', { name: 'Customer link' })).toHaveCount(0)

  const [whatsapp] = await Promise.all([
    page.context().waitForEvent('page'),
    page.getByRole('button', { name: 'Share on WhatsApp' }).click(),
  ])
  const sent = decodeURIComponent(whatsapp.url())
  expect(sent).toMatch(/^https:\/\/wa\.me\//)
  expect(sent).toContain('Sugar')
  expect(sent).not.toContain('/r/')
  await whatsapp.close()
})

test('on a phone that can share files, WhatsApp is handed the PDF itself, not a link', async ({ page }) => {
  // Stand in for the phone's share sheet and keep what it was given.
  await page.addInitScript(() => {
    const kept: { name: string; type: string; size: number; head: string; text: string; url: string }[] = []
    ;(window as unknown as { sharedFiles: typeof kept }).sharedFiles = kept
    Object.defineProperty(navigator, 'canShare', {
      configurable: true,
      value: (data: ShareData) => !!data.files && data.files.every((f) => f.type === 'application/pdf'),
    })
    Object.defineProperty(navigator, 'share', {
      configurable: true,
      value: async (data: ShareData) => {
        for (const file of data.files ?? []) {
          const head = new TextDecoder().decode((await file.arrayBuffer()).slice(0, 5))
          kept.push({ name: file.name, type: file.type, size: file.size, head, text: data.text ?? '', url: data.url ?? '' })
        }
      },
    })
  })
  // WhatsApp's site must not be opened at all.
  let openedWhatsApp = false
  await page.context().route(/https:\/\/(wa\.me|api\.whatsapp\.com)\//, (route) => {
    openedWhatsApp = true
    return route.fulfill({ status: 200, contentType: 'text/html', body: '<p>WhatsApp</p>' })
  })

  await signUpAndCreateBusiness(page, 'Sunrise Mini Mart')
  for (const [path, label, button, number, customer] of [
    ['/add/receipt', 'Amount received', 'Make receipt', /RCT-\d+/, 'Ama Owusu'],
    ['/add/invoice', 'Sale amount', 'Make invoice', /INV-\d+/, 'Kojo Mensah'],
  ] as const) {
    await page.goto(path)
    await page.getByLabel(label).fill('120')
    await page.getByLabel('Name').fill(customer)
    await page.getByRole('button', { name: 'Add customer' }).click()
    await expect(page.getByRole('option', { name: customer, selected: true })).toBeAttached()
    await page.getByRole('button', { name: button }).click()
    await expect(page.getByText(number).first()).toBeVisible()
    await expect(page.getByTestId('document-send-hint')).toBeVisible()

    await page.evaluate(() => ((window as unknown as { sharedFiles: unknown[] }).sharedFiles.length = 0))
    await page.getByRole('button', { name: 'Share on WhatsApp' }).click()
    await expect.poll(() => page.evaluate(() => (window as unknown as { sharedFiles: unknown[] }).sharedFiles.length)).toBe(1)
    const [file] = await page.evaluate(
      () => (window as unknown as { sharedFiles: { name: string; type: string; size: number; head: string; text: string; url: string }[] }).sharedFiles,
    )
    expect(file!.name).toMatch(/^(RCT|INV)-\d+\.pdf$/)
    expect(file!.type).toBe('application/pdf')
    expect(file!.head).toBe('%PDF-')
    expect(file!.size).toBeGreaterThan(1000)
    expect(file!.text).toContain('Sunrise Mini Mart')
    expect(file!.text + file!.url).not.toContain('/r/')
  }
  expect(openedWhatsApp).toBe(false)
})


test('on a small phone the PDF and WhatsApp buttons keep their words on one line, in English and French', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 })
  await signUpAndCreateBusiness(page)
  await page.goto('/add/receipt')
  await page.getByLabel('Amount received').fill('50')
  await page.getByRole('button', { name: 'Make receipt' }).click()
  await expect(page.getByText(/RCT-\d+/).first()).toBeVisible()
  const oneLine = async () => {
    const buttons = [
      page.getByRole('button', { name: /Download PDF|Télécharger le PDF/ }),
      page.getByRole('button', { name: /WhatsApp/ }),
    ]
    for (const button of buttons) {
      await expect(button).toHaveCount(1)
      const label = button.locator('span').first()
      const box = await label.boundingBox()
      const lineHeight = await label.evaluate((el) => parseFloat(getComputedStyle(el).lineHeight))
      expect(box!.height).toBeLessThan(lineHeight * 1.5)
      const buttonBox = await button.boundingBox()
      expect(buttonBox!.x + buttonBox!.width).toBeLessThanOrEqual(360)
    }
  }
  await oneLine()
  const url = page.url()
  await page.goto('/settings/profile')
  await page.getByLabel('Language').selectOption({ label: 'Français' })
  await expect(page.getByRole('heading', { name: 'Profil', level: 1 })).toBeVisible()
  await page.goto(url)
  await expect(page.getByRole('button', { name: /Télécharger le PDF/ })).toBeVisible()
  await oneLine()
})
