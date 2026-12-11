/**
 * Whether to mention Azaria Plus, and how. One place decides, so the app never shows two prompts
 * and never nags: nothing while payments are off, nothing to people who cannot pay, and a plain
 * "Not now" that is respected for 30 days.
 */
import type { BillingStatus } from './api'

export type PlusPrompt = 'none' | 'trial' | 'pay' | 'ending' | 'endingSoon' | 'grace'

/** A shop is "really in use" once the Home list of latest entries is full. */
export const MIN_ENTRIES = 5
const DAY = 86_400_000
const QUIET_DAYS = 30
/** A Plus that is about to stop matters more than a "Not now", so it comes back sooner. */
const QUIET_DAYS_ENDING = 3
const ENDING_DAYS = 7
/** Stronger reminder in the last two days (Plus plan §4: seven and two days before). */
const ENDING_SOON_DAYS = 2

export function plusPrompt(input: {
  status: Pick<BillingStatus, 'payments_on' | 'can_pay' | 'has_plus' | 'in_grace' | 'trial_available' | 'plus_until'> | null
  entryCount: number
  dismissedAt: number | null
  now: number
}): PlusPrompt {
  const { status, entryCount, dismissedAt, now } = input
  if (!status || !status.payments_on || !status.can_pay) return 'none'
  const quietFor = (days: number) => dismissedAt !== null && now - dismissedAt < days * DAY

  if (status.in_grace) return quietFor(QUIET_DAYS_ENDING) ? 'none' : 'grace'
  if (status.has_plus) {
    const left = status.plus_until ? new Date(status.plus_until).getTime() - now : Infinity
    if (left > ENDING_DAYS * DAY) return 'none'
    if (quietFor(QUIET_DAYS_ENDING)) return 'none'
    return left <= ENDING_SOON_DAYS * DAY ? 'endingSoon' : 'ending'
  }
  if (quietFor(QUIET_DAYS)) return 'none'
  if (entryCount < MIN_ENTRIES) return 'none'
  return status.trial_available ? 'trial' : 'pay'
}

const key = (shopId: string) => `azaria.plusPrompt.${shopId}`

/** When this shop last said "Not now" on this phone; null if never, or if storage is blocked. */
export function readDismissed(shopId: string): number | null {
  try {
    const value = Number(localStorage.getItem(key(shopId)))
    return Number.isFinite(value) && value > 0 ? value : null
  } catch {
    return null
  }
}

export function dismiss(shopId: string, now: number = Date.now()): void {
  try {
    localStorage.setItem(key(shopId), String(now))
  } catch {
    /* storage blocked: the prompt simply shows again next time */
  }
}
