import { PDFDocument, StandardFonts, rgb, degrees } from 'pdf-lib'
import type { ShopDocument } from '@/features/documents/api'
import { toMajorString } from '@/utils/money'

export interface DocumentPdfLabels {
  title: string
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
  number: string
  details: string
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

/** WinAnsi, the font the PDF uses, has Latin letters and not every currency mark. */
export function pdfSafe(text: string): string {
  return [...text.normalize('NFKC').replace(/[\u202F\u00A0\u2007\u2009]/g, ' ').replace(/\u20B5/g, '')]
    .map((char) => (char.charCodeAt(0) <= 255 ? char : ''))
    .join('')
    .replace(/[ \t]{2,}/g, ' ')
    .trim()
}

/** Currency code plus the amount, so the PDF never depends on a symbol the font cannot draw. */
export function pdfMoney(minor: number, currency: string, minorUnit: number): string {
  return pdfSafe(`${currency} ${toMajorString(minor, minorUnit)}`)
}

function wrap(text: string, width: number): string[] {
  const words = pdfSafe(text).split(/\s+/).filter(Boolean)
  const lines: string[] = []
  let line = ''
  for (const word of words) {
    const next = line ? `${line} ${word}` : word
    if (next.length > width && line) {
      lines.push(line)
      line = word
    } else {
      line = next
    }
  }
  if (line) lines.push(line)
  return lines.length > 0 ? lines : ['']
}

export async function buildDocumentPdf(
  paper: ShopDocument,
  labels: DocumentPdfLabels,
  logoPng?: Uint8Array,
): Promise<Uint8Array> {
  const pdf = await PDFDocument.create()
  const page = pdf.addPage([595.28, 841.89])
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)
  const teal = rgb(15 / 255, 118 / 255, 110 / 255)
  const darkTeal = rgb(13 / 255, 78 / 255, 73 / 255)
  const lightBg = rgb(248 / 255, 250 / 255, 252 / 255)
  const borderLight = rgb(226 / 255, 232 / 255, 240 / 255)
  const ink = rgb(15 / 255, 23 / 255, 42 / 255)
  const muted = rgb(100 / 255, 116 / 255, 139 / 255)
  const greenSealBg = rgb(240 / 255, 253 / 255, 244 / 255)
  const greenSealText = rgb(22 / 255, 101 / 255, 52 / 255)
  const redSealBg = rgb(254 / 255, 242 / 255, 242 / 255)
  const redSealText = rgb(185 / 255, 28 / 255, 28 / 255)

  const { width, height } = page.getSize()
  const slipX = 68
  const slipWidth = width - slipX * 2 // 459.28 pt

  const state = paymentState(paper)
  const isVoid = state === 'cancelled'
  const isPaid = state === 'paid'

  // 1. Faint watermark: the document's own name (Receipt or Invoice). It claims nothing else.
  page.drawText(pdfSafe(labels.title).toUpperCase(), {
    x: 150,
    y: height / 2 - 60,
    size: 48,
    font: bold,
    color: rgb(241 / 255, 245 / 255, 249 / 255),
    rotate: degrees(35),
  })

  // 2. Receipt Container Card background
  page.drawRectangle({
    x: slipX,
    y: 80,
    width: slipWidth,
    height: height - 140,
    color: rgb(255 / 255, 255 / 255, 255 / 255),
    borderColor: borderLight,
    borderWidth: 1,
  })

  // 3. Top accent ribbon
  page.drawRectangle({
    x: slipX,
    y: height - 66,
    width: slipWidth,
    height: 6,
    color: teal,
  })

  let y = height - 100

  // 4. Logo & Brand Title
  if (logoPng && logoPng.byteLength > 0) {
    try {
      const logo = await pdf.embedPng(logoPng)
      page.drawImage(logo, { x: slipX + 24, y: y - 28, width: 40, height: 40 })
    } catch {
      // Fallback if png embedding fails
    }
  }

  const textX = logoPng && logoPng.byteLength > 0 ? slipX + 74 : slipX + 24
  page.drawText(pdfSafe(paper.business_name), {
    x: textX,
    y: y + 2,
    size: 16,
    font: bold,
    color: teal,
  })
  page.drawText(pdfSafe(`${labels.title} · ${paper.display_number}`), {
    x: textX,
    y: y - 16,
    size: 11,
    font: regular,
    color: ink,
  })

  // 5. Payment stamp (top right), from the real figures
  const stampWidth = 115
  const stampHeight = 28
  const stampX = slipX + slipWidth - stampWidth - 24
  const stampY = y - 16

  page.drawRectangle({
    x: stampX,
    y: stampY,
    width: stampWidth,
    height: stampHeight,
    color: isPaid ? greenSealBg : redSealBg,
    borderColor: isPaid ? greenSealText : redSealText,
    borderWidth: 1.5,
  })

  const stampText = pdfSafe(labels.stamp).toUpperCase()
  page.drawText(stampText, {
    x: stampX + Math.max(6, (stampWidth - bold.widthOfTextAtSize(stampText, 9.5)) / 2),
    y: stampY + 9,
    size: 9.5,
    font: bold,
    color: isPaid ? greenSealText : redSealText,
  })

  y -= 48

  // 6. Dividing line
  page.drawLine({
    start: { x: slipX + 24, y },
    end: { x: slipX + slipWidth - 24, y },
    thickness: 1,
    color: borderLight,
  })

  y -= 26

  // 7. Date and number
  page.drawText(pdfSafe(labels.date).toUpperCase(), { x: slipX + 24, y, size: 8, font: bold, color: muted })
  page.drawText(pdfSafe(labels.number).toUpperCase(), { x: slipX + 160, y, size: 8, font: bold, color: muted })

  y -= 14
  page.drawText(pdfSafe(paper.business_date), { x: slipX + 24, y, size: 10, font: bold, color: ink })
  page.drawText(pdfSafe(paper.display_number), { x: slipX + 160, y, size: 10, font: bold, color: ink })

  y -= 24

  // Customer Line (if available)
  if (paper.contact_name) {
    page.drawText(pdfSafe(labels.customer).toUpperCase(), { x: slipX + 24, y, size: 8, font: bold, color: muted })
    y -= 14
    page.drawText(pdfSafe(paper.contact_name), { x: slipX + 24, y, size: 11, font: bold, color: ink })
    y -= 22
  }

  // 8. What it is for, only when the shop wrote it down
  if (paper.description) {
    const descLines = wrap(paper.description, 60)
    const boxHeight = Math.max(50, descLines.length * 16 + 26)

    page.drawRectangle({
      x: slipX + 24,
      y: y - boxHeight,
      width: slipWidth - 48,
      height: boxHeight,
      color: lightBg,
      borderColor: borderLight,
      borderWidth: 1,
    })

    page.drawText(pdfSafe(labels.details).toUpperCase(), {
      x: slipX + 36,
      y: y - 16,
      size: 8,
      font: bold,
      color: muted,
    })

    let lineY = y - 32
    for (const line of descLines) {
      page.drawText(pdfSafe(line), { x: slipX + 36, y: lineY, size: 10.5, font: regular, color: ink })
      lineY -= 15
    }

    y = y - boxHeight - 24
  }

  // Void notice if cancelled
  if (isVoid) {
    page.drawText(pdfSafe(labels.cancelled), {
      x: slipX + 24,
      y,
      size: 13,
      font: bold,
      color: redSealText,
    })
    y -= 22
  }

  // 9. Total Highlight Banner (Teal Card)
  const totalBoxHeight = 56
  page.drawRectangle({
    x: slipX + 24,
    y: y - totalBoxHeight,
    width: slipWidth - 48,
    height: totalBoxHeight,
    color: darkTeal,
  })

  const headline = paper.kind === 'invoice' ? labels.saleAmount : labels.moneyReceived
  page.drawText(pdfSafe(headline).toUpperCase(), {
    x: slipX + 40,
    y: y - 20,
    size: 8.5,
    font: bold,
    color: rgb(153 / 255, 246 / 255, 228 / 255), // light teal
  })

  page.drawText(pdfSafe(labels.total), {
    x: slipX + 40,
    y: y - 44,
    size: 20,
    font: bold,
    color: rgb(255 / 255, 255 / 255, 255 / 255),
  })

  y = y - totalBoxHeight - 20

  // Optional Invoice Breakdowns
  if (paper.kind === 'invoice' && labels.received) {
    page.drawText(pdfSafe(`${labels.moneyReceived}: ${labels.received}`), {
      x: slipX + 28,
      y,
      size: 10.5,
      font: regular,
      color: ink,
    })
    y -= 16
  }

  if (labels.outstanding && paper.outstanding_minor > 0) {
    page.drawText(pdfSafe(`${labels.customerOwes}: ${labels.outstanding}`), {
      x: slipX + 28,
      y,
      size: 11,
      font: bold,
      color: darkTeal,
    })
    y -= 20
  }

  // 10. Perforated Receipt Cut / Dashed Line
  y = Math.min(y - 15, 175)

  const dashWidth = 4
  const dashGap = 3
  for (let x = slipX + 24; x < slipX + slipWidth - 24; x += dashWidth + dashGap) {
    page.drawLine({
      start: { x, y },
      end: { x: Math.min(x + dashWidth, slipX + slipWidth - 24), y },
      thickness: 1,
      color: rgb(203 / 255, 213 / 255, 225 / 255),
    })
  }

  y -= 22

  y -= 4

  // 12. Footer
  const thanks = pdfSafe(labels.thanks)
  page.drawText(thanks, {
    x: slipX + (slipWidth - bold.widthOfTextAtSize(thanks, 9.5)) / 2,
    y,
    size: 9.5,
    font: bold,
    color: ink,
  })

  y -= 12
  const madeWith = pdfSafe(labels.madeWith)
  page.drawText(madeWith, {
    x: slipX + (slipWidth - regular.widthOfTextAtSize(madeWith, 7.5)) / 2,
    y,
    size: 7.5,
    font: regular,
    color: muted,
  })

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
