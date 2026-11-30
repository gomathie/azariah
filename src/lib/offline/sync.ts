import { RpcError } from '@/lib/supabase/rpc'
import { db, type PendingOperation } from './db'
import { listPending } from './queue'

export interface SyncReport {
  synced: number
  kept: number
  needsAttention: number
}

type RpcCaller = (name: string, params: Record<string, unknown>) => Promise<unknown>

/** Send saved operations in the order they were entered. A successful reply, including a replay, removes the row. */
export async function syncAll(opts: { userId: string }, rpc: RpcCaller): Promise<SyncReport> {
  const report: SyncReport = { synced: 0, kept: 0, needsAttention: 0 }
  const ops = await listPending()
  for (const op of ops) {
    if (op.userId !== opts.userId) {
      await flag(op, 'needs_attention', 'different user')
      report.needsAttention += 1
      continue
    }
    await db.pending_operations.update(op.id, { status: 'syncing' })
    let result: unknown
    try {
      result = await rpc(op.payload.rpc, op.payload.params)
      await db.pending_operations.delete(op.id)
      report.synced += 1
    } catch (error) {
      if (error instanceof RpcError && error.code !== 'network') {
        await flag(op, 'needs_attention', error.code)
        report.needsAttention += 1
      } else {
        await db.pending_operations.update(op.id, {
          status: 'saved_on_device',
          attempts: op.attempts + 1,
          lastError: error instanceof Error ? error.message : 'network',
        })
        report.kept += 1
      }
      continue
    }
    await issueProvisionalReceipt(op, result, rpc)
  }
  return report
}

/**
 * The sale behind a provisional receipt has just reached the books: issue its real, numbered
 * receipt. A failure here never undoes the sale; the receipt can then be made from the daybook.
 */
async function issueProvisionalReceipt(op: PendingOperation, result: unknown, rpc: RpcCaller) {
  const provisional = await db.provisional_receipts.get(op.id)
  if (!provisional || provisional.documentId) return
  const transactionId = (result as { transaction_id?: unknown } | null)?.transaction_id
  if (typeof transactionId !== 'string') {
    await db.provisional_receipts.update(op.id, { issueFailed: true })
    return
  }
  try {
    const paper = (await rpc('rpc_issue_document', {
      p_client_operation_id: provisional.receiptOperationId,
      p_business_id: op.businessId,
      p_transaction_id: transactionId,
      p_kind: 'receipt',
    })) as { document_id?: unknown } | null
    if (typeof paper?.document_id !== 'string') throw new Error('no document id')
    await db.provisional_receipts.update(op.id, { documentId: paper.document_id, issueFailed: false })
  } catch {
    await db.provisional_receipts.update(op.id, { issueFailed: true })
  }
}

async function flag(op: PendingOperation, status: PendingOperation['status'], lastError: string) {
  await db.pending_operations.update(op.id, { status, lastError, attempts: op.attempts + 1 })
}
