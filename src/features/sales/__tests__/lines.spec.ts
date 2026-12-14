import { describe, expect, it } from 'vitest'
import { lineIsComplete, lineMinor, linesTotal } from '@/features/sales/lines'

describe('line maths', () => {
  it('multiplies how many by the price of one', () => {
    expect(lineMinor(2, 25000n)).toBe(50000n)
    expect(lineMinor(1, 23000n)).toBe(23000n)
  })

  it('rounds half a pesewa up, the same as the database', () => {
    expect(lineMinor(1.5, 333n)).toBe(500n)
    expect(lineMinor(0.01, 1n)).toBe(0n)
    expect(lineMinor(0.5, 1n)).toBe(1n)
    expect(lineMinor(2.25, 199n)).toBe(448n)
  })

  it('adds the lines up', () => {
    expect(
      linesTotal([
        { quantity: 2, unitPriceMinor: 25000n },
        { quantity: 1, unitPriceMinor: 23000n },
      ]),
    ).toBe(73000n)
    expect(linesTotal([])).toBe(0n)
  })

  it('knows a line the database will refuse', () => {
    expect(lineIsComplete({ name: 'Rice', quantity: 2, unitPriceMinor: 100n })).toBe(true)
    expect(lineIsComplete({ name: '  ', quantity: 2, unitPriceMinor: 100n })).toBe(false)
    expect(lineIsComplete({ name: 'Rice', quantity: 0, unitPriceMinor: 100n })).toBe(false)
    expect(lineIsComplete({ name: 'Rice', quantity: 1.005, unitPriceMinor: 100n })).toBe(false)
    expect(lineIsComplete({ name: 'Rice', quantity: 1, unitPriceMinor: 0n })).toBe(false)
    expect(lineIsComplete({ name: 'a'.repeat(81), quantity: 1, unitPriceMinor: 1n })).toBe(false)
  })
})
