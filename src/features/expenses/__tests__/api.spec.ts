import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createExpense, describeLines } from '@/features/expenses/api'

const calls = vi.hoisted(() => ({ rpc: [] as { name: string; params: Record<string, unknown> }[], saved: [] as unknown[], offline: false }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    calls.rpc.push({ name, params })
    return { transaction_id: 'tx-1', business_date: '2026-12-17', amount_minor: 1, kind: 'expense' }
  },
}))
vi.mock('@/lib/offline/save', async (original) => ({
  ...(await original<typeof import('@/lib/offline/save')>()),
  browserIsOffline: () => calls.offline,
  saveForLater: async (entry: unknown) => {
    calls.saved.push(entry)
    return { savedOnDevice: true, id: 'x' }
  },
}))

const base = {
  clientOperationId: '11111111-1111-4111-8111-111111111111',
  businessId: '22222222-2222-4222-8222-222222222222',
  occurredAt: '2026-12-17T10:00:00.000Z',
  amountMinor: 24500n,
  moneyAccountId: '33333333-3333-4333-8333-333333333333',
  categoryId: '44444444-4444-4444-8444-444444444444',
  description: 'Restock',
  note: null,
}
const milo = '55555555-5555-4555-8555-555555555555'
const lines = [
  { name: 'Milo tin', quantity: 12, unitPriceMinor: 2000n, stockItemId: milo },
  { name: 'Bags', quantity: 1, unitPriceMinor: 500n },
]

describe('saving spending with lines', () => {
  beforeEach(() => {
    calls.rpc = []
    calls.saved = []
    calls.offline = false
  })

  it('sends the lines of a stock purchase with their stock links', async () => {
    await createExpense({ ...base, lines }, 'stock')
    expect(calls.rpc[0]?.name).toBe('rpc_record_stock_purchase')
    expect(calls.rpc[0]?.params.p_lines).toEqual([
      { name: 'Milo tin', quantity: 12, unit_price_minor: 2000, stock_item_id: milo },
      { name: 'Bags', quantity: 1, unit_price_minor: 500 },
    ])
  })

  it('never sends a stock link for day-to-day spending', async () => {
    await createExpense({ ...base, lines }, 'operating')
    expect(calls.rpc[0]?.name).toBe('rpc_record_expense')
    expect(calls.rpc[0]?.params.p_lines).toEqual([
      { name: 'Milo tin', quantity: 12, unit_price_minor: 2000 },
      { name: 'Bags', quantity: 1, unit_price_minor: 500 },
    ])
  })

  it('sends no lines when there are none, as before', async () => {
    await createExpense({ ...base, amountMinor: 700n }, 'operating')
    expect('p_lines' in (calls.rpc[0]?.params ?? {})).toBe(false)
  })

  it('refuses lines that do not add up to the amount', async () => {
    await expect(createExpense({ ...base, amountMinor: 24000n, lines }, 'stock')).rejects.toThrow(/lines/)
    expect(calls.rpc).toHaveLength(0)
  })

  it('keeps the lines when saved on the phone for later', async () => {
    calls.offline = true
    await createExpense({ ...base, lines }, 'stock')
    expect(calls.rpc).toHaveLength(0)
    const entry = calls.saved[0] as { payload: { params: Record<string, unknown> } }
    expect(entry.payload.params.p_lines).toHaveLength(2)
  })
})

describe('describeLines', () => {
  it('names the items and how many', () => {
    expect(describeLines(lines)).toBe('Milo tin × 12, Bags')
  })
  it('stops at 80 characters', () => {
    expect(describeLines([{ name: 'x'.repeat(70), quantity: 1 }, { name: 'y'.repeat(30), quantity: 1 }])).toHaveLength(80)
  })
})
