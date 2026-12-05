import 'fake-indexeddb/auto'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'

const reverseTransaction = vi.fn<(...args: unknown[]) => Promise<void>>()
vi.mock('@/features/daybook/api', () => ({ reverseTransaction: (...args: unknown[]) => reverseTransaction(...args) }))

import { db, type PendingOperation } from '@/lib/offline/db'
import { RpcError } from '@/lib/supabase/rpc'
import { canUndo, undoSaved } from '../undo'

const op = (status: PendingOperation['status']): PendingOperation => ({
  id: 'op-1', businessId: 'biz', userId: 'me', kind: 'sale', payload: { rpc: 'rpc_create_sale', params: {} },
  createdAt: '2026-12-05T10:00:00Z', status, attempts: 0, lastError: null,
})

describe('undo straight after saving', () => {
  beforeEach(async () => {
    setActivePinia(createPinia())
    reverseTransaction.mockReset()
    await db.pending_operations.clear()
    await db.provisional_receipts.clear()
  })

  it('is for an owner or a manager, the people who may reverse an entry', () => {
    expect(canUndo('owner')).toBe(true)
    expect(canUndo('manager')).toBe(true)
    expect(canUndo('staff')).toBe(false)
    expect(canUndo('viewer')).toBe(false)
    expect(canUndo(undefined)).toBe(false)
  })

  it('reverses a sale that is already in the books, with the reason', async () => {
    await undoSaved('biz', { transactionId: 'tx-1' }, 'Undone straight after saving')
    expect(reverseTransaction).toHaveBeenCalledWith('biz', 'tx-1', 'Undone straight after saving')
  })

  it('takes a sale that is still on the phone out of the queue, with its provisional receipt', async () => {
    await db.pending_operations.put(op('saved_on_device'))
    await db.provisional_receipts.put({ id: 'op-1' } as never)
    await undoSaved('biz', { clientOperationId: 'op-1' }, 'x')
    expect(await db.pending_operations.count()).toBe(0)
    expect(await db.provisional_receipts.count()).toBe(0)
    expect(reverseTransaction).not.toHaveBeenCalled()
  })

  it('refuses when the sale has already left the phone, and leaves the queue alone', async () => {
    await expect(undoSaved('biz', { clientOperationId: 'gone' }, 'x')).rejects.toMatchObject({ code: 'AZ_UNDO_SENT' })
    await db.pending_operations.put(op('syncing'))
    await expect(undoSaved('biz', { clientOperationId: 'op-1' }, 'x')).rejects.toBeInstanceOf(RpcError)
    expect(await db.pending_operations.count()).toBe(1)
  })
})
