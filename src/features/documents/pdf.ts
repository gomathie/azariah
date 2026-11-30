import { PDFDocument, StandardFonts, rgb, type PDFFont, type PDFPage, type RGB } from 'pdf-lib'
import type { ShopDocument } from '@/features/documents/api'
import { toMajorString } from '@/utils/money'

/** Words for the PDF, already translated, and the amounts already written out. */
export interface DocumentPdfLabels {
  title: string
  /** "Bill to" on an invoice, "Customer" on a receipt. */
  customer: string
  saleAmount: string
  moneyReceived: string
  customerOwes: string
  cancelled: string
  total: string
  received: string | null
  outstanding: string | null
  /** The stamp, from the real figures: see paymentState. */
  stamp: string
  date: string
  /** The date as people read it, e.g. "1 Dec 2026". */
  dateValue?: string
  number: string
  details: string
  amount?: string
  paidInto?: string
  thanks: string
  madeWith: string
}

/**
 * What the stamp says. It comes from the document's own figures, never assumed:
 * an invoice the customer has not paid must not say "paid".
 */
export function paymentState(paper: Pick<ShopDocument, 'status' | 'received_minor' | 'outstanding_minor'>) {
  if (paper.status === 'void') return 'cancelled' as const
  if (paper.outstanding_minor <= 0) return 'paid' as const
  if (paper.received_minor > 0) return 'part' as const
  return 'unpaid' as const
}

/** Two letters for the shop's badge: "Sunrise Mini Mart" → "SM", "Adom" → "AD". */
export function shopInitials(name: string): string {
  const words = name
    .normalize('NFKC')
    .split(/\s+/)
    .map((word) => word.replace(/[^\p{L}\p{N}]/gu, ''))
    .filter(Boolean)
  const first = words[0]
  if (!first) return '?'
  const second = words[1]
  const letters = second ? [[...first][0], [...second][0]] : [...first].slice(0, 2)
  return letters.join('').toUpperCase()
}

/** WinAnsi, the font the PDF uses, has Latin letters and not every currency mark. */
export function pdfSafe(text: string): string {
  return [...text.normalize('NFKC').replace(/[    ]/g, ' ').replace(/₵/g, '')]
    .map((char) => (char.charCodeAt(0) <= 255 ? char : ''))
    .join('')
    .replace(/[ \t]{2,}/g, ' ')
    .trim()
}

/** Currency code plus the amount, so the PDF never depends on a symbol the font cannot draw. */
export function pdfMoney(minor: number, currency: string, minorUnit: number): string {
  // Thousands separated with commas, as on the screen: "GHS 1,500.00".
  const [whole = '0', fraction] = toMajorString(minor, minorUnit).split('.')
  const grouped = whole.replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return pdfSafe(`${currency} ${fraction === undefined ? grouped : `${grouped}.${fraction}`}`)
}

/** Breaks text into lines that fit `maxWidth` points in the given font and size. */
function wrapToWidth(text: string, font: PDFFont, size: number, maxWidth: number): string[] {
  const words = pdfSafe(text).split(/\s+/).filter(Boolean)
  const lines: string[] = []
  let line = ''
  for (const word of words) {
    const next = line ? `${line} ${word}` : word
    if (line && font.widthOfTextAtSize(next, size) > maxWidth) {
      lines.push(line)
      line = word
    } else {
      line = next
    }
  }
  if (line) lines.push(line)
  return lines.length > 0 ? lines : ['']
}

/** A rounded rectangle whose bottom-left corner is at x, y (pdf-lib's usual origin). */
function roundedRect(page: PDFPage, x: number, y: number, w: number, h: number, r: number, fill: RGB, border?: RGB) {
  // An SVG path is drawn downwards from its own origin, so that origin is the rectangle's top-left.
  const path =
    `M ${r} 0 H ${w - r} Q ${w} 0 ${w} ${r} V ${h - r} Q ${w} ${h} ${w - r} ${h} ` +
    `H ${r} Q 0 ${h} 0 ${h - r} V ${r} Q 0 0 ${r} 0 Z`
  page.drawSvgPath(path, { x, y: y + h, color: fill, borderColor: border, borderWidth: border ? 1 : 0 })
}

/**
 * Design A ("Clean"), chosen by the owner on 2026-12-01: shop badge and name, the real payment
 * stamp, number / date / customer / paid into, what it is for, the totals, and a footer.
 * Nothing on it is invented: lines with no data are left out.
 */
export async function buildDocumentPdf(paper: ShopDocument, labels: DocumentPdfLabels): Promise<Uint8Array> {
  const pdf = await PDFDocument.create()
  pdf.setTitle(pdfSafe(`${labels.title} ${paper.display_number}`))
  pdf.setProducer('Azaria')
  const page = pdf.addPage([595.28, 841.89])
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)

  const brand = rgb(15 / 255, 118 / 255, 110 / 255)
  const brandDark = rgb(17 / 255, 94 / 255, 89 / 255)
  const ink = rgb(15 / 255, 23 / 255, 42 / 255)
  const muted = rgb(71 / 255, 85 / 255, 105 / 255)
  const line = rgb(226 / 255, 232 / 255, 240 / 255)
  const soft = rgb(248 / 255, 250 / 255, 252 / 255)
  const white = rgb(1, 1, 1)

  const state = paymentState(paper)
  const amber = {
    fill: rgb(255 / 255, 251 / 255, 235 / 255),
    border: rgb(252 / 255, 211 / 255, 77 / 255),
    text: rgb(146 / 255, 64 / 255, 14 / 255),
  }
  const stampColours = {
    paid: {
      fill: rgb(236 / 255, 253 / 255, 245 / 255),
      border: rgb(167 / 255, 243 / 255, 208 / 255),
      text: rgb(4 / 255, 120 / 255, 87 / 255),
    },
    part: amber,
    unpaid: amber,
    cancelled: {
      fill: rgb(255 / 255, 241 / 255, 242 / 255),
      border: rgb(254 / 255, 205 / 255, 211 / 255),
      text: rgb(159 / 255, 18 / 255, 57 / 255),
    },
  }[state]

  const left = 56
  const right = 595.28 - 56
  const width = right - left
  const text = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) =>
    page.drawText(pdfSafe(value), { x, y, size, font, color })
  const textRight = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) => {
    const safe = pdfSafe(value)
    page.drawText(safe, { x: x - font.widthOfTextAtSize(safe, size), y, size, font, color })
  }
  const rule = (y: number, thickness = 1, color = line) =>
    page.drawLine({ start: { x: left, y }, end: { x: right, y }, thickness, color })

  let y = 841.89 - 56

  // Header: the shop's badge, name and phone; on the right, what this is and its stamp.
  roundedRect(page, left, y - 48, 48, 48, 12, brand)
  const initials = pdfSafe(shopInitials(paper.business_name)) || '?'
  page.drawText(initials, {
    x: left + 24 - bold.widthOfTextAtSize(initials, 17) / 2,
    y: y - 30,
    size: 17,
    font: bold,
    color: white,
  })
  const nameLines = wrapToWidth(paper.business_name, bold, 17, 250)
  let nameY = y - 16
  for (const nameLine of nameLines.slice(0, 2)) {
    text(nameLine, left + 62, nameY, 17, bold, ink)
    nameY -= 20
  }
  if (paper.business_phone) text(paper.business_phone, left + 62, nameY + 2, 11, regular, muted)

  textRight(labels.title, right, y - 22, 26, bold, ink)
  const stampText = pdfSafe(labels.stamp)
  const stampWidth = bold.widthOfTextAtSize(stampText, 10) + 22
  roundedRect(page, right - stampWidth, y - 52, stampWidth, 20, 10, stampColours.fill, stampColours.border)
  text(stampText, right - stampWidth + 11, y - 45, 10, bold, stampColours.text)

  y -= 84

  // Customer, number, date and where the money went, in one row.
  rule(y)
  const meta: [string, string][] = []
  if (paper.contact_name) meta.push([labels.customer, paper.contact_name])
  meta.push([labels.number, paper.display_number])
  meta.push([labels.date, labels.dateValue ?? paper.business_date])
  if (paper.paid_into && labels.paidInto) meta.push([labels.paidInto, paper.paid_into])
  const column = width / meta.length
  meta.forEach(([label, value], index) => {
    const x = left + index * column
    text(label.toUpperCase(), x, y - 22, 8.5, bold, muted)
    wrapToWidth(value, bold, 11.5, column - 12)
      .slice(0, 2)
      .forEach((valueLine, lineIndex) => text(valueLine, x, y - 38 - lineIndex * 14, 11.5, bold, ink))
  })
  y -= 68
  rule(y)

  y -= 34

  // What it is for, with the amount, as one row of a simple table.
  text((paper.description ? labels.details : labels.title).toUpperCase(), left, y, 8.5, bold, muted)
  textRight((labels.amount ?? labels.saleAmount).toUpperCase(), right, y, 8.5, bold, muted)
  y -= 10
  rule(y)
  y -= 22
  textRight(labels.total, right, y, 12, bold, ink)
  const detailLines = paper.description ? wrapToWidth(paper.description, regular, 12, width - 140) : ['']
  for (const detailLine of detailLines.slice(0, 8)) {
    text(detailLine, left, y, 12, regular, ink)
    y -= 17
  }

  y -= 18

  // Totals, on the right.
  const totalsLeft = right - 250
  if (paper.kind === 'invoice') {
    text(labels.saleAmount, totalsLeft, y, 12, regular, muted)
    textRight(labels.total, right, y, 12, bold, ink)
    y -= 22
    if (labels.received) {
      text(labels.moneyReceived, totalsLeft, y, 12, regular, muted)
      textRight(labels.received, right, y, 12, bold, ink)
      y -= 16
    }
    if (labels.outstanding && paper.outstanding_minor > 0) {
      page.drawLine({ start: { x: totalsLeft, y }, end: { x: right, y }, thickness: 2, color: ink })
      y -= 26
      text(labels.customerOwes, totalsLeft, y, 13, bold, ink)
      textRight(labels.outstanding, right, y, 20, bold, brandDark)
      y -= 20
    }
  } else {
    page.drawLine({ start: { x: totalsLeft, y }, end: { x: right, y }, thickness: 2, color: ink })
    y -= 26
    text(labels.moneyReceived, totalsLeft, y, 13, bold, ink)
    textRight(labels.total, right, y, 20, bold, brandDark)
    y -= 20
  }

  if (state === 'cancelled') {
    y -= 24
    roundedRect(page, left, y - 10, width, 32, 8, soft)
    text(labels.cancelled, left + 14, y + 1, 12, bold, stampColours.text)
  }

  // Footer.
  const footerY = 56
  rule(footerY + 22)
  text(labels.thanks, left, footerY, 11, bold, ink)
  textRight(labels.madeWith, right, footerY, 9.5, regular, muted)

  return pdf.save()
}

export function downloadPdf(bytes: Uint8Array, filename: string) {
  const blob = new Blob([bytes.slice()], { type: 'application/pdf' })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  link.click()
  URL.revokeObjectURL(url)
}
