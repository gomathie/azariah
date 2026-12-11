import { afterEach, describe, expect, it, vi } from 'vitest'
import { dismiss, plusPrompt, readDismissed } from '../plusPrompt'
import { perDayMinor, savingMinor } from '../pricing'

const DAY = 86_400_000
const now = Date.parse('2026-12-05T12:00:00Z')
const status = {
  payments_on: true,
  can_pay: true,
  has_plus: false,
  in_grace: false,
  trial_available: true,
  plus_until: null as string | null,
}
const ask = (over: Partial<typeof status> = {}, entryCount = 20, dismissedAt: number | null = null) =>
  plusPrompt({ status: { ...status, ...over }, entryCount, dismissedAt, now })
const inDays = (n: number) => new Date(now + n * DAY).toISOString()

describe('plusPrompt', () => {
  it('no_prompt_when_payments_off', () => {
    expect(ask({ payments_on: false })).toBe('none')
    expect(ask({ payments_on: false, in_grace: true })).toBe('none')
    expect(plusPrompt({ status: null, entryCount: 99, dismissedAt: null, now })).toBe('none')
  })

  it('no_prompt_for_staff', () => {
    expect(ask({ can_pay: false })).toBe('none')
    expect(ask({ can_pay: false, in_grace: true })).toBe('none')
  })

  it('dismissal_lasts_30_days', () => {
    expect(ask({}, 20, now - DAY)).toBe('none')
    expect(ask({}, 20, now - 29 * DAY)).toBe('none')
    expect(ask({}, 20, now - 31 * DAY)).toBe('trial')
  })

  it('prompt_after_trial_used', () => {
    expect(ask({ trial_available: false })).toBe('pay')
  })

  it('offers the trial only once the shop is really in use', () => {
    expect(ask({}, 4)).toBe('none')
    expect(ask({}, 5)).toBe('trial')
  })

  it('says nothing while Plus has more than a week left', () => {
    expect(ask({ has_plus: true, plus_until: inDays(8) })).toBe('none')
    expect(ask({ has_plus: true, plus_until: null })).toBe('none')
  })

  it('warns in the last week, and more strongly in the last two days', () => {
    expect(ask({ has_plus: true, plus_until: inDays(7) }, 0)).toBe('ending')
    expect(ask({ has_plus: true, plus_until: inDays(3) }, 0)).toBe('ending')
    expect(ask({ has_plus: true, plus_until: inDays(2) }, 0)).toBe('endingSoon')
    expect(ask({ has_plus: true, plus_until: inDays(1) }, 0)).toBe('endingSoon')
  })

  it('warns during grace', () => {
    expect(ask({ in_grace: true, has_plus: true, plus_until: inDays(-1) }, 0)).toBe('grace')
  })

  it('an ending or grace warning comes back after 3 days, not 30', () => {
    expect(ask({ in_grace: true }, 0, now - 2 * DAY)).toBe('none')
    expect(ask({ in_grace: true }, 0, now - 4 * DAY)).toBe('grace')
    expect(ask({ has_plus: true, plus_until: inDays(3) }, 0, now - 4 * DAY)).toBe('ending')
    expect(ask({ has_plus: true, plus_until: inDays(1) }, 0, now - 4 * DAY)).toBe('endingSoon')
  })
})

describe('dismissal storage', () => {
  afterEach(() => {
    vi.restoreAllMocks()
    localStorage.clear()
  })

  it('remembers per shop', () => {
    dismiss('shop-a', 1234)
    expect(readDismissed('shop-a')).toBe(1234)
    expect(readDismissed('shop-b')).toBeNull()
  })

  it('blocked storage means "never dismissed", with no crash', () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    expect(() => dismiss('shop-a')).not.toThrow()
    expect(readDismissed('shop-a')).toBeNull()
  })
})

describe('Plus prices', () => {
  const products = [
    { months: 1, amount_minor: 3000 },
    { months: 3, amount_minor: 8000 },
    { months: 12, amount_minor: 30000 },
  ]

  it('spreads a price over its days', () => {
    expect(perDayMinor(products[0]!)).toBe(100n)
    expect(perDayMinor(products[1]!)).toBe(89n)
    expect(perDayMinor(products[2]!)).toBe(83n)
  })

  it('shows what a longer period saves against paying monthly', () => {
    expect(savingMinor(products[0]!, products)).toBe(0n)
    expect(savingMinor(products[1]!, products)).toBe(1000n)
    expect(savingMinor(products[2]!, products)).toBe(6000n)
  })

  it('shows no saving without a one-month price, or when the longer period costs more', () => {
    expect(savingMinor(products[1]!, [products[1]!])).toBe(0n)
    expect(savingMinor({ months: 3, amount_minor: 9500 }, products)).toBe(0n)
  })
})
