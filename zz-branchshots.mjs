import { chromium } from '@playwright/test'
const dir = 'C:/Users/gomat/AppData/Local/Temp/claude/a6645e2a60ec4d78/b41cd061-8d0a-4041-a944-6a72712ebb61/scratchpad/shots'
const browser = await chromium.launch()
const page = await browser.newPage({ viewport: { width: 390, height: 844 }, acceptDownloads: true })
for (const id of ['RCT-0042', 'INV-0017']) {
  await page.goto(`http://localhost:5199/documents/${id}`, { waitUntil: 'networkidle' })
  await page.waitForTimeout(800)
  await page.screenshot({ path: `${dir}/branch-${id}.png`, fullPage: true })
  const btn = page.getByRole('button', { name: /Download PDF/ })
  if (await btn.count()) {
    const [dl] = await Promise.all([page.waitForEvent('download', { timeout: 15000 }), btn.click()])
    await dl.saveAs(`${dir}/branch-${id}.pdf`)
  }
  console.log(id, 'url', page.url())
}
await browser.close()
