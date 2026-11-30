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

  // 1. Watermark diagonally across center
  page.drawText('AZARIA VERIFIED RECEIPT', {
    x: 80,
    y: height / 2 - 40,
    size: 28,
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
  page.drawText(pdfSafe(paper.business_name) || 'Azaria Store', {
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

  // 5. Official Verification Stamp (Top Right)
  const isVoid = paper.status === 'void'
  const stampWidth = 115
  const stampHeight = 28
  const stampX = slipX + slipWidth - stampWidth - 24
  const stampY = y - 16

  page.drawRectangle({
    x: stampX,
    y: stampY,
    width: stampWidth,
    height: stampHeight,
    color: isVoid ? redSealBg : greenSealBg,
    borderColor: isVoid ? redSealText : greenSealText,
    borderWidth: 1.5,
  })

  page.drawText(isVoid ? 'VOID / CANCELLED' : 'PAID IN FULL', {
    x: stampX + (isVoid ? 10 : 18),
    y: stampY + 9,
    size: 9.5,
    font: bold,
    color: isVoid ? redSealText : greenSealText,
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

  // 7. Metadata Section: Date, Customer, Reference
  page.drawText('ISSUE DATE', { x: slipX + 24, y, size: 8, font: bold, color: muted })
  page.drawText('DOCUMENT NO.', { x: slipX + 160, y, size: 8, font: bold, color: muted })
  page.drawText('PAYMENT METHOD', { x: slipX + 310, y, size: 8, font: bold, color: muted })

  y -= 14
  page.drawText(pdfSafe(paper.business_date), { x: slipX + 24, y, size: 10, font: bold, color: ink })
  page.drawText(pdfSafe(paper.display_number), { x: slipX + 160, y, size: 10, font: bold, color: ink })
  page.drawText('Cash / Mobile Money', { x: slipX + 310, y, size: 10, font: bold, color: ink })

  y -= 24

  // Customer Line (if available)
  if (paper.contact_name) {
    page.drawText(pdfSafe(labels.customer).toUpperCase(), { x: slipX + 24, y, size: 8, font: bold, color: muted })
    y -= 14
    page.drawText(pdfSafe(paper.contact_name), { x: slipX + 24, y, size: 11, font: bold, color: ink })
    y -= 22
  }

  // 8. Description / Items Card Box
  const descLines = paper.description ? wrap(paper.description, 60) : ['General Merchandise / Services']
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

  page.drawText('DESCRIPTION / PARTICULARS', {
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

  // 11. Simulated Barcode Bars
  const barcodeX = slipX + (slipWidth - 140) / 2
  const barcodeY = y - 18
  const barPattern = [2, 1, 3, 1, 2, 1, 1, 3, 2, 1, 2, 3, 1, 1, 2, 3, 1, 2, 1, 3, 2, 1, 1, 2]
  let currentBx = barcodeX
  for (const bWidth of barPattern) {
    page.drawRectangle({
      x: currentBx,
      y: barcodeY,
      width: bWidth,
      height: 18,
      color: ink,
    })
    currentBx += bWidth + 2.5
  }

  y = barcodeY - 14

  // 12. Bottom Receipt Footer Notes
  page.drawText('Thank you for your business!', {
    x: slipX + slipWidth / 2 - 65,
    y,
    size: 9.5,
    font: bold,
    color: ink,
  })

  y -= 12
  page.drawText('Official Digital Receipt · Generated via Azaria Bookkeeping', {
    x: slipX + slipWidth / 2 - 110,
    y,
    size: 7.5,
    font: regular,
    color: muted,
  })

  y -= 10
  page.drawText(`Auth Ref: ${paper.transaction_id.slice(0, 20)}`, {
    x: slipX + slipWidth / 2 - 60,
    y,
    size: 7,
    font: regular,
    color: rgb(148 / 255, 163 / 255, 184 / 255),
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
