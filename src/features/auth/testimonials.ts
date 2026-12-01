import type { Locale } from '@/i18n'

// Stories from real Azaria shop owners, shown on the welcome page.
//
// Rules (see docs/HANDOFF.md, 2026-11-30 and 2026-12-01):
// - Only real people who use Azaria, in their own words, with their agreement given in writing
//   (WhatsApp or email is enough). Record the date they agreed in `agreedOn`.
// - A photo only if they sent it or agreed to it. Without one, their initials are shown.
// - Never invent, "improve" or stand in a person, a shop, a quote or a figure.
//
// While this list is empty the page shows what Azaria does for each kind of shop instead.
// With 3 or more stories that have photos, the faces also appear under the hero buttons.

export type ShopKind = 'retail' | 'hardware' | 'salon' | 'food' | 'other'

export interface Testimonial {
  name: string
  business: string
  place: string
  kind: ShopKind
  /** Their words. English is required; French and Twi fall back to English when missing. */
  quote: { en: string } & Partial<Record<Exclude<Locale, 'en'>, string>>
  /** Path under /public, for example '/testimonials/ama.jpg'. */
  photo?: string
  /** ISO date (YYYY-MM-DD) the person agreed to be shown. */
  agreedOn: string
}

export const TESTIMONIALS: Testimonial[] = []

export const MIN_FACES_IN_HERO = 3

export function quoteFor(item: Testimonial, locale: Locale): string {
  return (locale !== 'en' && item.quote[locale]) || item.quote.en
}

export function initialsOf(name: string): string {
  return name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0]!.toUpperCase())
    .join('')
}
