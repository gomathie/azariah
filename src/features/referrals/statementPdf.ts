import { PDFDocument, StandardFonts, rgb, type PDFFont, type PDFPage } from 'pdf-lib'
import { pdfSafe } from '@/features/documents/pdf'
import type { Earning, EarningMonth, EarningTotals } from '@/features/referrals/api'

/**
 * An account manager's statement as a PDF: what is ready, waiting and paid, month by month,
 * then each earning. It is made on the phone from the same figures the page shows.
 */

export interface StatementLabels {
  title: string
  /** e.g. "Code KOFI7 · made on 5 Dec 2026" */
  subtitle: string
  rate: string
  payable: string
  waiting: string
  paidOut: string
  byMonth: string
  monthEarned: string
  monthPaid: string
  each: string
  date: string
  shop: string
  share: string
  amount: string
  state: string
  none: string
  /** Shown when the list was cut short. */
  cut: string | null
}

export interface StatementRow {
  date: string
  shop: string
  share: string
  amount: string
  state: string
}

export interface StatementInput {
  labels: StatementLabels
  totals: { currency: string; payable: string; waiting: string; paidOut: string }[]
  months: { month: string; earned: string; paidOut: string }[]
  rows: StatementRow[]
}

/** "GHS 1,500.00": the code and plain digits, because the PDF font has no cedi sign. */
export function statementMoney(minor: number, currency: string): string {
  let digits = 2
  try {
    digits = new Intl.NumberFormat('en', { style: 'currency', currency }).resolvedOptions().maximumFractionDigits ?? 2
  } catch {
    digits = 2
  }
  const value = new Intl.NumberFormat('en-US', { minimumFractionDigits: digits, maximumFractionDigits: digits }).format(minor / 10 ** digits)
  return `${currency} ${value}`
}

/** How one earning stands today, in the words the page uses. */
export function earningState(row: Earning, now: Date): 'paid' | 'cancelled' | 'waiting' | 'payable' {
  if (row.status === 'paid_out') return 'paid'
  if (row.status === 'cancelled') return 'cancelled'
  return new Date(row.payable_at) > now ? 'waiting' : 'payable'
}

export const totalsForPdf = (totals: EarningTotals[]) =>
  totals.map((t) => ({
    currency: t.currency_code,
    payable: statementMoney(t.payable_minor, t.currency_code),
    waiting: statementMoney(t.waiting_minor, t.currency_code),
    paidOut: statementMoney(t.paid_out_minor, t.currency_code),
  }))

export const monthsForPdf = (months: EarningMonth[], name: (month: string) => string) =>
  months.map((m) => ({
    month: name(m.month),
    earned: statementMoney(m.earned_minor, m.currency_code),
    paidOut: statementMoney(m.paid_out_minor, m.currency_code),
  }))

const PAGE: [number, number] = [595.28, 841.89]
const LEFT = 48
const RIGHT = 547
const ROW = 18

function fit(value: string, font: PDFFont, size: number, width: number): string {
  let out = pdfSafe(value)
  if (font.widthOfTextAtSize(out, size) <= width) return out
  while (out.length > 1 && font.widthOfTextAtSize(`${out}...`, size) > width) out = out.slice(0, -1)
  return `${out}...`
}

export async function buildStatementPdf(input: StatementInput): Promise<Uint8Array> {
  const { labels } = input
  const pdf = await PDFDocument.create()
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)
  const teal = rgb(15 / 255, 118 / 255, 110 / 255)
  const ink = rgb(15 / 255, 23 / 255, 42 / 255)
  const muted = rgb(71 / 255, 85 / 255, 105 / 255)
  const rule = rgb(203 / 255, 213 / 255, 225 / 255)

  let page: PDFPage = pdf.addPage(PAGE)
  let y = PAGE[1] - 56
  const room = (needed: number) => {
    if (y < needed) {
      page = pdf.addPage(PAGE)
      y = PAGE[1] - 56
      return true
    }
    return false
  }
  /** Columns as [x, width, right-aligned]. */
  const line = (cells: string[], cols: [number, number, boolean][], font: PDFFont, color = ink) => {
    cells.forEach((value, i) => {
      const [x, width, right] = cols[i] ?? [LEFT, 100, false]
      const shown = fit(value, font, 10, width - 6)
      page.drawText(shown, { x: right ? x + width - font.widthOfTextAtSize(shown, 10) : x, y, size: 10, font, color })
    })
    y -= ROW
  }
  const heading = (text: string) => {
    room(120)
    y -= 10
    page.drawText(fit(text, bold, 12, RIGHT - LEFT), { x: LEFT, y, size: 12, font: bold, color: ink })
    y -= 8
    page.drawLine({ start: { x: LEFT, y }, end: { x: RIGHT, y }, thickness: 0.75, color: rule })
    y -= ROW
  }

  page.drawText('Azaria', { x: LEFT, y, size: 16, font: bold, color: teal })
  y -= 22
  page.drawText(fit(labels.title, bold, 13, RIGHT - LEFT), { x: LEFT, y, size: 13, font: bold, color: ink })
  y -= 18
  page.drawText(fit(labels.subtitle, regular, 10, RIGHT - LEFT), { x: LEFT, y, size: 10, font: regular, color: muted })
  y -= 14
  page.drawText(fit(labels.rate, regular, 10, RIGHT - LEFT), { x: LEFT, y, size: 10, font: regular, color: muted })
  y -= 12
  page.drawLine({ start: { x: LEFT, y }, end: { x: RIGHT, y }, thickness: 1, color: teal })
  y -= 24

  const third = (RIGHT - LEFT) / 3
  const totalCols: [number, number, boolean][] = [
    [LEFT, third, false],
    [LEFT + third, third, false],
    [LEFT + third * 2, third, false],
  ]
  line([labels.payable, labels.waiting, labels.paidOut], totalCols, regular, muted)
  for (const total of input.totals) line([total.payable, total.waiting, total.paidOut], totalCols, bold)

  if (input.months.length) {
    heading(labels.byMonth)
    const cols: [number, number, boolean][] = [
      [LEFT, 220, false],
      [LEFT + 220, 140, true],
      [LEFT + 360, RIGHT - LEFT - 360, true],
    ]
    line(['', labels.monthEarned, labels.monthPaid], cols, bold, muted)
    for (const month of input.months) {
      if (room(72)) line(['', labels.monthEarned, labels.monthPaid], cols, bold, muted)
      line([month.month, month.earned, month.paidOut], cols, regular)
    }
  }

  heading(labels.each)
  const cols: [number, number, boolean][] = [
    [LEFT, 70, false],
    [LEFT + 70, 150, false],
    [LEFT + 220, 110, false],
    [LEFT + 330, 80, true],
    [LEFT + 418, RIGHT - LEFT - 418, false],
  ]
  const head = () => line([labels.date, labels.shop, labels.share, labels.amount, labels.state], cols, bold, muted)
  head()
  if (!input.rows.length) line([labels.none], [[LEFT, RIGHT - LEFT, false]], regular, muted)
  for (const row of input.rows) {
    if (room(72)) head()
    line([row.date, row.shop, row.share, row.amount, row.state], cols, regular)
  }
  if (labels.cut) {
    room(72)
    line([labels.cut], [[LEFT, RIGHT - LEFT, false]], regular, muted)
  }

  const pages = pdf.getPages()
  pages.forEach((p, i) => {
    p.drawText(`azariabooks.com  |  ${i + 1} / ${pages.length}`, { x: LEFT, y: 32, size: 8, font: regular, color: muted })
  })
  return pdf.save()
}
