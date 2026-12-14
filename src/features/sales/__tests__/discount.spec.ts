import { describe, expect, it } from 'vitest'
import { discountForSale, discountMinor, discountProblem, percentHundredths, percentOff } from '@/features/sales/discount'

const amount = (minor: bigint | null) => ({ kind: 'amount' as const, amountMinor: minor, percentText: '' })
const percent = (text: string) => ({ kind: 'percent' as const, amountMinor: null, percentText: text })

describe('one discount on a sale', () => {
  it('reads a percent from 0.01 to 99.99 with two decimals at most', () => {
    expect(percentHundredths('10')).toBe(1000)
    expect(percentHundredths('7.5')).toBe(750)
    expect(percentHundredths('7,5')).toBe(750)
    expect(percentHundredths('0.01')).toBe(1)
    expect(percentHundredths('99.99')).toBe(9999)
    expect(percentHundredths('0')).toBeNull()
    expect(percentHundredths('100')).toBeNull()
    expect(percentHundredths('10.005')).toBeNull()
    expect(percentHundredths('ten')).toBeNull()
  })

  it('rounds half away from zero, as the database does', () => {
    // 7.5% of 333 is 24.975 → 25; 10% of 45 is 4.5 → 5; 33.33% of 1000 is 333.3 → 333.
    expect(percentOff(333n, 750)).toBe(25n)
    expect(percentOff(45n, 1000)).toBe(5n)
    expect(percentOff(1000n, 3333)).toBe(333n)
  })

  it('works out the money off either way', () => {
    expect(discountMinor(50000n, amount(5000n))).toBe(5000n)
    expect(discountMinor(10000n, percent('10'))).toBe(1000n)
    expect(discountMinor(null, percent('10'))).toBeNull()
    expect(discountMinor(10000n, null)).toBeNull()
  })

  it('refuses nothing off, too much off, and a bad percent', () => {
    expect(discountProblem(10000n, null)).toBeNull()
    expect(discountProblem(10000n, amount(null))).toBe('sale.discount.invalid')
    expect(discountProblem(10000n, amount(10000n))).toBe('sale.discount.tooBig')
    expect(discountProblem(10000n, percent('120'))).toBe('sale.discount.percentInvalid')
    expect(discountProblem(1n, percent('10'))).toBe('sale.discount.invalid')
    expect(discountProblem(10000n, amount(500n))).toBeNull()
  })

  it('sends the money off and the percent when typed as one', () => {
    expect(discountForSale(10000n, percent('10'))).toEqual({ minor: 1000n, percent: 10 })
    expect(discountForSale(10000n, amount(700n))).toEqual({ minor: 700n, percent: null })
    expect(discountForSale(10000n, null)).toBeNull()
  })
})
