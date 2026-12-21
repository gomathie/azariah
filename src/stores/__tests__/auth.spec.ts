import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { errorKey } from '@/utils/errorMessage'

const fake = vi.hoisted(() => ({
  auth: {
    signInWithPassword: vi.fn<(args: { email: string; password: string }) => Promise<unknown>>(),
    setSession: vi.fn<(args: { access_token: string; refresh_token: string }) => Promise<unknown>>(),
  },
  functions: {
    invoke: vi.fn<(name: string, options: Record<string, unknown>) => Promise<unknown>>(),
  },
}))

vi.mock('@/lib/supabase/client', () => ({ getSupabase: () => fake }))

import { useAuthStore } from '../auth'

describe('useAuthStore signIn', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    fake.auth.signInWithPassword.mockReset()
    fake.auth.setSession.mockReset()
    fake.functions.invoke.mockReset()
  })

  it('signs in by email exactly as before when the text has an @', async () => {
    fake.auth.signInWithPassword.mockResolvedValue({ data: { session: {} }, error: null })
    await useAuthStore().signIn('  Kofi@Example.test  ', 'secret-123')
    expect(fake.auth.signInWithPassword).toHaveBeenCalledWith({ email: 'Kofi@Example.test', password: 'secret-123' })
    expect(fake.functions.invoke).not.toHaveBeenCalled()
  })

  it('sends a username to the function and sets the session it returns', async () => {
    fake.functions.invoke.mockResolvedValue({
      data: { session: { access_token: 'token-a', refresh_token: 'refresh-r' } },
      error: null,
    })
    fake.auth.setSession.mockResolvedValue({ data: {}, error: null })
    await useAuthStore().signIn('  kofi.shop  ', 'secret-123')
    expect(fake.functions.invoke).toHaveBeenCalledWith('username-sign-in', {
      body: { username: 'kofi.shop', password: 'secret-123' },
    })
    expect(fake.auth.setSession).toHaveBeenCalledWith({ access_token: 'token-a', refresh_token: 'refresh-r' })
  })

  it('a 401 becomes the wrong-login sentence', async () => {
    fake.functions.invoke.mockResolvedValue({
      data: null,
      error: {
        name: 'FunctionsHttpError',
        context: new Response(JSON.stringify({ error: 'AZ_BAD_LOGIN' }), { status: 401 }),
      },
    })
    const err = await useAuthStore()
      .signIn('nobody', 'secret-123')
      .catch((e) => e)
    expect(errorKey(err)).toBe('auth.wrongLogin')
  })

  it('a 503 becomes the sign-in-unavailable sentence', async () => {
    fake.functions.invoke.mockResolvedValue({
      data: null,
      error: {
        name: 'FunctionsHttpError',
        context: new Response(JSON.stringify({ error: 'AZ_SIGN_IN_UNAVAILABLE' }), { status: 503 }),
      },
    })
    const err = await useAuthStore()
      .signIn('kofi.shop', 'secret-123')
      .catch((e) => e)
    expect(errorKey(err)).toBe('auth.signInUnavailable')
  })

  it('a connection failure becomes the no-connection sentence', async () => {
    fake.functions.invoke.mockResolvedValue({
      data: null,
      error: Object.assign(new Error('Failed to send a request to the Edge Function'), { name: 'FunctionsFetchError' }),
    })
    const err = await useAuthStore()
      .signIn('kofi.shop', 'secret-123')
      .catch((e) => e)
    expect(errorKey(err)).toBe('errors.network')
  })
})
