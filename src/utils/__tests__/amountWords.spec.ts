import { describe, expect, it } from 'vitest'
import { amountInWords, numberInWords } from '../amountWords'

describe('numbers in words', () => {
  it.each([
    [0n, 'zero'],
    [7n, 'seven'],
    [13n, 'thirteen'],
    [40n, 'forty'],
    [99n, 'ninety-nine'],
    [100n, 'one hundred'],
    [120n, 'one hundred and twenty'],
    [1005n, 'one thousand and five'],
    [1500n, 'one thousand five hundred'],
    [21_000n, 'twenty-one thousand'],
    [1_000_000n, 'one million'],
    [2_350_019n, 'two million three hundred and fifty thousand and nineteen'],
  ])('English %s', (n, words) => expect(numberInWords(n, 'en')).toBe(words))

  it.each([
    [0n, 'zéro'],
    [16n, 'seize'],
    [21n, 'vingt et un'],
    [22n, 'vingt-deux'],
    [70n, 'soixante-dix'],
    [71n, 'soixante et onze'],
    [77n, 'soixante-dix-sept'],
    [80n, 'quatre-vingts'],
    [81n, 'quatre-vingt-un'],
    [95n, 'quatre-vingt-quinze'],
    [100n, 'cent'],
    [200n, 'deux cents'],
    [201n, 'deux cent un'],
    [1000n, 'mille'],
    [2000n, 'deux mille'],
    [80_000n, 'quatre-vingt mille'],
    [200_000n, 'deux cent mille'],
    [1_000_000n, 'un million'],
    [3_000_500n, 'trois millions cinq cents'],
  ])('French %s', (n, words) => expect(numberInWords(n, 'fr')).toBe(words))
})

describe('amounts in words', () => {
  it('reads cedis and pesewas', () => {
    expect(amountInWords(12050n, 'GHS', 2, 'en')).toBe('one hundred and twenty cedis and fifty pesewas')
    expect(amountInWords(12000n, 'GHS', 2, 'en')).toBe('one hundred and twenty cedis')
    expect(amountInWords(100n, 'GHS', 2, 'en')).toBe('one cedi')
    expect(amountInWords(101, 'GHS', 2, 'en')).toBe('one cedi and one pesewa')
    expect(amountInWords(0n, 'GHS', 2, 'en')).toBe('zero cedis')
    expect(amountInWords(5n, 'GHS', 2, 'en')).toBe('zero cedis and five pesewas')
  })

  it('reads French', () => {
    expect(amountInWords(12050n, 'GHS', 2, 'fr')).toBe('cent vingt cedis et cinquante pesewas')
    expect(amountInWords(100n, 'GHS', 2, 'fr')).toBe('un cedi')
  })

  it('says minus for an amount below zero', () => {
    expect(amountInWords(-250n, 'GHS', 2, 'en')).toBe('minus two cedis and fifty pesewas')
    expect(amountInWords(-250n, 'GHS', 2, 'fr')).toBe('moins deux cedis et cinquante pesewas')
  })

  it('handles a currency without small units and one it has no name for', () => {
    expect(amountInWords(1500n, 'XOF', 0, 'fr')).toBe('mille cinq cents francs')
    expect(amountInWords(1250n, 'ZAR', 2, 'en')).toBe('twelve ZAR and fifty')
  })

  it('has no words for Twi: it is spoken from recordings, which do not exist yet', () => {
    expect(amountInWords(12050n, 'GHS', 2, 'tw')).toBeNull()
  })

  it('does not lose pesewas on very large amounts', () => {
    expect(amountInWords(900_719_925_474_099_301n, 'GHS', 2, 'en')).toContain('and one pesewa')
  })
})
