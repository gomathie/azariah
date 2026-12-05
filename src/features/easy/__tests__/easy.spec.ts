import { beforeEach, describe, expect, it, vi } from 'vitest'
import { readEasy, writeEasy } from '../easyMode'
import { rememberPlus, rememberedPlus } from '../plus'
import { speak, speechState } from '@/utils/speak'

describe('easy mode choice', () => {
  beforeEach(() => localStorage.clear())

  it('is off until the person turns it on, and is kept per person', () => {
    expect(readEasy('ama')).toEqual({ on: false, tourDone: false, listenOff: false })
    writeEasy('ama', { on: true, tourDone: true, listenOff: false })
    expect(readEasy('ama')).toEqual({ on: true, tourDone: true, listenOff: false })
    // Reading aloud stays on until the person switches it off.
    writeEasy('ama', { on: true, tourDone: true, listenOff: true })
    expect(readEasy('ama').listenOff).toBe(true)
    expect(readEasy('kofi')).toEqual({ on: false, tourDone: false, listenOff: false })
  })

  it('survives a broken or missing store, and nobody signed in', () => {
    localStorage.setItem('azaria.easy.ama', '{not json')
    expect(readEasy('ama')).toEqual({ on: false, tourDone: false, listenOff: false })
    expect(readEasy(null)).toEqual({ on: false, tourDone: false, listenOff: false })
    expect(() => writeEasy(null, { on: true, tourDone: false, listenOff: false })).not.toThrow()
  })
})

describe('Plus remembered on the phone for offline use', () => {
  const now = new Date('2026-12-05T12:00:00Z')
  beforeEach(() => localStorage.clear())

  it('knows nothing about a shop it never heard of', () => {
    expect(rememberedPlus('shop', now)).toBe(false)
  })

  it('holds until the paid date plus seven days of grace, and no longer', () => {
    rememberPlus('shop', { has: true, until: '2026-12-01T00:00:00Z', at: '2026-11-30T00:00:00Z' })
    expect(rememberedPlus('shop', now)).toBe(true)
    expect(rememberedPlus('shop', new Date('2026-12-08T00:00:01Z'))).toBe(false)
  })

  it('with no end date (payments off for everyone) trusts the answer for thirty days', () => {
    rememberPlus('shop', { has: true, until: null, at: '2026-12-01T00:00:00Z' })
    expect(rememberedPlus('shop', now)).toBe(true)
    expect(rememberedPlus('shop', new Date('2027-01-01T00:00:00Z'))).toBe(false)
  })

  it('never turns Plus on from a "no", from another shop, or from an answer dated in the future', () => {
    rememberPlus('shop', { has: false, until: '2027-01-01T00:00:00Z', at: '2026-12-01T00:00:00Z' })
    expect(rememberedPlus('shop', now)).toBe(false)
    rememberPlus('other', { has: true, until: null, at: '2026-12-01T00:00:00Z' })
    expect(rememberedPlus('shop', now)).toBe(false)
    rememberPlus('shop', { has: true, until: null, at: '2027-06-01T00:00:00Z' })
    expect(rememberedPlus('shop', now)).toBe(false)
  })
})

describe('speaking', () => {
  it('cannot speak on a phone without a voice engine', () => {
    vi.stubGlobal('speechSynthesis', undefined)
    Reflect.deleteProperty(window, 'speechSynthesis')
    expect(speechState('en')).toBe('unsupported')
    expect(speak('hello', 'en')).toBe(false)
    vi.unstubAllGlobals()
  })

  it('speaks English and French with the phone voice, and has no Twi voice', () => {
    const said: { text: string; lang: string }[] = []
    class Utterance {
      lang = ''
      rate = 1
      voice: unknown = null
      constructor(public text: string) {}
    }
    vi.stubGlobal('SpeechSynthesisUtterance', Utterance)
    Object.defineProperty(window, 'speechSynthesis', {
      configurable: true,
      value: { cancel: vi.fn<() => void>(), getVoices: () => [], speak: (u: Utterance) => said.push({ text: u.text, lang: u.lang }) },
    })
    expect(speechState('en')).toBe('ready')
    expect(speechState('tw')).toBe('no_voice')
    expect(speak('one hundred cedis', 'en')).toBe(true)
    expect(speak('cent cedis', 'fr')).toBe(true)
    expect(speak('ɛyɛ', 'tw')).toBe(false)
    expect(speak('   ', 'en')).toBe(false)
    expect(said).toEqual([
      { text: 'one hundred cedis', lang: 'en-GB' },
      { text: 'cent cedis', lang: 'fr-FR' },
    ])
    Reflect.deleteProperty(window, 'speechSynthesis')
    vi.unstubAllGlobals()
  })
})
