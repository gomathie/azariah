import { describe, expect, it } from 'vitest'
import { blockedKey, changeRoute, mayOfferChange } from '@/features/daybook/changeEntry'

const today = '2026-12-18'
const now = new Date('2026-12-18T10:00:00Z')
const row = (over: Partial<Parameters<typeof mayOfferChange>[0]> = {}) => ({
  id: 't-1', kind: 'expense', status: 'posted', business_date: today, created_by: 'u-staff', contact_id: null, ...over,
})

describe('changeRoute', () => {
  it('opens the form of each kind with the entry to change', () => {
    expect(changeRoute(row())).toEqual({ name: 'add-expense', query: { change: 't-1' } })
    expect(changeRoute(row({ kind: 'stock_purchase' }))).toEqual({ name: 'add-expense', query: { change: 't-1' } })
    expect(changeRoute(row({ kind: 'collection', contact_id: 'c-1' }))).toEqual({ name: 'record-payment', params: { contactId: 'c-1' }, query: { change: 't-1' } })
    expect(changeRoute(row({ kind: 'transfer' }))).toEqual({ name: 'transfer', query: { change: 't-1' } })
    expect(changeRoute(row({ kind: 'owner_withdrawal' }))).toEqual({ name: 'owner-money', query: { change: 't-1' } })
    expect(changeRoute(row({ kind: 'sale' }))).toEqual({ name: 'add-sale', query: { change: 't-1' } })
  })
  it('offers nothing for loans, deposits and undo entries', () => {
    for (const kind of ['loan_received', 'loan_repayment', 'deposit_received', 'deposit_used', 'reversal', 'opening_balance']) {
      expect(changeRoute(row({ kind }))).toBeNull()
    }
  })
})

describe('mayOfferChange', () => {
  it('lets the owner and a manager change any posted entry', () => {
    expect(mayOfferChange(row({ created_by: 'someone', business_date: '2026-01-01' }), 'owner', 'u-owner', 'UTC', now)).toBe(true)
    expect(mayOfferChange(row({ created_by: 'someone' }), 'manager', 'u-m', 'UTC', now)).toBe(true)
  })
  it('lets staff change only their own entry of today', () => {
    expect(mayOfferChange(row(), 'staff', 'u-staff', 'UTC', now)).toBe(true)
    expect(mayOfferChange(row({ created_by: 'u-owner' }), 'staff', 'u-staff', 'UTC', now)).toBe(false)
    expect(mayOfferChange(row({ business_date: '2026-12-17' }), 'staff', 'u-staff', 'UTC', now)).toBe(false)
  })
  it('never offers an undone entry', () => {
    expect(mayOfferChange(row({ status: 'reversed' }), 'owner', 'u-owner', 'UTC', now)).toBe(false)
  })
  it('names why a form may not change the entry', () => {
    expect(blockedKey('not_allowed')).toBe('change.notYours')
    expect(blockedKey('reversed')).toBe('errors.AZ_ALREADY_REVERSED')
  })
})
