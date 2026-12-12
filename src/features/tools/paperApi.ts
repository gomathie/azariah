import { callRpc, RpcError, type AzariaErrorCode } from '@/lib/supabase/rpc'
import { getSupabase } from '@/lib/supabase/client'

export interface PaperAttachment {
  attachment_id: string
  storage_path: string
  bucket: string
  mime_type: string
  size_bytes: number
  transaction_id?: string | null
  created_at?: string
}

const op = () => crypto.randomUUID()

export async function createAttachment(
  businessId: string,
  mimeType: string,
  sizeBytes: number,
  transactionId: string | null = null,
): Promise<PaperAttachment> {
  return callRpc<PaperAttachment>('rpc_create_attachment', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_mime_type: mimeType,
    p_size_bytes: sizeBytes,
    p_transaction_id: transactionId,
  })
}

export async function linkAttachment(
  businessId: string,
  attachmentId: string,
  transactionId: string,
): Promise<PaperAttachment> {
  return callRpc<PaperAttachment>('rpc_link_attachment', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_attachment_id: attachmentId,
    p_transaction_id: transactionId,
  })
}

export async function listAttachments(businessId: string, transactionId: string): Promise<PaperAttachment[]> {
  const list = await callRpc<PaperAttachment[] | null>('rpc_list_attachments', {
    p_business_id: businessId,
    p_transaction_id: transactionId,
  })
  return list ?? []
}

/** Upload the shrunk photo to the private papers bucket at the path the RPC gave. */
export async function uploadPaperBlob(path: string, blob: Blob, mimeType: string): Promise<void> {
  const { error } = await getSupabase().storage.from('papers').upload(path, blob, {
    contentType: mimeType,
    upsert: true,
  })
  if (error) throw error
}

/** Short-lived URL so the daybook can show the photo. */
export async function signedPaperUrl(path: string, seconds = 120): Promise<string | null> {
  const { data, error } = await getSupabase().storage.from('papers').createSignedUrl(path, seconds)
  if (error || !data?.signedUrl) return null
  return data.signedUrl
}

/** Create metadata, upload the file, optionally already linked to a transaction. */
export async function savePaperPhoto(
  businessId: string,
  blob: Blob,
  mimeType: string,
  transactionId: string | null = null,
): Promise<PaperAttachment> {
  const meta = await createAttachment(businessId, mimeType, blob.size, transactionId)
  await uploadPaperBlob(meta.storage_path, blob, mimeType)
  return meta
}

/** Calls paper-read. A missing key or a failed read is not shown as the function's own text. */
async function callPaperRead(body: Record<string, unknown>): Promise<{ text: string }> {
  const { data, error } = await getSupabase().functions.invoke('paper-read', { body })
  if (!error) return data as { text: string }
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

function blobToBase64(blob: Blob): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => {
      const result = String(reader.result ?? '')
      const comma = result.indexOf(',')
      resolve(comma >= 0 ? result.slice(comma + 1) : result)
    }
    reader.onerror = () => reject(reader.error ?? new Error('read'))
    reader.readAsDataURL(blob)
  })
}

/**
 * Ask the server to read the photo (handwriting and faint print).
 * The Google key never reaches this phone. Returns empty text when the cloud reader is off.
 */
export async function readPaperInCloud(
  businessId: string,
  blob: Blob,
  mimeType: 'image/jpeg' | 'image/png',
): Promise<string> {
  const image_base64 = await blobToBase64(blob)
  try {
    const { text } = await callPaperRead({
      business_id: businessId,
      image_base64,
      mime_type: mimeType,
    })
    return (text ?? '').trim()
  } catch (e) {
    if (e instanceof RpcError && (e.code === 'AZ_OCR_CLOUD_OFF' || e.code === 'AZ_OCR_UNAVAILABLE')) {
      return ''
    }
    throw e
  }
}
