/**
 * An account manager's code: reading one, and remembering the code of a link that was opened.
 *
 * A person who opens azariabooks.com/join/KOFI7 may sign up days later. The code is kept on the
 * phone for 60 days so the shop is still linked to the person who brought it.
 */
const KEY = 'azaria.referral'
export const REMEMBER_DAYS = 60

/** The same rule as the database: capitals and digits only. " az-k7p2q " is "AZK7P2Q". */
export function normaliseCode(raw: string | null | undefined): string | null {
  const code = (raw ?? '').replace(/[^A-Za-z0-9]/g, '').toUpperCase()
  return code === '' ? null : code
}

/** Whether the text has the shape of a code (4 to 12 letters and digits). */
export function looksLikeCode(raw: string | null | undefined): boolean {
  const code = normaliseCode(raw)
  return code !== null && code.length >= 4 && code.length <= 12
}

/** Keeps the code of a link. The first link wins: a later link does not replace it. */
export function rememberCode(raw: string, now: Date = new Date()): void {
  const code = normaliseCode(raw)
  if (!code || !looksLikeCode(code) || rememberedCode(now)) return
  try {
    localStorage.setItem(KEY, JSON.stringify({ code, savedAt: now.toISOString() }))
  } catch {
    /* storage unavailable: the person can still type the code */
  }
}

export function rememberedCode(now: Date = new Date()): string | null {
  try {
    const stored = JSON.parse(localStorage.getItem(KEY) ?? 'null') as { code?: unknown; savedAt?: unknown } | null
    if (!stored || typeof stored.code !== 'string' || typeof stored.savedAt !== 'string') return null
    const age = now.getTime() - new Date(stored.savedAt).getTime()
    if (!(age >= 0) || age > REMEMBER_DAYS * 86_400_000) return null
    return normaliseCode(stored.code)
  } catch {
    return null
  }
}

export function forgetCode(): void {
  try {
    localStorage.removeItem(KEY)
  } catch {
    /* nothing to forget */
  }
}

export interface ReferralToSend {
  /** What the person typed, or the remembered code. The database decides whether it is a code. */
  text: string
  source: 'code' | 'link'
}

/**
 * What set-up sends. What the person typed themselves always wins; the remembered link is used
 * only when they left the field as it was.
 */
export function referralToSend(typed: string | null, remembered: string | null, edited: boolean): ReferralToSend | null {
  const text = (typed ?? '').trim()
  if (edited || !remembered) return text ? { text: text.slice(0, 120), source: 'code' } : null
  return { text: remembered, source: 'link' }
}

export const joinLink = (code: string, origin: string = window.location.origin) => `${origin}/join/${code}`

export const whatsappLink = (message: string) => `https://wa.me/?text=${encodeURIComponent(message)}`
