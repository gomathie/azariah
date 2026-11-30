import { db, type ProvisionalReceipt } from '@/lib/offline/db'

/**
 * Provisional receipts: what a trader can show or share while a sale paid now waits on this phone.
 * They never carry a number (numbers come only from the books) and always say they are provisional.
 * The real receipt is issued by the sync step (`lib/offline/sync.ts`) once the sale reaches the books.
 */

export type ProvisionalInput = Omit<ProvisionalReceipt, 'receiptOperationId' | 'documentId' | 'issueFailed' | 'createdAt'>

/** Keep it before the sale is sent, so a fast sync can never miss it. */
export async function keepProvisionalReceipt(input: ProvisionalInput): Promise<boolean> {
  try {
    await db.provisional_receipts.put({
      ...input,
      createdAt: new Date().toISOString(),
      receiptOperationId: crypto.randomUUID(),
      documentId: null,
      issueFailed: false,
    })
    return true
  } catch {
    // Storage full or blocked: the sale is still saved; there is just no provisional receipt to show.
    return false
  }
}

/** Not needed after all: the sale went straight to the books, or was not saved. */
export async function dropProvisionalReceipt(id: string): Promise<void> {
  try {
    await db.provisional_receipts.delete(id)
  } catch {
    // Nothing to clean up.
  }
}

/** One provisional receipt of this shop and this person, or null. */
export async function getProvisionalReceipt(
  id: string,
  businessId: string,
  userId: string,
): Promise<ProvisionalReceipt | null> {
  const row = await db.provisional_receipts.get(id)
  return row && row.businessId === businessId && row.userId === userId ? row : null
}

/** Whether the sale behind it is still waiting, or was refused and needs attention. */
export async function saleStatus(id: string): Promise<'waiting' | 'needs_attention' | 'sent'> {
  const op = await db.pending_operations.get(id)
  if (!op) return 'sent'
  return op.status === 'needs_attention' ? 'needs_attention' : 'waiting'
}
