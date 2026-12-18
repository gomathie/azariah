import { getSupabase } from '@/lib/supabase/client'
import { RpcError, type AzariaErrorCode } from '@/lib/supabase/rpc'

/** SMS reminders for Premium (ADR-015). The keys live in the Edge Function `sms-send`; the phone never sees them. */
export interface SmsStatus {
  configured: boolean
  used: number
  limit: number
}

export interface SmsSent {
  state: 'sent' | 'maybe_sent'
  used: number
  limit: number
}

/** Ghana numbers only, as in the database: 0XXXXXXXXX or 233XXXXXXXXX. */
export function canSms(phone: string | null | undefined): boolean {
  const digits = (phone ?? '').replace(/\D/g, '')
  return /^0\d{9}$/.test(digits) || /^233\d{9}$/.test(digits)
}

async function invokeSms<T>(body: Record<string, unknown>): Promise<T> {
  const { data, error } = await getSupabase().functions.invoke('sms-send', { body })
  if (!error) return data as T
  let code: string | undefined
  try {
    const context = (error as { context?: Response }).context
    code = context ? ((await context.json()) as { error?: string }).error : undefined
  } catch {
    /* treated as a network or generic failure */
  }
  if (code && /^AZ_[A-Z_]+$/.test(code)) throw new RpcError(code as AzariaErrorCode, code, error)
  const offline = typeof navigator !== 'undefined' && navigator.onLine === false
  throw new RpcError(offline || !code ? 'network' : 'generic', String(error), error)
}

/** Whether SMS is set up, and how many this shop used this month. Null when the function is not there. */
export async function smsStatus(businessId: string): Promise<SmsStatus | null> {
  try {
    return await invokeSms<SmsStatus>({ action: 'status', business_id: businessId })
  } catch {
    return null
  }
}

/** One tap: one operation id. A repeat with the same id never sends a second message. */
export const sendReminderSms = (businessId: string, contactId: string, operationId: string, lang: string) =>
  invokeSms<SmsSent>({ action: 'send', business_id: businessId, contact_id: contactId, client_operation_id: operationId, lang })
