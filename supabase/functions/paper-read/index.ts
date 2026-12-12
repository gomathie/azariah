// Reads a paper photo with Google Cloud Vision when the phone could not. Never posts money.
// The caller must be signed in, a member of the shop, and the shop must have the `paper` feature.
import { corsHeaders, json, userClient } from '../_shared/runtime.ts'
import { readImageWithVision } from '../_shared/vision.ts'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const MAX_BASE64 = 7_000_000

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders() })
  if (request.method !== 'POST') return json({ error: 'method' }, 405)

  let body: Record<string, unknown>
  try {
    body = await request.json()
  } catch {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }
  const { business_id, image_base64, mime_type } = body
  if (
    typeof business_id !== 'string' ||
    !UUID.test(business_id) ||
    typeof image_base64 !== 'string' ||
    image_base64.length < 32 ||
    image_base64.length > MAX_BASE64 ||
    (mime_type !== 'image/jpeg' && mime_type !== 'image/png')
  ) {
    return json({ error: 'AZ_INVALID_INPUT' }, 400)
  }

  const supabase = userClient(request)
  const { data: userData } = await supabase.auth.getUser()
  if (!userData.user) return json({ error: 'AZ_FORBIDDEN' }, 401)

  const { data: features, error } = await supabase.rpc('rpc_my_features', { p_business_id: business_id })
  if (error) {
    const code = /AZ_[A-Z_]+/.exec(error.message)?.[0] ?? 'generic'
    return json({ error: code }, code === 'AZ_FORBIDDEN' ? 403 : 400)
  }
  if (!Array.isArray(features) || !features.includes('paper')) return json({ error: 'AZ_FEATURE_OFF' }, 403)

  const key = Deno.env.get('GOOGLE_VISION_API_KEY')
  if (!key) return json({ error: 'AZ_OCR_CLOUD_OFF' }, 503)

  try {
    const { text } = await readImageWithVision(key, image_base64.replace(/\s/g, ''))
    return json({ text, chars: text.length })
  } catch {
    return json({ error: 'AZ_OCR_UNAVAILABLE' }, 502)
  }
})
