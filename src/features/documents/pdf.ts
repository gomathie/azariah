import { PDFDocument, StandardFonts, degrees, rgb, type PDFFont, type PDFPage, type RGB } from 'pdf-lib'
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
  thanks: string
  madeWith: string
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
 * The approved receipt design (2026-12-01): a paper card with a teal ribbon, the shop's badge and
 * name, the real payment stamp, date / number / paid into, the customer, what it is for, the amount
 * in a dark band, and a footer. Nothing on it is invented: lines with no data are left out.
 * Nothing on it is invented: lines with no data are left out.
 */
export async function buildDocumentPdf(paper: ShopDocument, labels: DocumentPdfLabels): Promise<Uint8Array> {
  const pdf = await PDFDocument.create()
  pdf.setTitle(pdfSafe(`${labels.title} ${paper.display_number}`))
  pdf.setProducer('Azaria')
  const page = pdf.addPage([595.28, 841.89])
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)

  // The shop's own colour and logo, when the database sent them (early feature `branding`).
  const own = /^#[0-9a-f]{6}$/.test(paper.branding?.colour ?? '') ? (paper.branding?.colour as string) : null
  const part = (from: number) => parseInt((own as string).slice(from, from + 2), 16) / 255
  const brand = own ? rgb(part(1), part(3), part(5)) : rgb(15 / 255, 118 / 255, 110 / 255)
  const brandDark = own ? rgb(part(1) * 0.8, part(3) * 0.8, part(5) * 0.8) : rgb(17 / 255, 94 / 255, 89 / 255)
  const logo = await embedLogo(pdf, paper.branding?.logo)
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

  // The paper card, as on screen: a light border, a teal ribbon on top, everything inside.
  const cardX = 68
  const cardW = 595.28 - cardX * 2
  const cardTop = 841.89 - 60
  const cardBottom = 70
  page.drawRectangle({ x: cardX, y: cardBottom, width: cardW, height: cardTop - cardBottom, color: white, borderColor: line, borderWidth: 1 })
  page.drawRectangle({ x: cardX, y: cardTop - 6, width: cardW, height: 6, color: brand })

  // Faint watermark: the document's own name. It claims nothing else.
  const watermark = pdfSafe(labels.title).toUpperCase()
  page.drawText(watermark, {
    x: 595.28 / 2 - bold.widthOfTextAtSize(watermark, 60) * 0.35,
    y: 841.89 / 2 - 120,
    size: 60,
    font: bold,
    color: rgb(241 / 255, 245 / 255, 249 / 255),
    rotate: degrees(35),
  })

  const left = cardX + 28
  const right = cardX + cardW - 28
  const width = right - left
  const text = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) =>
    page.drawText(pdfSafe(value), { x, y, size, font, color })
  const textRight = (value: string, x: number, y: number, size: number, font: PDFFont, color: RGB) => {
    const safe = pdfSafe(value)
    page.drawText(safe, { x: x - font.widthOfTextAtSize(safe, size), y, size, font, color })
  }
  const textCentre = (value: string, y: number, size: number, font: PDFFont, color: RGB) => {
    const safe = pdfSafe(value)
    page.drawText(safe, { x: 595.28 / 2 - font.widthOfTextAtSize(safe, size) / 2, y, size, font, color })
  }
  const rule = (y: number, thickness = 1, color = line) =>
    page.drawLine({ start: { x: left, y }, end: { x: right, y }, thickness, color })
  const dashed = (y: number) => {
    for (let x = left; x < right; x += 7) {
      page.drawLine({ start: { x, y }, end: { x: Math.min(x + 4, right), y }, thickness: 1, color: rgb(203 / 255, 213 / 255, 225 / 255) })
    }
  }

  let y = cardTop - 34

  // Header: the shop's badge and name (in teal); "Receipt · number" and the phone below;
  // on the right, the stamp from the real figures.
  if (logo) {
    const fit = Math.min(44 / logo.width, 44 / logo.height)
    const w = logo.width * fit
    const h = logo.height * fit
    page.drawImage(logo, { x: left + (44 - w) / 2, y: y - 44 + (44 - h) / 2, width: w, height: h })
  } else {
    roundedRect(page, left, y - 44, 44, 44, 10, brand)
    const initials = pdfSafe(shopInitials(paper.business_name)) || '?'
    page.drawText(initials, {
      x: left + 22 - bold.widthOfTextAtSize(initials, 16) / 2,
      y: y - 28,
      size: 16,
      font: bold,
      color: white,
    })
  }
  const stampText = pdfSafe(labels.stamp).toUpperCase()
  const stampWidth = Math.max(110, bold.widthOfTextAtSize(stampText, 10) + 28)
  const nameWidth = width - 58 - stampWidth - 12
  const nameLines = wrapToWidth(paper.business_name, bold, 17, nameWidth)
  let nameY = y - 12
  for (const nameLine of nameLines.slice(0, 2)) {
    text(nameLine, left + 58, nameY, 17, bold, brand)
    nameY -= 20
  }
  text(`${labels.title} · ${paper.display_number}`, left + 58, nameY + 2, 11, regular, ink)
  if (paper.business_phone) text(paper.business_phone, left + 58, nameY - 13, 10, regular, muted)

  page.drawRectangle({
    x: right - stampWidth,
    y: y - 38,
    width: stampWidth,
    height: 30,
    color: stampColours.fill,
    borderColor: stampColours.text,
    borderWidth: 1.5,
  })
  page.drawText(stampText, {
    x: right - stampWidth / 2 - bold.widthOfTextAtSize(stampText, 10) / 2,
    y: y - 27,
    size: 10,
    font: bold,
    color: stampColours.text,
  })

  y = Math.min(nameY - 30, y - 70)
  rule(y)

  // Date, number, customer and where the money went.
  const meta: [string, string][] = [
    [labels.date, labels.dateValue ?? paper.business_date],
    [labels.number, paper.display_number],
  ]
  if (paper.paid_into && labels.paidInto) meta.push([labels.paidInto, paper.paid_into])
  const column = width / meta.length
  y -= 24
  meta.forEach(([label, value], index) => {
    const x = left + index * column
    text(label.toUpperCase(), x, y, 8.5, bold, muted)
    text(value, x, y - 16, 11, bold, ink)
  })
  y -= 34
  if (paper.contact_name) {
    y -= 8
    text(labels.customer.toUpperCase(), left, y, 8.5, bold, muted)
    wrapToWidth(paper.contact_name, bold, 12, width).slice(0, 2).forEach((nameLine, index) => {
      text(nameLine, left, y - 16 - index * 15, 12, bold, ink)
    })
    y -= 34
  }

  // What it is for, in a light box, only when the shop wrote it down.
  if (paper.description) {
    const detailLines = wrapToWidth(paper.description, regular, 11.5, width - 32).slice(0, 8)
    const boxHeight = 34 + detailLines.length * 15
    y -= 10
    page.drawRectangle({ x: left, y: y - boxHeight, width, height: boxHeight, color: soft, borderColor: line, borderWidth: 1 })
    text(labels.details.toUpperCase(), left + 16, y - 18, 8.5, bold, muted)
    let lineY = y - 34
    for (const detailLine of detailLines) {
      text(detailLine, left + 16, lineY, 11.5, regular, ink)
      lineY -= 15
    }
    y -= boxHeight + 20
  } else {
    y -= 8
  }

  if (state === 'cancelled') {
    text(labels.cancelled, left, y, 12, bold, stampColours.text)
    y -= 22
  }

  // The amount, in a dark band.
  const bandHeight = 62
  page.drawRectangle({ x: left, y: y - bandHeight, width, height: bandHeight, color: brandDark })
  text((paper.kind === 'invoice' ? labels.saleAmount : labels.moneyReceived).toUpperCase(), left + 18, y - 22, 8.5, bold, rgb(153 / 255, 246 / 255, 228 / 255))
  text(labels.total, left + 18, y - 48, 21, bold, white)
  y -= bandHeight + 24

  // On an invoice, what came in and what is still owed.
  if (paper.kind === 'invoice') {
    if (labels.received) {
      text(labels.moneyReceived, left, y, 11.5, regular, muted)
      textRight(labels.received, right, y, 11.5, bold, ink)
      y -= 20
    }
    if (labels.outstanding && paper.outstanding_minor > 0) {
      rule(y + 6, 1.5, ink)
      y -= 14
      text(labels.customerOwes, left, y, 12.5, bold, ink)
      textRight(labels.outstanding, right, y, 16, bold, brandDark)
      y -= 20
    }
  }

  // Footer, at the bottom of the card.
  const footerY = cardBottom + 34
  dashed(footerY + 26)
  textCentre(labels.thanks, footerY, 10.5, bold, ink)
  if (!paper.branding?.hide_footer) textCentre(labels.madeWith, footerY - 14, 8.5, regular, muted)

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
