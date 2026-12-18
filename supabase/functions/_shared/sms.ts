// Sends one SMS through mNotify, and through Arkesel only when mNotify surely did not send it.
// "Surely not sent" means the provider answered with a refusal, or the request could not leave (no DNS, refused
// connection, or no key for that provider). A timeout or a broken answer is not sure: the message may have gone,
// so nothing else is tried and the caller tells the person to check with the customer.
//
// Request shapes (check against each provider's own reference when the accounts are opened):
//   mNotify:  POST https://api.mnotify.com/api/sms/quick?key=KEY  {recipient:[phone], sender, message, is_schedule:false}
//   Arkesel:  POST https://sms.arkesel.com/api/v2/sms/send, header api-key  {sender, message, recipients:[phone]}

export type SendResult =
  | { ok: true; provider: 'mnotify' | 'arkesel'; ref: string | null }
  | { ok: false; sure: boolean }

type Attempt = { kind: 'sent'; ref: string | null } | { kind: 'refused' } | { kind: 'unsure' }

const TIMEOUT_MS = 15_000

export interface SmsSettings {
  mnotifyKey: string
  arkeselKey: string
  sender: string
}

export function smsSettings(): SmsSettings {
  return {
    mnotifyKey: Deno.env.get('MNOTIFY_API_KEY')?.trim() ?? '',
    arkeselKey: Deno.env.get('ARKESEL_API_KEY')?.trim() ?? '',
    sender: Deno.env.get('SMS_SENDER_ID')?.trim() ?? '',
  }
}

export const smsConfigured = (s: SmsSettings) => Boolean(s.sender && (s.mnotifyKey || s.arkeselKey))

/** The request never left: safe to try the other provider. */
function couldNotLeave(error: unknown): boolean {
  const text = String((error as Error)?.message ?? error).toLowerCase()
  return /dns error|failed to lookup|name or service not known|connection refused|network is unreachable/.test(text)
}

async function attempt(url: string, init: RequestInit, okBody: (body: Record<string, unknown>) => string | null | false): Promise<Attempt> {
  let response: Response
  try {
    response = await fetch(url, { ...init, signal: AbortSignal.timeout(TIMEOUT_MS) })
  } catch (error) {
    return couldNotLeave(error) ? { kind: 'refused' } : { kind: 'unsure' }
  }
  let body: Record<string, unknown> = {}
  try {
    body = (await response.json()) as Record<string, unknown>
  } catch {
    // A 4xx without a readable body is still a refusal; a 2xx or 5xx without one is not sure.
    return response.status >= 400 && response.status < 500 ? { kind: 'refused' } : { kind: 'unsure' }
  }
  if (response.ok) {
    const ref = okBody(body)
    if (ref !== false) return { kind: 'sent', ref }
    return { kind: 'refused' }
  }
  return response.status >= 500 ? { kind: 'unsure' } : { kind: 'refused' }
}

function mnotify(s: SmsSettings, phone: string, text: string): Promise<Attempt> {
  return attempt(
    `https://api.mnotify.com/api/sms/quick?key=${encodeURIComponent(s.mnotifyKey)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ recipient: [phone], sender: s.sender, message: text, is_schedule: false, schedule_date: '' }),
    },
    (body) => {
      if (body.status !== 'success' && String(body.code ?? '') !== '2000') return false
      const summary = body.summary as Record<string, unknown> | undefined
      return summary?._id ? String(summary._id) : null
    },
  )
}

function arkesel(s: SmsSettings, phone: string, text: string): Promise<Attempt> {
  return attempt(
    'https://sms.arkesel.com/api/v2/sms/send',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Accept: 'application/json', 'api-key': s.arkeselKey },
      body: JSON.stringify({ sender: s.sender, message: text, recipients: [phone] }),
    },
    (body) => {
      if (body.status !== 'success') return false
      const first = Array.isArray(body.data) ? (body.data[0] as Record<string, unknown> | undefined) : undefined
      return first?.id ? String(first.id) : null
    },
  )
}

export async function sendSms(s: SmsSettings, phone: string, text: string): Promise<SendResult> {
  if (s.mnotifyKey) {
    const first = await mnotify(s, phone, text)
    if (first.kind === 'sent') return { ok: true, provider: 'mnotify', ref: first.ref }
    if (first.kind === 'unsure') return { ok: false, sure: false }
  }
  if (s.arkeselKey) {
    const second = await arkesel(s, phone, text)
    if (second.kind === 'sent') return { ok: true, provider: 'arkesel', ref: second.ref }
    if (second.kind === 'unsure') return { ok: false, sure: false }
  }
  return { ok: false, sure: true }
}
