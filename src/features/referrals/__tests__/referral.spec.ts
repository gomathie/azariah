import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import {
  forgetCode,
  joinLink,
  looksLikeCode,
  normaliseCode,
  referralToSend,
  rememberCode,
  rememberedCode,
  whatsappLink,
} from '../referral'

const day = 86_400_000

describe('an account manager code', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => vi.restoreAllMocks())

  it('normalises: spaces, dashes and small letters do not matter', () => {
    expect(normaliseCode(' az-k7p2q ')).toBe('AZK7P2Q')
    expect(normaliseCode('!!')).toBeNull()
    expect(normaliseCode(null)).toBeNull()
  })

  it('knows the shape of a code', () => {
    expect(looksLikeCode('kofi7')).toBe(true)
    expect(looksLikeCode('abc')).toBe(false)
    expect(looksLikeCode('Ama at Makola, 024 555 0101')).toBe(false)
  })

  it('remembers and reads', () => {
    rememberCode('kofi-7')
    expect(rememberedCode()).toBe('KOFI7')
    forgetCode()
    expect(rememberedCode()).toBeNull()
  })

  it('remembered_code_expires after 60 days', () => {
    const then = new Date('2026-01-01T00:00:00Z')
    rememberCode('KOFI7', then)
    expect(rememberedCode(new Date(then.getTime() + 60 * day))).toBe('KOFI7')
    expect(rememberedCode(new Date(then.getTime() + 61 * day))).toBeNull()
  })

  it('first_link_wins', () => {
    rememberCode('AAAA')
    rememberCode('BBBB')
    expect(rememberedCode()).toBe('AAAA')
  })

  it('a link that is not a code is not kept', () => {
    rememberCode('x')
    expect(rememberedCode()).toBeNull()
  })

  it('storage_blocked: nothing throws', () => {
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('blocked')
    })
    expect(() => rememberCode('KOFI7')).not.toThrow()
    expect(rememberedCode()).toBeNull()
  })

  it('typed_code_wins over a remembered link', () => {
    expect(referralToSend('AMA22', 'KOFI7', true)).toEqual({ text: 'AMA22', source: 'code' })
    expect(referralToSend('KOFI7', 'KOFI7', false)).toEqual({ text: 'KOFI7', source: 'link' })
  })

  it('a person who clears the field sends nothing', () => {
    expect(referralToSend('  ', 'KOFI7', true)).toBeNull()
    expect(referralToSend('', null, false)).toBeNull()
  })

  it('a name or phone number is sent as typed', () => {
    expect(referralToSend(' Ama at Makola ', null, true)).toEqual({ text: 'Ama at Makola', source: 'code' })
  })

  it('builds the link and the WhatsApp message', () => {
    expect(joinLink('KOFI7', 'https://azariabooks.com')).toBe('https://azariabooks.com/join/KOFI7')
    expect(whatsappLink('Hello & welcome')).toBe('https://wa.me/?text=Hello%20%26%20welcome')
  })
})
