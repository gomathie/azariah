import { getSupabase } from './client'
import { cleanPayload } from '@/utils/safe'
import { forgetAnswered, rememberUnanswered, withStableOperationId } from './operationId'

/** Error codes raised by `rpc_*` functions (see supabase/migrations). They map 1:1 to `errors.*` i18n keys. */
export type AzariaErrorCode =
  | 'AZ_FORBIDDEN'
  | 'AZ_SUPPORT_NOT_GRANTED'
  | 'AZ_INVALID_INPUT'
  | 'AZ_INVALID_AMOUNT'
  | 'AZ_CONTACT_REQUIRED'
  | 'AZ_EXCEEDS_DEBT'
  | 'AZ_SAME_ACCOUNT'
  | 'AZ_ALREADY_REVERSED'
  | 'AZ_NOT_FOUND'
  | 'AZ_NO_MONEY_RECEIVED'
  | 'AZ_TRIAL_USED'
  | 'AZ_DISCOUNT_INVALID'
  | 'AZ_DISCOUNT_EXISTS'
  | 'AZ_PAYMENT_UNAVAILABLE'
  | 'AZ_ACCOUNT_HAS_MONEY'
  | 'AZ_PLUS_REQUIRED'
  | 'AZ_EXCEEDS_LOAN'
  | 'AZ_LOAN_HAS_REPAYMENTS'
  | 'AZ_CODE_TAKEN'
  | 'AZ_PAY_DEBT_FIRST'
  | 'AZ_NOTHING_TO_USE'
  | 'AZ_DEPOSIT_USED'
  | 'AZ_FEATURE_OFF'
  | 'AZ_SHOP_LIMIT'
  | 'AZ_OCR_CLOUD_OFF'
  | 'AZ_OCR_UNAVAILABLE'
  | 'AZ_NAME_TAKEN'
  | 'AZ_NOT_ENOUGH_STOCK'
  | 'AZ_ACCOUNT_ON_TEAM'
  | 'AZ_ACCOUNT_HAS_RECORDS'
  | 'AZ_LINES_TOTAL'
  | 'AZ_DISCOUNT'
  | 'AZ_SALE_HAS_PAYMENTS'
  | 'AZ_SMS_BAD_NUMBER'
  | 'AZ_SMS_USED_UP'
  | 'AZ_SMS_OFF'
  | 'AZ_SMS_FAILED'
  | 'AZ_NOTHING_OWED'
  | 'AZ_USERNAME_INVALID'
  | 'AZ_USERNAME_RESERVED'
  | 'AZ_USERNAME_TAKEN'
  | 'AZ_USERNAME_FIXED'
  | 'AZ_BOOKS_CLOSED'
  | 'AZ_CREDIT_PURCHASE'
  /** Raised in the app, not the database: an entry saved on the phone was already sent, so it cannot be taken out of the queue. */
  | 'AZ_UNDO_SENT'

export class RpcError extends Error {
  constructor(
    public readonly code: AzariaErrorCode | 'network' | 'generic',
    message: string,
    public readonly cause?: unknown,
  ) {
    super(message)
    this.name = 'RpcError'
  }

  /** i18n key to show the user. */
  get i18nKey() {
    return `errors.${this.code}`
  }
}

function isNetworkFailure(err: unknown): boolean {
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return true
  const msg = err instanceof Error ? err.message : String(err)
  return /fetch failed|Failed to fetch|NetworkError|Load failed|ECONN|ETIMEDOUT/i.test(msg)
}

/**
 * Call a Postgres RPC function and normalise errors.
 * Functions raise `AZ_*` codes in the message (e.g. `AZ_EXCEEDS_DEBT`), which we surface as `RpcError.code`.
 */
export async function callRpc<T = unknown>(name: string, params: Record<string, unknown>): Promise<T> {
  // A retry of a write that got no answer carries the id of the first try, so it is saved once.
  const sent = withStableOperationId(name, cleanPayload(params) as Record<string, unknown>)
  let response
  try {
    // Every write goes through here, so invisible control characters are stripped in one place.
    const rpc = getSupabase().rpc as unknown as (fn: string, args: Record<string, unknown>) => Promise<unknown>
    response = await rpc.call(getSupabase(), name, sent)
  } catch (err) {
    rememberUnanswered(name, sent)
    throw new RpcError(isNetworkFailure(err) ? 'network' : 'generic', String(err), err)
  }
  const { data, error } = response as { data: T; error: { message: string; code?: string } | null }
  if (error) {
    const match = /AZ_[A-Z_]+/.exec(error.message)
    if (match) {
      forgetAnswered(name, sent)
      throw new RpcError(match[0] as AzariaErrorCode, error.message, error)
    }
    // No code of ours: a dropped connection or a gateway error. The entry may or may not be saved.
    rememberUnanswered(name, sent)
    throw new RpcError(isNetworkFailure(error) ? 'network' : 'generic', error.message, error)
  }
  forgetAnswered(name, sent)
  return data
}
