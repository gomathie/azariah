import { describe, expect, it } from 'vitest'
import { EARLY_FEATURES } from '@/features/tools/api'
import { guessFromOcr, moneyCandidates } from '@/features/tools/paperParse'

describe('paperParse', () => {
  it('lists paper among early features', () => {
    expect(EARLY_FEATURES).toContain('paper')
  })

  it('picks the largest money-like number as the amount', () => {
    const amounts = moneyCandidates('Fuel GHS 40.00 Total 125.50 Thank you', 2)
    expect(amounts).toContain(4000n)
    expect(amounts).toContain(12550n)
    const guess = guessFromOcr('Fuel receipt Total GHS 125.50', 2)
    expect(guess.amountMinor).toBe(12550n)
    expect(guess.kind).toBe('expense')
    expect(guess.confidence).not.toBe('none')
  })

  it('guesses a sale from sale keywords', () => {
    const guess = guessFromOcr('Invoice sold to Ama Total 80.00', 2)
    expect(guess.kind).toBe('sale')
    expect(guess.amountMinor).toBe(8000n)
  })

  it('reads a handwritten-style amount line the same way as print', () => {
    const guess = guessFromOcr('paid Amina 45 cedis', 2)
    expect(guess.amountMinor).toBe(4500n)
  })

  it('returns none when there is no readable text', () => {
    expect(guessFromOcr('   ', 2)).toEqual({
      kind: 'expense',
      amountMinor: null,
      description: null,
      confidence: 'none',
    })
  })

  it('leaves the amount empty when unsure of numbers', () => {
    const guess = guessFromOcr('thank you come again', 2)
    expect(guess.amountMinor).toBeNull()
    expect(guess.confidence).toBe('none')
  })
})
