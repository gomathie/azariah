import { describe, expect, it } from 'vitest'
import type { PayTo } from '@/features/documents/api'
import { payToLines, showsPayTo } from '@/features/documents/documentText'

const full: PayTo = {
  bank_name: 'GCB Bank',
  account_name: 'Wilford Visuals',
  account_number: '1234 5678 9012',
  bank_branch: 'Accra Central',
  momo_number: '024 123 4567',
  momo_name: 'Wilford M.',
}
const t = (key: string) => ({
  'documents.payBank': 'Bank',
  'documents.payAccountName': 'Account name',
  'documents.payAccountNumber': 'Account number',
  'documents.payMomo': 'Mobile Money',
})[key] ?? key

const unpaid = { kind: 'invoice' as const, status: 'issued' as const, outstanding_minor: 270000, pay_to: full }

describe('Pay to on an invoice', () => {
  it('writes the bank with its branch, the account, and Mobile Money with its name', () => {
    expect(payToLines(full, t)).toEqual([
      'Bank: GCB Bank, Accra Central',
      'Account name: Wilford Visuals',
      'Account number: 1234 5678 9012',
      'Mobile Money: 024 123 4567 (Wilford M.)',
    ])
  })

  it('leaves out what the shop did not fill in', () => {
    const momoOnly = { ...full, bank_name: null, account_name: null, account_number: null, bank_branch: null, momo_name: null }
    expect(payToLines(momoOnly, t)).toEqual(['Mobile Money: 024 123 4567'])
  })

  it('shows only on an invoice with money still owed', () => {
    expect(showsPayTo(unpaid)).toBe(true)
    expect(showsPayTo({ ...unpaid, kind: 'receipt' })).toBe(false)
    expect(showsPayTo({ ...unpaid, outstanding_minor: 0 })).toBe(false)
    expect(showsPayTo({ ...unpaid, status: 'void' })).toBe(false)
    expect(showsPayTo({ ...unpaid, pay_to: null })).toBe(false)
  })
})
