import { describe, expect, it } from 'vitest'
import { PDFDocument } from 'pdf-lib'
import { qrMatrix, qrPath, QR_QUIET } from '../qr'
import { buildStatementPdf, earningState, statementMoney, type StatementLabels } from '../statementPdf'
import type { Earning } from '../api'

describe('qr code of a join link', () => {
  const matrix = qrMatrix('https://azariabooks.com/join/KOFI7')

  it('is square and has the three corner markers every scanner looks for', () => {
    const n = matrix.length
    expect(n).toBeGreaterThanOrEqual(21)
    expect(matrix.every((row) => row.length === n)).toBe(true)
    // A finder marker: a dark 7×7 ring with a dark 3×3 centre.
    for (const [r, c] of [[0, 0], [0, n - 7], [n - 7, 0]] as const) {
      expect(matrix[r]!.slice(c, c + 7).every(Boolean)).toBe(true)
      expect(matrix[r + 1]![c + 1]).toBe(false)
      expect(matrix[r + 3]![c + 3]).toBe(true)
    }
  })

  it('differs for another code and draws one square per dark cell, inside the white border', () => {
    expect(qrPath(matrix)).not.toBe(qrPath(qrMatrix('https://azariabooks.com/join/AMA22')))
    const dark = matrix.flat().filter(Boolean).length
    const path = qrPath(matrix)
    expect(path.match(/M/g)?.length).toBe(dark)
    expect(path.startsWith(`M${QR_QUIET} ${QR_QUIET}`)).toBe(true)
  })
})

const labels: StatementLabels = {
  title: 'Account manager statement', subtitle: 'Code KOFI7', rate: 'You earn 5%', payable: 'Ready to pay', waiting: 'Waiting',
  paidOut: 'Paid to you', byMonth: 'Month by month', monthEarned: 'Earned', monthPaid: 'Paid to you', each: 'Each earning',
  date: 'Date', shop: 'Shop', share: 'Share', amount: 'Amount', state: 'State', none: 'Nothing earned yet.', cut: null,
}

describe('statement', () => {
  it('writes amounts with the currency code and plain digits', () => {
    expect(statementMoney(150000, 'GHS')).toBe('GHS 1,500.00')
    expect(statementMoney(0, 'GHS')).toBe('GHS 0.00')
  })

  it('says how an earning stands', () => {
    const base = { status: 'owed', payable_at: '2026-12-20T00:00:00Z' } as Earning
    const now = new Date('2026-12-05T00:00:00Z')
    expect(earningState(base, now)).toBe('waiting')
    expect(earningState({ ...base, payable_at: '2026-12-01T00:00:00Z' }, now)).toBe('payable')
    expect(earningState({ ...base, status: 'paid_out' }, now)).toBe('paid')
    expect(earningState({ ...base, status: 'cancelled' }, now)).toBe('cancelled')
  })

  it('makes a PDF with nothing earned, and adds pages for a long list', async () => {
    const empty = await PDFDocument.load(await buildStatementPdf({ labels, totals: [], months: [], rows: [] }))
    expect(empty.getPageCount()).toBe(1)
    const rows = Array.from({ length: 120 }, (_, i) => ({ date: '5 Dec 2026', shop: `Sotɔɔ ${i} ₵`, share: '5% of GHS 30.00', amount: 'GHS 1.50', state: 'Waiting' }))
    const long = await PDFDocument.load(
      await buildStatementPdf({
        labels,
        totals: [{ currency: 'GHS', payable: 'GHS 3.00', waiting: 'GHS 1.50', paidOut: 'GHS 0.00' }],
        months: [{ month: 'December 2026', earned: 'GHS 4.50', paidOut: 'GHS 0.00' }],
        rows,
      }),
    )
    expect(long.getPageCount()).toBeGreaterThan(2)
  })
})
