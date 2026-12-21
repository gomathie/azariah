import { RpcError } from '@/lib/supabase/rpc'

// What a person is told when something fails. The text of a thrown error is never shown:
// it is written for developers and can carry the address of our database
// ("Failed to fetch (xxxx.supabase.co)"). Every failure is turned into one of our own
// sentences in `src/i18n`; anything we do not recognise becomes the general one.

type Thrown = { status?: number; code?: string; name?: string; message?: string } | null | undefined

/** The i18n key of the sentence to show for a failure. Never returns the error's own text. */
export function errorKey(err: unknown): string {
  if (err instanceof RpcError) return err.i18nKey
  const e = err as Thrown
  const text = `${e?.code ?? ''} ${e?.name ?? ''} ${e?.message ?? ''}`
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return 'errors.network'
  if (/fetch|network|load failed|ECONN|ETIMEDOUT|timeout|AuthRetryableFetchError|FunctionsFetchError/i.test(text)) return 'errors.network'
  if (/AZ_SIGN_IN_UNAVAILABLE/.test(text)) return 'auth.signInUnavailable'
  if (/AZ_BAD_LOGIN/.test(text)) return 'auth.wrongLogin'
  if (e?.status === 429 || /rate.?limit|security purposes|over_(email|request|sms)/i.test(text)) return 'emailConfirm.wait'
  if (/current_password|current password/i.test(text)) return 'profile.currentWrong'
  if (/invalid_credentials|invalid login credentials/i.test(text)) return 'auth.wrongLogin'
  if (/same_password|different from the old/i.test(text)) return 'auth.samePassword'
  if (/weak_password|password (is )?(known to be )?(weak|too short)|should be at least/i.test(text)) return 'auth.weakPassword'
  if (/email_address_invalid|validation_failed|invalid format|invalid email/i.test(text)) return 'auth.badEmail'
  return 'errors.generic'
}
