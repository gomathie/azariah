import { existsSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { initialsOf, quoteFor, TESTIMONIALS, type Testimonial } from '../testimonials'

// The welcome page shows these as real people. Each one must carry the date they agreed, their own
// words and, if there is a photo, a file that exists. See the rules at the top of testimonials.ts.
describe('welcome page stories', () => {
  it.each(TESTIMONIALS.map((item) => [item.name, item] as const))('%s is complete and agreed', (_name, item) => {
    expect(item.name.trim()).not.toBe('')
    expect(item.business.trim()).not.toBe('')
    expect(item.place.trim()).not.toBe('')
    expect(item.quote.en.trim()).not.toBe('')
    expect(item.agreedOn).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    expect(Number.isNaN(Date.parse(item.agreedOn))).toBe(false)
  })

  it('every photo is a file that exists under public', () => {
    const missing = TESTIMONIALS.map((item) => item.photo)
      .filter((photo): photo is string => !!photo)
      .filter((photo) => !photo.startsWith('/') || !existsSync(resolve(__dirname, '../../../../public', photo.slice(1))))
    expect(missing).toEqual([])
  })

  it('names are not repeated', () => {
    const names = TESTIMONIALS.map((item) => item.name)
    expect(new Set(names).size).toBe(names.length)
  })

  it('falls back to English when a translation is missing', () => {
    const item: Testimonial = {
      name: 'Test Person',
      business: 'Test Shop',
      place: 'Accra',
      kind: 'retail',
      quote: { en: 'In English', fr: 'En français' },
      agreedOn: '2026-12-01',
    }
    expect(quoteFor(item, 'fr')).toBe('En français')
    expect(quoteFor(item, 'tw')).toBe('In English')
    expect(quoteFor(item, 'en')).toBe('In English')
  })

  it('makes initials from the first two names', () => {
    expect(initialsOf('ama serwaa mensah')).toBe('AS')
    expect(initialsOf('  Kofi  ')).toBe('K')
  })
})
