import { describe, expect, it } from 'vitest'
import { addOtherLine, addStockLine, countOf, stepLine } from '@/features/sales/easyLines'
import { linesTotal, MAX_LINES, type SaleLine } from '@/features/sales/lines'

const rice = { id: 'rice', name: 'Rice 5 kg' }

describe('easy-mode lines', () => {
  it('adds a stock item at its price, then one more on the next tap', () => {
    let lines = addStockLine([], rice, 25000n, 3)
    expect(lines).toEqual([{ name: 'Rice 5 kg', quantity: 1, unitPriceMinor: 25000n, stockItemId: 'rice' }])
    lines = addStockLine(lines, rice, 25000n, 3)
    expect(countOf(lines, 'rice')).toBe(2)
    expect(linesTotal(lines)).toBe(50000n)
  })

  it('stops at what is on the shelf, and adds nothing when none is left or there is no price', () => {
    let lines = addStockLine([], rice, 25000n, 1)
    lines = addStockLine(lines, rice, 25000n, 1)
    expect(countOf(lines, 'rice')).toBe(1)
    expect(addStockLine([], rice, 25000n, 0)).toEqual([])
    expect(addStockLine([], rice, 0n, 5)).toEqual([])
  })

  it('takes one off with −, and removes the line at none', () => {
    let lines = addStockLine(addStockLine([], rice, 25000n, 5), rice, 25000n, 5)
    lines = stepLine(lines, 0, -1)
    expect(countOf(lines, 'rice')).toBe(1)
    expect(stepLine(lines, 0, -1)).toEqual([])
  })

  it('adds an other item with a name and a price, and refuses one without', () => {
    const lines = addOtherLine([], '  Delivery  ', 1500n)
    expect(lines).toEqual([{ name: 'Delivery', quantity: 1, unitPriceMinor: 1500n }])
    expect(addOtherLine([], '   ', 1500n)).toEqual([])
    expect(addOtherLine([], 'Delivery', 0n)).toEqual([])
  })

  it('steps a count typed on the full form to whole pieces', () => {
    const typed: SaleLine[] = [{ name: 'Tomatoes', quantity: 1.5, unitPriceMinor: 1000n }]
    expect(stepLine(typed, 0, 1)[0]?.quantity).toBe(2)
    expect(stepLine(typed, 0, -1)[0]?.quantity).toBe(1)
  })

  it('keeps to fifty lines', () => {
    const full: SaleLine[] = Array.from({ length: MAX_LINES }, (_, i) => ({ name: `Item ${i}`, quantity: 1, unitPriceMinor: 100n }))
    expect(addOtherLine(full, 'One more', 100n)).toHaveLength(MAX_LINES)
    expect(addStockLine(full, rice, 100n, 5)).toHaveLength(MAX_LINES)
  })
})
