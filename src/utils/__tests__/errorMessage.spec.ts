import { describe, expect, it } from 'vitest'
import { errorKey } from '../errorMessage'
import { RpcError } from '@/lib/supabase/rpc'
import en from '@/i18n/en.json'

const sentence = (key: string) => key.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown>)[k], en)

describe('errorKey', () => {
  it('turns a failed request that names the database address into the no-connection sentence', () => {
    const err = Object.assign(new Error('Failed to fetch (abcdefghijklmnopqrst.supabase.co)'), {
      name: 'AuthRetryableFetchError',
      status: 0,
    })
    expect(errorKey(err)).toBe('errors.network')
  })

  it('never returns the text of the error, whatever it says', () => {
    const samples: unknown[] = [
      new Error('Failed to fetch (abcdefghijklmnopqrst.supabase.co)'),
      new Error('TypeError: NetworkError when attempting to fetch resource.'),
      new Error('relation "public.businesses" does not exist at https://abcdefghijklmnopqrst.supabase.co/rest/v1'),
      Object.assign(new Error('Invalid login credentials'), { code: 'invalid_credentials', status: 400 }),
      Object.assign(new Error('Request rate limit reached'), { status: 429 }),
      { message: 'something odd' },
      'a plain string',
      null,
      undefined,
    ]
    for (const s of samples) {
      const key = errorKey(s)
      expect(key).toMatch(/^(errors|auth|emailConfirm)\.[A-Za-z_]+$/)
      const shown = sentence(key)
      expect(typeof shown).toBe('string')
      expect(shown as string).not.toMatch(/supabase|https?:|fetch/i)
    }
  })

  it('gives a wrong email or password its own sentence', () => {
    expect(errorKey(Object.assign(new Error('Invalid login credentials'), { code: 'invalid_credentials' }))).toBe('auth.wrongLogin')
  })

  it('knows too many tries, a repeated password, a weak password and a bad email', () => {
    expect(errorKey({ status: 429, message: 'x' })).toBe('emailConfirm.wait')
    expect(errorKey({ code: 'same_password', message: 'New password should be different from the old password.' })).toBe('auth.samePassword')
    expect(errorKey({ code: 'weak_password', message: 'Password is known to be weak' })).toBe('auth.weakPassword')
    expect(errorKey({ code: 'email_address_invalid', message: 'Email address "a@b" is invalid' })).toBe('auth.badEmail')
  })

  it('keeps the sentence a database function chose', () => {
    expect(errorKey(new RpcError('AZ_FORBIDDEN', 'AZ_FORBIDDEN: no'))).toBe('errors.AZ_FORBIDDEN')
  })

  it('falls back to the general sentence', () => {
    expect(errorKey(new Error('boom'))).toBe('errors.generic')
  })
  it('a wrong or missing current password gets its own sentence, not the sign-in one', () => {
    expect(errorKey({ code: 'current_password_invalid', message: 'Current password required when setting new password.' })).toBe('profile.currentWrong')
    expect(errorKey({ code: 'current_password_required' })).toBe('profile.currentWrong')
    expect(errorKey({ code: 'current_password_mismatch' })).toBe('profile.currentWrong')
  })

  it('tells a username sign-in failure apart from the service being unavailable', () => {
    const wrong = Object.assign(new Error('sign-in failed'), { name: 'SignInError', code: 'AZ_BAD_LOGIN' })
    const unavailable = Object.assign(new Error('sign-in failed'), { name: 'SignInError', code: 'AZ_SIGN_IN_UNAVAILABLE' })
    const offline = Object.assign(new Error('Failed to send a request to the Edge Function'), {
      name: 'FunctionsFetchError',
    })
    expect(errorKey(wrong)).toBe('auth.wrongLogin')
    expect(errorKey(unavailable)).toBe('auth.signInUnavailable')
    expect(errorKey(offline)).toBe('errors.network')
  })
})
