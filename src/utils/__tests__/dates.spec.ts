import { afterEach, describe, expect, it, vi } from 'vitest'
import { addDays, friendlyDate, localDate, startOfMonth, startOfWeek } from '@/utils/dates'

// 2026-12-01 01:14 UTC: already 1 December in Accra (UTC+0), still 30 November in Denver (UTC-7).
const moment = new Date('2026-12-01T01:14:00Z')

describe('shop dates', () => {
  afterEach(() => {
    vi.useRealTimers()
  })

  it('gives the date in the shop time zone, whatever the phone is set to', () => {
    expect(localDate(moment, 'Africa/Accra')).toBe('2026-12-01')
    expect(localDate(moment, 'America/Denver')).toBe('2026-11-30')
    expect(localDate(moment, 'Pacific/Auckland')).toBe('2026-12-01')
  })

  it('starts the month and the week in the shop time zone', () => {
    expect(startOfMonth(moment, 'Africa/Accra')).toBe('2026-12-01')
    expect(startOfMonth(moment, 'America/Denver')).toBe('2026-11-01')
    // Tuesday 1 December 2026: the week began on Monday 30 November.
    expect(startOfWeek(moment, 'Africa/Accra')).toBe('2026-11-30')
    // Sunday counts as the end of the week, not the start.
    expect(startOfWeek(new Date('2026-12-06T12:00:00Z'), 'Africa/Accra')).toBe('2026-11-30')
  })

  it('falls back to the phone date for an unknown zone', () => {
    expect(localDate(moment, 'Not/AZone')).toBe(localDate(moment))
  })

  it('adds days by the calendar, across months and years', () => {
    expect(addDays('2026-12-01', -1)).toBe('2026-11-30')
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01')
    expect(addDays('2028-02-28', 1)).toBe('2028-02-29')
  })

  it('says Today and Yesterday by the shop date', () => {
    vi.useFakeTimers()
    vi.setSystemTime(moment)
    const labels = { today: 'Today', yesterday: 'Yesterday' }
    expect(friendlyDate('2026-12-01', 'en', labels, 'Africa/Accra')).toBe('Today')
    expect(friendlyDate('2026-11-30', 'en', labels, 'Africa/Accra')).toBe('Yesterday')
    expect(friendlyDate('2026-11-30', 'en', labels, 'America/Denver')).toBe('Today')
  })
})
