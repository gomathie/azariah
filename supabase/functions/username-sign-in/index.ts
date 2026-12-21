// Signs a person in with their username and password (ADR-019). The app sends the username here; this
// function finds the account, signs in with its email on the server and returns only the session.
// Wrong username, wrong password and a locked name or connection get the same answer after similar time.
// Nothing about the person (username, email, password, tokens) is logged, and no email is ever returned.
import { createClient } from 'npm:@supabase/supabase-js@2'
import { corsHeaders, env, json, serviceClient } from '../_shared/runtime.ts'

const USERNAME = /^[a-z][a-z0-9._]{2,19}$/
const DUMMY_EMAIL = 'no-account@azaria.invalid'

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms))

/** Wait until at least 500 ms plus a 0–120 ms jitter has passed since the request started. */
async function waitToGeneric(started: number): Promise<void> {
  const target = 500 + Math.floor(Math.random() * 120)
  const wait = target - (Date.now() - started)
  if (wait > 0) await sleep(wait)
}

function badLogin(): Response {
  return json({ error: 'AZ_BAD_LOGIN' }, 401)
}

function clientIp(request: Request): string {
  const forwarded = request.headers.get('x-forwarded-for')?.split(',')[0]?.trim()
  return (
    forwarded ||
    request.headers.get('cf-connecting-ip')?.trim() ||
    request.headers.get('x-real-ip')?.trim() ||
    'unknown'
  )
}

/** No raw address is stored: the connection key is a hash of the service-role key and the address. */
async function connectionKey(ip: string): Promise<string> {
  const bytes = new TextEncoder().encode(`${env('SUPABASE_SERVICE_ROLE_KEY')}|${ip}`)
  const digest = await crypto.subtle.digest('SHA-256', bytes)
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('')
}

function authClient() {
  return createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), {
    auth: { persistSession: false, autoRefreshToken: false },
  })
}

/** One sign-in attempt that cannot succeed, so an unknown name costs about what a wrong password costs. */
async function dummySignIn(): Promise<void> {
  try {
    await authClient().auth.signInWithPassword({ email: DUMMY_EMAIL, password: crypto.randomUUID() })
  } catch {
    // Timing only.
  }
}

/** A rate limit or a dropped connection is a service problem, not a wrong password. */
function isUnavailable(error: { status?: number; code?: string; name?: string; message?: string }): boolean {
  const text = `${error.name ?? ''} ${error.code ?? ''} ${error.message ?? ''}`
  return (
    error.status === 429 ||
    error.status === 0 ||
    /over_request_rate_limit|over_request|rate.?limit|AuthRetryableFetchError|fetch|network|ECONN|ETIMEDOUT|timeout/i.test(
      text,
    )
  )
}

Deno.serve(async (request) => {
  const started = Date.now()
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders() })
  if (request.method !== 'POST') return json({ error: 'method' }, 405)

  let body: Record<string, unknown>
  try {
    body = await request.json()
  } catch {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }
  if (!body || typeof body !== 'object') return json({ error: 'AZ_INVALID_INPUT' }, 400)
  const { username, password } = body
  if (typeof username !== 'string' || typeof password !== 'string') {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }
  const vName = username.trim().toLowerCase()
  if (!vName || username.length > 40 || password.length === 0 || password.length > 200) {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }

  // A name outside the rules is treated like an unknown name, so it gets the same time and answer.
  const service = serviceClient()
  const ip = clientIp(request)
  const key = await connectionKey(ip)
  const gate = await service.rpc('username_sign_in_gate', { p_username: vName, p_connection_key: key })
  if (gate.error) return json({ error: 'AZ_SIGN_IN_UNAVAILABLE' }, 503)

  const gateResult = gate.data as { allowed?: boolean; reason?: string; attempt?: number; connection?: number } | null
  if (!gateResult?.allowed) {
    if (gateResult?.reason === 'busy') return json({ error: 'AZ_SIGN_IN_UNAVAILABLE' }, 503)
    await waitToGeneric(started)
    return badLogin()
  }

  let signInEmail: string | null = null
  if (USERNAME.test(vName)) {
    const found = await service.rpc('username_find', { p_username: vName })
    if (found.error) return json({ error: 'AZ_SIGN_IN_UNAVAILABLE' }, 503)
    const userId = found.data as string | null
    if (userId) {
      const user = await service.auth.admin.getUserById(userId)
      signInEmail = user.data?.user?.email ?? null
      if (user.error) signInEmail = null
    }
  }
  if (!signInEmail) {
    await dummySignIn()
    await waitToGeneric(started)
    return badLogin()
  }

  // Optional per-person limiting: a new-style secret API key with Supabase IP address forwarding on.
  // The header passes the end-user address so Supabase Auth counts tries per phone or computer, not for
  // the function as a whole. The gates above stay active in both paths.
  const forwardingKey = Deno.env.get('USERNAME_SIGN_IN_SECRET_KEY')
  const signIn =
    forwardingKey && forwardingKey.startsWith('sb_secret_')
      ? createClient(env('SUPABASE_URL'), forwardingKey, {
          auth: { persistSession: false, autoRefreshToken: false },
          global: { headers: { 'sb-forwarded-for': ip } },
        })
      : authClient()

  const { data, error } = await signIn.auth.signInWithPassword({ email: signInEmail, password })
  if (error) {
    if (isUnavailable(error)) return json({ error: 'AZ_SIGN_IN_UNAVAILABLE' }, 503)
    await waitToGeneric(started)
    return badLogin()
  }
  if (!data?.session) {
    await waitToGeneric(started)
    return badLogin()
  }

  // Best effort: the rows only guard future tries, so a failed cleanup must not fail a good sign-in.
  try {
    await service.rpc('username_sign_in_ok', {
      p_attempt: gateResult.attempt,
      p_connection: gateResult.connection,
    })
  } catch {
    // Ignored on purpose.
  }
  return json({ session: data.session }, 200)
})
