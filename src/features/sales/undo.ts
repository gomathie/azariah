import { reverseTransaction } from '@/features/daybook/api'
import { db } from '@/lib/offline/db'
import { RpcError } from '@/lib/supabase/rpc'
import { useSyncStore } from '@/stores/sync'

/**
 * Undo straight after saving. A sale already in the books is reversed with the same function
 * the daybook uses, so nothing is ever deleted; a sale still waiting on this phone is simply
 * taken out of the queue, because the books never saw it.
 *
 * Only an owner or a manager may undo, the same people who may reverse an entry in the daybook.
 */

export type UndoTarget = { transactionId: string } | { clientOperationId: string }

export const canUndo = (role: string | null | undefined) => role === 'owner' || role === 'manager'

export async function undoSaved(businessId: string, target: UndoTarget, reason: string): Promise<void> {
  if ('transactionId' in target) {
    await reverseTransaction(businessId, target.transactionId, reason)
    return
  }
  const op = await db.pending_operations.get(target.clientOperationId)
  // Gone or on its way means the books have it (or are getting it): it must be reversed there.
  if (!op || op.status === 'syncing' || op.status === 'synced') throw new RpcError('AZ_UNDO_SENT', 'already sent')
  await db.transaction('rw', db.pending_operations, db.provisional_receipts, async () => {
    await db.pending_operations.delete(op.id)
    await db.provisional_receipts.delete(op.id)
  })
  await useSyncStore().refresh().catch(() => undefined)
}
