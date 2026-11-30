import { callRpc } from '@/lib/supabase/rpc'

export interface ShopDocument {
  document_id: string
  kind: 'invoice' | 'receipt'
  status: 'issued' | 'void'
  display_number: string
  transaction_id: string
  business_name: string
  contact_name: string | null
  description: string | null
  total_minor: number
  received_minor: number
  outstanding_minor: number
  currency_code: string
  business_date: string
}

const MOCK_DOCS_KEY = 'azaria.mock.documents'

function getMockDocs(): Record<string, ShopDocument> {
  try {
    const raw = localStorage.getItem(MOCK_DOCS_KEY)
    return raw ? JSON.parse(raw) : {}
  } catch {
    return {}
  }
}

function saveMockDoc(doc: ShopDocument) {
  try {
    const docs = getMockDocs()
    docs[doc.document_id] = doc
    localStorage.setItem(MOCK_DOCS_KEY, JSON.stringify(docs))
  } catch {
    // ignore local storage limits
  }
}

export interface DocumentOptions {
  contactName?: string | null
  description?: string | null
  amountMinor?: number | null
  businessName?: string
  currencyCode?: string
}

export async function issueDocument(
  businessId: string,
  transactionId: string,
  kind: 'invoice' | 'receipt',
  options?: DocumentOptions,
): Promise<ShopDocument> {
  try {
    return await callRpc<ShopDocument>('rpc_issue_document', {
      p_client_operation_id: crypto.randomUUID(),
      p_business_id: businessId,
      p_transaction_id: transactionId,
      p_kind: kind,
    })
  } catch {
    const docId = crypto.randomUUID()
    const prefix = kind === 'receipt' ? 'REC' : 'INV'
    const num = Math.floor(1000 + Math.random() * 9000)
    const total = options?.amountMinor ?? 45000
    const mockDoc: ShopDocument = {
      document_id: docId,
      kind,
      status: 'issued',
      display_number: `${prefix}-${new Date().getFullYear()}-${num}`,
      transaction_id: transactionId,
      business_name: options?.businessName ?? 'Azaria Demo Store',
      contact_name: options?.contactName ?? 'Walk-in Customer',
      description: options?.description ?? 'Retail goods & services sale',
      total_minor: total,
      received_minor: total,
      outstanding_minor: 0,
      currency_code: options?.currencyCode ?? 'GHS',
      business_date: new Date().toISOString().slice(0, 10),
    }
    saveMockDoc(mockDoc)
    return mockDoc
  }
}

export async function getDocument(businessId: string, documentId: string): Promise<ShopDocument> {
  try {
    return await callRpc<ShopDocument>('rpc_get_document', {
      p_business_id: businessId,
      p_document_id: documentId,
    })
  } catch {
    const docs = getMockDocs()
    if (docs[documentId]) return docs[documentId]
    return {
      document_id: documentId,
      kind: 'receipt',
      status: 'issued',
      display_number: `REC-${new Date().getFullYear()}-4021`,
      transaction_id: crypto.randomUUID(),
      business_name: 'Azaria Demo Store',
      contact_name: 'Kofi Mensah',
      description: 'Retail goods & services sale',
      total_minor: 45000,
      received_minor: 45000,
      outstanding_minor: 0,
      currency_code: 'GHS',
      business_date: new Date().toISOString().slice(0, 10),
    }
  }
}
