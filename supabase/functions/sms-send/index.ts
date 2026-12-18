// Sends one debt reminder by SMS for a Premium shop (ADR-015). The person tapped Send; nothing is sent on a schedule.
// Body: {action:'status', business_id} or {action:'send', business_id, contact_id, client_operation_id, lang}.
// The slot is reserved as the signed-in person (membership, Premium, phone and the 50 a month are checked in SQL),
// the text is composed here from the database's figures, and the answer is recorded with the service role.
import { corsHeaders, json, serviceClient, userClient } from '../_shared/runtime.ts'
import { sendSms, smsConfigured, smsSettings } from '../_shared/sms.ts'
import { composeSms, formatSmsMoney } from '../_shared/smsText.ts'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const codeOf = (message: string) => /AZ_[A-Z_]+/.exec(message)?.[0] ?? 'generic'

interface Reserved {
  state: 'reserved' | 'sent' | 'maybe_sent'
  id?: string
  phone?: string
  name?: string
  amount_minor?: number
  currency_code?: string
  shop?: string
  momo_number?: string | null
  token?: string
  used: number
  limit: number
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders() })
  if (request.method !== 'POST') return json({ error: 'method' }, 405)

  let body: Record<string, unknown>
  try {
    body = await request.json()
  } catch {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }
  const { action, business_id } = body
  if ((action !== 'status' && action !== 'send') || typeof business_id !== 'string' || !UUID.test(business_id)) {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }

  const supabase = userClient(request)
  const { data: userData } = await supabase.auth.getUser()
  if (!userData.user) return json({ error: 'AZ_FORBIDDEN' }, 401)

  const settings = smsSettings()

  if (action === 'status') {
    const { data, error } = await supabase.rpc('rpc_sms_allowance', { p_business_id: business_id })
    if (error) return json({ error: codeOf(error.message) }, 403)
    return json({ configured: smsConfigured(settings), ...(data as { used: number; limit: number }) })
  }

  const { contact_id, client_operation_id, lang } = body
  if (typeof contact_id !== 'string' || !UUID.test(contact_id) || typeof client_operation_id !== 'string' || !UUID.test(client_operation_id)) {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }
  if (!smsConfigured(settings)) return json({ error: 'AZ_SMS_OFF' }, 503)

  const { data, error } = await supabase.rpc('rpc_sms_reserve', {
    p_client_operation_id: client_operation_id,
    p_business_id: business_id,
    p_contact_id: contact_id,
  })
  if (error) {
    const code = codeOf(error.message)
    return json({ error: code }, code === 'AZ_FORBIDDEN' ? 403 : 400)
  }
  const reserved = data as Reserved
  if (reserved.state !== 'reserved') return json({ state: reserved.state, used: reserved.used, limit: reserved.limit })

  const appUrl = Deno.env.get('APP_URL')?.replace(/\/+$/, '') ?? ''
  const text = composeSms({
    lang: typeof lang === 'string' ? lang : 'en',
    name: reserved.name ?? '',
    amount: formatSmsMoney(Number(reserved.amount_minor ?? 0), reserved.currency_code ?? ''),
    shop: reserved.shop ?? '',
    link: `${appUrl}/c/${reserved.token}`,
    momoNumber: reserved.momo_number,
  })

  const sent = await sendSms(settings, reserved.phone ?? '', text)
  if (!sent.ok && !sent.sure) {
    // Leave the row as sending: a repeat answers maybe_sent and nothing goes out twice.
    return json({ state: 'maybe_sent', used: reserved.used, limit: reserved.limit })
  }
  const { data: finished, error: finishError } = await serviceClient().rpc('sms_finish', {
    p_id: reserved.id,
    p_status: sent.ok ? 'sent' : 'failed',
    p_provider: sent.ok ? sent.provider : null,
    p_ref: sent.ok ? sent.ref : null,
    p_body: text,
  })
  if (finishError) {
    // The provider answered but the record failed: the row stays sending, so a repeat sends nothing.
    return json({ state: sent.ok ? 'sent' : 'maybe_sent', used: reserved.used, limit: reserved.limit })
  }
  const result = finished as { state: string; used: number; limit: number }
  if (result.state === 'failed') return json({ error: 'AZ_SMS_FAILED', used: result.used, limit: result.limit }, 502)
  return json(result)
})
