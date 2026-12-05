import { describe, expect, it } from 'vitest'
import { isShopName, passwordProblem } from '../password'

describe('passwordProblem', () => {
  it('refuses fewer than 8 characters before comparing', () => {
    expect(passwordProblem('1234567', '1234567')).toBe('short')
    expect(passwordProblem('', '')).toBe('short')
  })
  it('refuses two different entries', () => {
    expect(passwordProblem('12345678', '12345679')).toBe('mismatch')
  })
  it('accepts 8 or more characters typed the same twice', () => {
    expect(passwordProblem('12345678', '12345678')).toBeNull()
  })
})

describe('isShopName', () => {
  it('needs 1 to 120 characters after trimming', () => {
    expect(isShopName('   ')).toBe(false)
    expect(isShopName(' Sunrise Mini Mart ')).toBe(true)
    expect(isShopName('a'.repeat(120))).toBe(true)
    expect(isShopName('a'.repeat(121))).toBe(false)
  })
})
