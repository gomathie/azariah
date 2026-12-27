import { callRpc } from '@/lib/supabase/rpc'

export interface ShopDocument {
  document_id: string
  kind: 'invoice' | 'receipt'
  status: 'issued' | 'void'
  display_number: string
  transaction_id: string
  business_name: string
  /** The shop's phone today (set in Business settings), or null. */
  business_phone?: string | null
  contact_name: string | null
  description: string | null
  total_minor: number
  received_minor: number
  outstanding_minor: number
  currency_code: string
  business_date: string
  /** Accounts the money went into for this entry, e.g. "Mobile Money"; null when nothing was paid. */
  paid_into?: string | null
  /** What was sold, line by line (ADR-018); empty or missing for a sale without lines. */
  lines?: DocumentLine[]
  /** Where to pay, for an invoice whose shop has filled in How customers pay you; null otherwise. */
  pay_to?: PayTo | null
  /** One discount on the whole sale (Azaria Premium), or null. total_minor is already after it. */
  discount?: { subtotal_minor: number; discount_minor: number; percent: number | string | null } | null
  /** The shop's own logo and colour, when the team has switched branding on for it (ADR-015). */
  branding?: { logo: string | null; colour: string | null; hide_footer: boolean } | null
}

/** The shop's bank and Mobile Money details as printed on an invoice. */
export interface PayTo {
  bank_name: string | null
  account_name: string | null
  account_number: string | null
  bank_branch: string | null
  momo_number: string | null
  momo_name: string | null
}

export interface DocumentLine {
  name: string
  quantity: number
  unit_price_minor: number
  line_minor: number
}

export async function issueDocument(
  businessId: string,
  transactionId: string,
  kind: 'invoice' | 'receipt',
  contactId: string | null = null,
): Promise<ShopDocument> {
  return callRpc<ShopDocument>('rpc_issue_document', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_transaction_id: transactionId,
    p_kind: kind,
    p_contact_id: contactId,
  })
}

export async function getDocument(businessId: string, documentId: string): Promise<ShopDocument> {
  return callRpc<ShopDocument>('rpc_get_document', {
    p_business_id: businessId,
    p_document_id: documentId,
  })
}

export type DocumentFilter = 'all' | 'unpaid' | 'paid'

/** One line of the Invoices or Receipts list. */
export interface DocumentRow {
  id: string
  status: 'issued' | 'void'
  display_number: string
  contact_name: string | null
  total_minor: number
  /** Still owed on the sale today; the document itself keeps the figures it was made with. */
  left_minor: number
  business_date: string
  created_at: string
}

/** Newest first. Pass the last row of a page as `after` to get the next one. */
export async function listDocuments(opts: {
  businessId: string
  kind: 'invoice' | 'receipt'
  filter?: DocumentFilter
  search?: string
  after?: DocumentRow
}): Promise<{ rows: DocumentRow[]; more: boolean }> {
  const { businessId, kind, filter = 'all', search = '', after } = opts
  return callRpc<{ rows: DocumentRow[]; more: boolean }>('rpc_list_documents', {
    p_business_id: businessId,
    p_kind: kind,
    p_filter: filter,
    p_search: search.trim() || null,
    p_cursor: after ? { business_date: after.business_date, created_at: after.created_at, id: after.id } : null,
  })
}

/** The active share link code of a document, or null when it is not shared. */
export async function getDocumentShare(businessId: string, documentId: string): Promise<string | null> {
  const data = await callRpc<{ token: string | null }>('rpc_get_document_share', {
    p_business_id: businessId,
    p_document_id: documentId,
  })
  return data?.token ?? null
}

/** Makes (or returns) the share link of a document. Needs Azaria Plus; the database checks. */
export async function shareDocument(businessId: string, documentId: string): Promise<string> {
  const data = await callRpc<{ token: string }>('rpc_share_document', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_document_id: documentId,
  })
  return data.token
}

/** Turns a document's share link off. The old link never works again. */
export async function stopSharingDocument(businessId: string, documentId: string): Promise<void> {
  await callRpc('rpc_stop_sharing_document', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_document_id: documentId,
  })
}

/** What a customer sees through a link. Null when the link is not active. Works without signing in. */
export async function getSharedDocument(token: string): Promise<Omit<ShopDocument, 'document_id' | 'transaction_id'> | null> {
  return callRpc<Omit<ShopDocument, 'document_id' | 'transaction_id'> | null>('public_get_shared_document', {
    p_token: token,
  })
}

/** The full web address of a share link, on this site. */
export function shareUrl(token: string): string {
  return `${window.location.origin}/r/${token}`
}
