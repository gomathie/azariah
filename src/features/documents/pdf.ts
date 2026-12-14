import { PDFDocument, StandardFonts, rgb, type PDFFont, type PDFPage, type RGB } from 'pdf-lib'
import type { ShopDocument } from '@/features/documents/api'
import { paymentState, shopInitials } from './documentText'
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
  /** The whole line: "Paid by cash", "Paid through Mobile Money". Used instead of paidInto when given. */
  paidBy?: string
  thanks: string
  madeWith: string
  /** Column heads for item lines (ADR-018): "Item", "Qty", "Price". The amount column uses `amount`. */
  item?: string
  qty?: string
  price?: string
  /** "continued" on a second page of items. */
  continued?: string
  /** Writes a line's money the way the totals are written. */
  money?: (minor: number) => string
  /** "Pay to" and its lines (bank, Mobile Money) for an unpaid invoice; left out otherwise. */
  payTo?: { title: string; lines: string[] }
  /** "Subtotal" and "Discount (10%)" with their amounts written out, when the sale had a discount. */
  discount?: { subtotalLabel: string; subtotal: string; label: string; amount: string }
}

// Re-exported so existing imports keep working; they live in a file without pdf-lib.
export { paymentState, shopInitials } from './documentText'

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
 * The letterhead look (owner's pick, 2026-12-14): a band in the shop's colour with its logo and name,
 * who it is for, what it is for with the amount, the totals on the right, where the money went with
 * the real stamp, and a footer. The screen shows the phone-slip look with the same words in the same
 * order. Nothing on it is invented: lines with no data are left out.
 */
export async function buildDocumentPdf(paper: ShopDocument, labels: DocumentPdfLabels): Promise<Uint8Array> {
  const pdf = await PDFDocument.create()
  pdf.setTitle(pdfSafe(`${labels.title} ${paper.display_number}`))
  pdf.setProducer('Azaria')
  const pageW = 595.28
  const pageH = 841.89
  let page = pdf.addPage([pageW, pageH])
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)

  // The shop's own colour and logo, when the database sent them. Every colour offered stays readable with white text.
  const own = /^#[0-9a-f]{6}$/.test(paper.branding?.colour ?? '') ? (paper.branding?.colour as string) : null
  const part = (from: number) => parseInt((own as string).slice(from, from + 2), 16) / 255
  const brand = own ? rgb(part(1), part(3), part(5)) : rgb(15 / 255, 118 / 255, 110 / 255)
  const logo = await embedLogo(pdf, paper.branding?.logo)
  const ink = rgb(15 / 255, 23 / 255, 42 / 255)
  const muted = rgb(71 / 255, 85 / 255, 105 / 255)
  const line = rgb(226 / 255, 232 / 255, 240 / 255)
  const soft = rgb(248 / 255, 250 / 255, 252 / 255)
  const white = rgb(1, 1, 1)

  const state = paymentState(paper)
  const amber = { fill: rgb(254 / 255, 243 / 255, 199 / 255), text: rgb(146 / 255, 64 / 255, 14 / 255) }
  const stampColours = {
    paid: { fill: rgb(209 / 255, 250 / 255, 229 / 255), text: rgb(4 / 255, 120 / 255, 87 / 255) },
    part: amber,
    unpaid: amber,
    cancelled: { fill: rgb(255 / 255, 228 / 255, 230 / 255), text: rgb(159 / 255, 18 / 255, 57 / 255) },
  }[state]

  const left = 56
  const right = pageW - 56
  const width = right - left
  const text = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) =>
    page.drawText(pdfSafe(value), { x, y, size, font, color })
  const textRight = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) => {
    const safe = pdfSafe(value)
    page.drawText(safe, { x: x - font.widthOfTextAtSize(safe, size), y, size, font, color })
  }
  const rule = (y: number, from = left, to = right, thickness = 1, color = line) =>
    page.drawLine({ start: { x: from, y }, end: { x: to, y }, thickness, color })

  // The band: logo (or initials) on white, the shop's name and phone, and the kind of paper on the right.
  const bandH = 104
  page.drawRectangle({ x: 0, y: pageH - bandH, width: pageW, height: bandH, color: brand })
  const badge = 48
  const badgeY = pageH - bandH / 2 - badge / 2
  roundedRect(page, left, badgeY, badge, badge, 11, white)
  if (logo) {
    const fit = Math.min((badge - 8) / logo.width, (badge - 8) / logo.height)
    const w = logo.width * fit
    const h = logo.height * fit
    page.drawImage(logo, { x: left + (badge - w) / 2, y: badgeY + (badge - h) / 2, width: w, height: h })
  } else {
    const initials = pdfSafe(shopInitials(paper.business_name)) || '?'
    page.drawText(initials, { x: left + badge / 2 - bold.widthOfTextAtSize(initials, 17) / 2, y: badgeY + 17, size: 17, font: bold, color: brand })
  }
  const kind = pdfSafe(labels.title).toUpperCase()
  const kindWidth = bold.widthOfTextAtSize(kind, 13)
  const nameLines = wrapToWidth(paper.business_name, bold, 18, width - badge - 16 - kindWidth - 24).slice(0, 2)
  const nameBlock = nameLines.length * 21 + (paper.business_phone ? 15 : 0)
  let nameY = pageH - bandH / 2 + nameBlock / 2 - 15
  for (const nameLine of nameLines) {
    text(nameLine, left + badge + 16, nameY, 18, bold, white)
    nameY -= 21
  }
  if (paper.business_phone) text(paper.business_phone, left + badge + 16, nameY + 4, 10.5, regular, white)
  textRight(kind, right, pageH - bandH / 2 - 5, 13, bold, white)

  // Who it is for on the left; number and date on the right.
  let y = pageH - bandH - 44
  if (paper.contact_name) {
    text(labels.customer, left, y, 9.5, regular, muted)
    wrapToWidth(paper.contact_name, bold, 14, width / 2).slice(0, 2).forEach((nameLine, index) => {
      text(nameLine, left, y - 19 - index * 17, 14, bold, ink)
    })
  }
  textRight(paper.display_number, right, y, 9.5, regular, muted)
  textRight(labels.dateValue ?? paper.business_date, right, y - 19, 12, regular, ink)
  y -= paper.contact_name && wrapToWidth(paper.contact_name, bold, 14, width / 2).length > 1 ? 74 : 58

  const lines = paper.lines ?? []
  const footerTop = 64 + 26
  /** A new page with a slim band, for items that do not fit; the totals follow on it. */
  const nextPage = () => {
    page = pdf.addPage([pageW, pageH])
    page.drawRectangle({ x: 0, y: pageH - 40, width: pageW, height: 40, color: brand })
    text(paper.business_name.slice(0, 60), left, pageH - 25, 11, bold, white)
    textRight(`${kind} ${paper.display_number}${labels.continued ? ` (${labels.continued})` : ''}`, right, pageH - 25, 10, bold, white)
    y = pageH - 40 - 40
  }
  if (lines.length > 0) {
    const money = labels.money ?? ((minor: number) => String(minor))
    const qtyRight = right - 200
    const priceRight = right - 100
    const nameWidth = qtyRight - 60 - left
    const quantity = (value: number) => (Number.isInteger(value) ? String(value) : value.toFixed(2).replace(/0$/, ''))
    const head = () => {
      text(labels.item ?? labels.details, left, y, 9.5, bold, muted)
      textRight(labels.qty ?? '', qtyRight, y, 9.5, bold, muted)
      textRight(labels.price ?? '', priceRight, y, 9.5, bold, muted)
      textRight(labels.amount ?? labels.saleAmount, right, y, 9.5, bold, muted)
      y -= 9
      rule(y, left, right, 1, ink)
      y -= 22
    }
    head()
    for (const row of lines) {
      const nameLines = wrapToWidth(row.name, regular, 11.5, nameWidth).slice(0, 4)
      const rowH = nameLines.length * 15 + 8
      if (y - rowH < footerTop + 24) {
        nextPage()
        head()
      }
      textRight(quantity(Number(row.quantity)), qtyRight, y, 11.5, regular, ink)
      textRight(money(Number(row.unit_price_minor)), priceRight, y, 11.5, regular, ink)
      textRight(money(Number(row.line_minor)), right, y, 11.5, bold, ink)
      nameLines.forEach((nameLine, index) => text(nameLine, left, y - index * 15, 11.5, regular, ink))
      y -= nameLines.length * 15 - 6
      rule(y)
      y -= 17
    }
    y -= 8
  } else if (paper.description) {
    // What it is for, with the amount: one row under a dark rule, only when the shop wrote it down.
    text(labels.details, left, y, 9.5, bold, muted)
    textRight(labels.amount ?? labels.saleAmount, right, y, 9.5, bold, muted)
    y -= 9
    rule(y, left, right, 1, ink)
    const whatLines = wrapToWidth(paper.description, regular, 11.5, width - 150).slice(0, 8)
    y -= 22
    textRight(labels.discount?.subtotal ?? labels.total, right, y, 11.5, bold, ink)
    for (const whatLine of whatLines) {
      text(whatLine, left, y, 11.5, regular, ink)
      y -= 16
    }
    y -= 4
    rule(y)
    y -= 30
  } else {
    rule(y + 12)
    y -= 18
  }

  // Totals and the stamp stay together; when they would reach the footer they start a new page.
  if (y - 190 - (labels.discount ? 40 : 0) < footerTop) nextPage()

  // Totals, on the right; the last one in a light box that ends at the margin.
  const totalsLeft = right - 240
  const amountRight = right - 14
  const boxed = (label: string, amount: string) => {
    y -= 8
    roundedRect(page, totalsLeft - 14, y - 13, right - totalsLeft + 14, 34, 8, soft)
    text(label, totalsLeft, y, 12, bold, ink)
    textRight(amount, amountRight, y - 1, 15, bold, brand)
    y -= 34
  }
  if (labels.discount) {
    text(labels.discount.subtotalLabel, totalsLeft, y, 11, regular, muted)
    textRight(labels.discount.subtotal, amountRight, y, 11, regular, ink)
    y -= 20
    text(labels.discount.label, totalsLeft, y, 11, regular, muted)
    textRight(`-${labels.discount.amount}`, amountRight, y, 11, regular, ink)
    y -= 20
  }
  if (paper.kind === 'invoice') {
    text(labels.saleAmount, totalsLeft, y, 11, regular, muted)
    textRight(labels.total, amountRight, y, 11, regular, ink)
    y -= 20
    if (labels.received) {
      text(labels.moneyReceived, totalsLeft, y, 11, regular, muted)
      textRight(labels.received, amountRight, y, 11, regular, ink)
      y -= 20
    }
    if (labels.outstanding && paper.outstanding_minor > 0) boxed(labels.customerOwes, labels.outstanding)
  } else {
    boxed(labels.moneyReceived, labels.total)
  }
  y -= 22

  if (state === 'cancelled') {
    text(labels.cancelled, left, y, 12, bold, stampColours.text)
    y -= 26
  }

  // Where the money went, and the stamp from the real figures, in one light box.
  const stampText = pdfSafe(labels.stamp).toUpperCase()
  const stampW = bold.widthOfTextAtSize(stampText, 9.5) + 22
  const boxH = 40
  page.drawRectangle({ x: left, y: y - boxH, width, height: boxH, color: white, borderColor: line, borderWidth: 1 })
  if (paper.paid_into && labels.paidBy) {
    text(labels.paidBy, left + 14, y - 24, 10.5, bold, ink)
  } else if (paper.paid_into && labels.paidInto) {
    text(labels.paidInto, left + 14, y - 24, 10.5, regular, muted)
    text(paper.paid_into, left + 14 + regular.widthOfTextAtSize(pdfSafe(labels.paidInto), 10.5) + 6, y - 24, 10.5, bold, ink)
  }
  roundedRect(page, right - 14 - stampW, y - 30, stampW, 20, 10, stampColours.fill)
  page.drawText(stampText, { x: right - 14 - stampW + 11, y: y - 23.5, size: 9.5, font: bold, color: stampColours.text })
  y -= boxH + 26

  // Where to pay, under the stamp; it moves to a new page rather than run into the footer.
  if (labels.payTo?.lines.length) {
    const rows = labels.payTo.lines.flatMap((one) => wrapToWidth(pdfSafe(one), regular, 10.5, width))
    if (y - 22 - rows.length * 15 < footerTop) {
      nextPage()
      y -= 10
    }
    text(labels.payTo.title, left, y, 11, bold, ink)
    y -= 19
    for (const row of rows) {
      text(row, left, y, 10.5, regular, ink)
      y -= 15
    }
  }

  // Footer, at the bottom of every page.
  const footerY = 64
  for (const each of pdf.getPages()) {
    page = each
    rule(footerY + 26)
    text(labels.thanks, left, footerY + 6, 10.5, regular, muted)
    if (!paper.branding?.hide_footer) text(labels.madeWith, left, footerY - 9, 9, regular, muted)
  }

  return pdf.save()
}

/** The shop's logo as a picture the PDF can draw, or null when there is none or it cannot be read. */
async function embedLogo(pdf: PDFDocument, logo: string | null | undefined) {
  const match = /^data:image\/(png|jpeg);base64,([A-Za-z0-9+/=]+)$/.exec(logo ?? '')
  if (!match || !match[2]) return null
  try {
    const bytes = Uint8Array.from(atob(match[2]), (c) => c.charCodeAt(0))
    return match[1] === 'png' ? await pdf.embedPng(bytes) : await pdf.embedJpg(bytes)
  } catch {
    return null
  }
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
