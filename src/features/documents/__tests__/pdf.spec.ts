import { inflateSync } from 'node:zlib'
import { PDFDocument } from 'pdf-lib'
import { describe, expect, it } from 'vitest'
import type { ShopDocument } from '@/features/documents/api'
import { paidByKey } from '@/features/documents/documentText'
import { buildDocumentPdf, paymentState, pdfMoney, pdfSafe, shopInitials, type DocumentPdfLabels } from '@/features/documents/pdf'

function pdfText(bytes: Uint8Array): string {
  const raw = Buffer.from(bytes)
  const parts = [raw.toString('latin1')]
  const startMark = Buffer.from('stream\n')
  const endMark = Buffer.from('\nendstream')
  let from = 0
  while (from < raw.length) {
    const start = raw.indexOf(startMark, from)
    if (start < 0) break
    const dataStart = start + startMark.length
    const end = raw.indexOf(endMark, dataStart)
    if (end < 0) break
    try {
      parts.push(inflateSync(raw.subarray(dataStart, end)).toString('latin1'))
    } catch {
      // A stream that is not compressed stays in the raw file.
    }
    from = end + endMark.length
  }
  return parts
    .join('\n')
    .replace(/<([0-9A-Fa-f\s]+)>/g, (_match, hex: string) => {
      const clean = hex.replace(/\s+/g, '')
      if (clean.length < 2 || clean.length % 2 !== 0) return _match
      let out = ''
      for (let i = 0; i < clean.length; i += 2) {
        const code = Number.parseInt(clean.slice(i, i + 2), 16)
        out += code >= 32 && code < 127 ? String.fromCharCode(code) : ''
      }
      return out
    })
}

const invoice: ShopDocument = {
  document_id: '11111111-1111-1111-1111-111111111111',
  kind: 'invoice',
  status: 'issued',
  display_number: 'INV-0001',
  transaction_id: '22222222-2222-2222-2222-222222222222',
  business_name: "Ama's Provision Shop",
  contact_name: 'Kofi',
  description: 'Rice and oil',
  total_minor: 15000,
  received_minor: 10000,
  outstanding_minor: 5000,
  currency_code: 'GHS',
  business_date: '2026-11-17',
}

const labels: DocumentPdfLabels = {
  title: 'Invoice',
  customer: 'Customer',
  saleAmount: 'Sale amount',
  moneyReceived: 'Money received',
  customerOwes: 'Customer owes',
  cancelled: 'Cancelled',
  total: 'GHS 150.00',
  received: 'GHS 100.00',
  outstanding: 'GHS 50.00',
  stamp: 'Part paid',
  date: 'Date',
  number: 'Number',
  details: 'What it is for',
  thanks: 'Thank you for your business!',
  madeWith: 'Made with azariabooks.com',
  paidInto: 'Paid into',
  amount: 'Amount',
}

describe('document pdf', () => {
  it('writes the currency code so the cedi sign is not required', () => {
    expect(pdfSafe('Déjà reçu')).toBe('Déjà reçu')
    expect(pdfMoney(15000, 'GHS', 2)).toBe('GHS 150.00')
    expect(pdfMoney(150000, 'GHS', 2)).toBe('GHS 1,500.00')
    expect(pdfMoney(123456789, 'XOF', 0)).toBe('XOF 123,456,789')
  })

  it('builds a one-page PDF that names the invoice', async () => {
    const bytes = await buildDocumentPdf(invoice, labels)
    expect(new TextDecoder('latin1').decode(bytes).startsWith('%PDF')).toBe(true)
    expect(pdfText(bytes)).toContain('INV-0001')
    expect(pdfText(bytes)).toContain('GHS 150.00')
    expect(pdfText(bytes)).toContain('Rice and oil')
    const loaded = await PDFDocument.load(bytes)
    expect(loaded.getPageCount()).toBe(1)
  })

  it('builds a cancelled receipt without a customer line', async () => {
    const bytes = await buildDocumentPdf(
      {
        ...invoice,
        kind: 'receipt',
        status: 'void',
        display_number: 'RCT-0004',
        contact_name: null,
        description: null,
        outstanding_minor: 0,
      },
      { ...labels, title: 'Receipt', outstanding: null, received: null, total: 'GHS 40.00', stamp: 'Cancelled' },
    )
    const text = pdfText(bytes)
    expect(text).toContain('RCT-0004')
    expect(text).toContain('Cancelled')
  })

  it('never stamps an invoice paid unless nothing is owed', () => {
    expect(paymentState({ status: 'issued', received_minor: 0, outstanding_minor: 15000 })).toBe('unpaid')
    expect(paymentState({ status: 'issued', received_minor: 10000, outstanding_minor: 5000 })).toBe('part')
    expect(paymentState({ status: 'issued', received_minor: 15000, outstanding_minor: 0 })).toBe('paid')
    expect(paymentState({ status: 'void', received_minor: 15000, outstanding_minor: 0 })).toBe('cancelled')
  })

  it('prints the real stamp and no claim of verification', async () => {
    const text = pdfText(await buildDocumentPdf(invoice, labels))
    expect(text).toContain('PART PAID')
    expect(text).not.toContain('PAID IN FULL')
    expect(text).not.toMatch(/VERIFIED|Official|Auth Ref/)
  })

  it('shows the shop phone, where the money went and azariabooks.com when known', async () => {
    const text = pdfText(
      await buildDocumentPdf({ ...invoice, business_phone: '+233 24 123 4567', paid_into: 'Mobile Money' }, labels),
    )
    expect(text).toContain('+233 24 123 4567')
    expect(text).toContain('Mobile Money')
    expect(text).toContain('azariabooks.com')
  })

  it('leaves out lines it has no data for', async () => {
    const text = pdfText(await buildDocumentPdf({ ...invoice, business_phone: null, paid_into: null }, labels))
    expect(text).not.toContain('PAID INTO')
  })

  it('makes a two-letter badge from the shop name', () => {
    expect(shopInitials('Sunrise Mini Mart')).toBe('SM')
    expect(shopInitials('Adom')).toBe('AD')
    expect(shopInitials("Ama's Provision Shop")).toBe('AP')
    expect(shopInitials('   ')).toBe('?')
  })
})

describe('item lines in the pdf', () => {
  const withLines = (n: number, name = (i: number) => `Item ${i}`): ShopDocument => ({
    ...invoice,
    description: null,
    lines: Array.from({ length: n }, (_, i) => ({ name: name(i + 1), quantity: 2, unit_price_minor: 25000, line_minor: 50000 })),
  })
  const lineLabels: DocumentPdfLabels = {
    ...labels,
    item: 'Item',
    qty: 'Qty',
    price: 'Price',
    continued: 'continued',
    money: (minor) => pdfMoney(minor, 'GHS', 2),
  }

  it('lists each item with how many, the price of one and the line amount', async () => {
    const bytes = await buildDocumentPdf(
      { ...invoice, description: 'Rice 5 kg, Sugar', lines: [
        { name: 'Rice 5 kg', quantity: 2, unit_price_minor: 25000, line_minor: 50000 },
        { name: 'Sugar', quantity: 1.5, unit_price_minor: 333, line_minor: 500 },
      ] },
      lineLabels,
    )
    const text = pdfText(bytes)
    for (const word of ['Item', 'Qty', 'Price', 'Rice 5 kg', 'GHS 250.00', 'GHS 500.00', 'Sugar', '1.5', 'GHS 3.33', 'GHS 5.00', 'Customer owes']) {
      expect(text).toContain(word)
    }
    expect(text).not.toContain('What it is for')
    expect((await PDFDocument.load(bytes)).getPageCount()).toBe(1)
  })

  it('wraps a long name and keeps three lines on one page', async () => {
    const long = (i: number) => `${'Very long item name '.repeat(4).trim()} ${i}`
    const bytes = await buildDocumentPdf(withLines(3, long), lineLabels)
    expect((await PDFDocument.load(bytes)).getPageCount()).toBe(1)
    expect(pdfText(bytes)).toContain('Very long item name')
  })

  it('carries 30 items onto a second page with the totals and the footer', async () => {
    const bytes = await buildDocumentPdf(withLines(30), lineLabels)
    const pdf = await PDFDocument.load(bytes)
    expect(pdf.getPageCount()).toBe(2)
    const text = pdfText(bytes)
    expect(text).toContain('Item 30')
    expect(text).toContain('continued')
    expect(text).toContain('Customer owes')
    expect(text.split('Thank you for your business!').length - 1).toBeGreaterThanOrEqual(2)
  })
})

describe('how it was paid', () => {
  it('says cash and cheque plainly and names any other account', () => {
    expect(paidByKey('Cash')).toEqual({ key: 'documents.paidByCash' })
    expect(paidByKey(' cheque ')).toEqual({ key: 'documents.paidByCheque' })
    expect(paidByKey('Mobile Money')).toEqual({ key: 'documents.paidThrough', name: 'Mobile Money' })
    expect(paidByKey('Cash, Mobile Money')).toEqual({ key: 'documents.paidThrough', name: 'Cash, Mobile Money' })
  })

  it('writes the whole line in the PDF', async () => {
    const text = pdfText(
      await buildDocumentPdf({ ...invoice, paid_into: 'Mobile Money' }, { ...labels, paidBy: 'Paid through Mobile Money' }),
    )
    expect(text).toContain('Paid through Mobile Money')
    expect(text).not.toContain('Paid into')
  })

  it('prints Pay to with the bank and Mobile Money under the stamp', async () => {
    const text = pdfText(
      await buildDocumentPdf(invoice, {
        ...labels,
        payTo: { title: 'Pay to', lines: ['Bank: GCB Bank, Accra Central', 'Account number: 1234 5678 9012', 'Mobile Money: 024 123 4567'] },
      }),
    )
    expect(text).toContain('Pay to')
    expect(text).toContain('Account number: 1234 5678 9012')
    expect(text).toContain('Mobile Money: 024 123 4567')
  })

  it('still prints Pay to after a long list of items', async () => {
    const many = Array.from({ length: 22 }, (_, i) => ({ name: `Item ${i + 1}`, quantity: 1, unit_price_minor: 100, line_minor: 100 }))
    const bytes = await buildDocumentPdf(
      { ...invoice, lines: many, total_minor: 2200, received_minor: 0, outstanding_minor: 2200 },
      { ...labels, payTo: { title: 'Pay to', lines: ['Bank: GCB Bank', 'Account name: Ama', 'Account number: 1234', 'Mobile Money: 024 123 4567'] } },
    )
    expect(pdfText(bytes)).toContain('Mobile Money: 024 123 4567')
  })

  it('prints the subtotal and the discount above the totals', async () => {
    const text = pdfText(
      await buildDocumentPdf(
        { ...invoice, discount: { subtotal_minor: 16500, discount_minor: 1500, percent: '10.00' } },
        { ...labels, discount: { subtotalLabel: 'Subtotal', subtotal: 'GHS 165.00', label: 'Discount (10%)', amount: 'GHS 15.00' } },
      ),
    )
    expect(text).toContain('Subtotal')
    expect(text).toContain('GHS 165.00')
    expect(text).toContain('Discount (10%)')
    expect(text).toContain('-GHS 15.00')
  })
})
