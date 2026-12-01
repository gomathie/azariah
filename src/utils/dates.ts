/**
 * The calendar date (YYYY-MM-DD) of a moment, in the given IANA time zone, or in the device's zone
 * when none is given or the name is not recognised. Pass the shop's time zone for anything about
 * the shop's books: the database files every entry under the shop's own date
 * (`occurred_at at time zone businesses.timezone`), so "today" and "this month" must match it even
 * when the phone is set to another zone.
 */
export function localDate(date = new Date(), timeZone?: string): string {
  if (timeZone) {
    try {
      const parts = new Intl.DateTimeFormat('en-CA', {
        timeZone,
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
      }).formatToParts(date)
      const get = (type: string) => parts.find((part) => part.type === type)?.value
      const y = get('year')
      const m = get('month')
      const d = get('day')
      if (y && m && d) return `${y}-${m}-${d}`
    } catch {
      // Unknown zone name: fall back to the device's own date below.
    }
  }
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

/** Days added to a YYYY-MM-DD date, by the calendar (no time zone or clock change involved). */
export function addDays(iso: string, days: number): string {
  const [y, m, d] = iso.split('-').map(Number)
  const date = new Date(Date.UTC(y ?? 1970, (m ?? 1) - 1, (d ?? 1) + days))
  return date.toISOString().slice(0, 10)
}

export function startOfMonth(date = new Date(), timeZone?: string): string {
  return `${localDate(date, timeZone).slice(0, 8)}01`
}

/** Monday as the first day of the week. */
export function startOfWeek(date = new Date(), timeZone?: string): string {
  const today = localDate(date, timeZone)
  const [y, m, d] = today.split('-').map(Number)
  const day = new Date(Date.UTC(y ?? 1970, (m ?? 1) - 1, d ?? 1)).getUTCDay()
  return addDays(today, day === 0 ? -6 : 1 - day)
}

/** Plain "en" formats dates the American way. The pilot market writes day before month. */
export function dateLocale(locale: string): string {
  // Browsers have no date or number formats for Twi, so Twi uses Ghana's English formats.
  if (locale === 'tw') return 'en-GH'
  return locale === 'en' ? 'en-GB' : locale
}

/**
 * A date a trader reads at a glance: "Today", "Yesterday", or "Wed 18 Nov".
 * Takes a YYYY-MM-DD business date; the labels come from the caller so they are translated.
 */
export function friendlyDate(
  iso: string,
  locale: string,
  labels: { today: string; yesterday: string },
  timeZone?: string,
): string {
  const now = new Date()
  const today = localDate(now, timeZone)
  if (iso === today) return labels.today
  if (iso === addDays(today, -1)) return labels.yesterday
  const [y, m, d] = iso.split('-').map(Number)
  if (!y || !m || !d) return iso
  const date = new Date(y, m - 1, d)
  const sameYear = String(y) === today.slice(0, 4)
  try {
    return new Intl.DateTimeFormat(dateLocale(locale), {
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      ...(sameYear ? {} : { year: 'numeric' }),
    }).format(date)
  } catch {
    return iso
  }
}
