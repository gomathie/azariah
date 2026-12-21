import { describe, expect, it } from 'vitest'
import { USERNAME_PATTERN, normalizeUsername, usernameLooksValid } from '../username'

describe('username rules', () => {
  it('trims spaces and stores lower case', () => {
    expect(normalizeUsername('  Kofi.Shop  ')).toBe('kofi.shop')
    expect(usernameLooksValid('  Kofi.Shop  ')).toBe(true)
  })

  it('accepts 3 to 20 characters starting with a letter, using letters, digits, dots and underscores', () => {
    expect(['ama', 'ama.shop', 'kofi_2', 'a' + 'b'.repeat(19)].map(usernameLooksValid)).toEqual([true, true, true, true])
  })

  it('refuses short, long, digit-first, @, spaces and other punctuation', () => {
    expect(
      ['ab', 'a' + 'b'.repeat(20), '1kofi', 'kofi@shop', 'kofi shop', 'kofi-shop', 'kofi!', ''].map(usernameLooksValid),
    ).toEqual([false, false, false, false, false, false, false, false])
    expect(USERNAME_PATTERN.test('kofi.shop')).toBe(true)
  })
})
