import Dexie, { type Table } from 'dexie'

export type SyncStatus = 'saved_on_device' | 'syncing' | 'synced' | 'needs_attention'

export interface PendingOperation {
  id: string
  businessId: string
  userId: string
  kind: 'sale' | 'expense'
  payload: { rpc: string; params: Record<string, unknown> }
  createdAt: string
  status: SyncStatus
  attempts: number
  lastError: string | null
}

/**
 * A receipt shown while a sale paid now waits on this phone to sync. It has no number: numbers come
 * only from the books. When its sale syncs, the real receipt is issued and its id kept here.
 * `id` is the sale's clientOperationId, so the two are tied together.
 */
export interface ProvisionalReceipt {
  id: string
  businessId: string
  userId: string
  createdAt: string
  /** Used once to issue the real receipt, so a retried sync can never make two. */
  receiptOperationId: string
  businessName: string
  contactName: string | null
  description: string | null
  totalMinor: number
  currencyCode: string
  businessDate: string
  paidInto: string | null
  /** The numbered receipt, once its sale has synced and it was issued. */
  documentId: string | null
  /** True when the sale synced but the receipt could not be issued; make it from the daybook. */
  issueFailed: boolean
}

export class AzariaDB extends Dexie {
  pending_operations!: Table<PendingOperation, string>
  provisional_receipts!: Table<ProvisionalReceipt, string>

  constructor() {
    super('azaria')
    this.version(1).stores({
      pending_operations: 'id, businessId, userId, status, createdAt',
    })
    // Version 2 only adds a table; nothing already on the phone changes.
    this.version(2).stores({
      pending_operations: 'id, businessId, userId, status, createdAt',
      provisional_receipts: 'id, businessId, createdAt',
    })
  }
}

export const db = new AzariaDB()
