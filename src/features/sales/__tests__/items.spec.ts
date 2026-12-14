import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createSale } from '@/features/sales/api'

const sent = vi.hoisted(() => ({
  calls: [] as { name: string; params: Record<string, unknown> }[],
  kept: [] as { rpc: string; params: Record<string, unknown> }[],
  offline: false,
}))
vi.mock('@/lib/offline/save', () => ({
  browserIsOffline: () => sent.offline,
  saveForLater: async (op: { id: string; payload: { rpc: string; params: Record<string, unknown> } }) => {
    sent.kept.push(op.payload)
    return { status: 'saved_on_device', clientOperationId: op.id }
  },
}))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    sent.calls.push({ name, params })
    return { transaction_id: 'tx-1' }
  },
}))

const sale = {
  clientOperationId: '11111111-1111-4111-8111-111111111111',
  businessId: '22222222-2222-4222-8222-222222222222',
  occurredAt: '2026-12-06T10:00:00.000Z',
  amountMinor: 5000n,
  receivedMinor: 5000n,
  moneyAccountId: '33333333-3333-4333-8333-333333333333',
  contactId: null,
  categoryId: null,
  description: null,
  note: null,
}
const rice = '44444444-4444-4444-8444-444444444444'

describe('a sale and the stock it takes', () => {
  beforeEach(() => {
    sent.calls = []
    sent.kept = []
    sent.offline = false
  })

  it('sends a sale without items exactly as before', async () => {
    await createSale(sale)
    await createSale({ ...sale, items: [] })
    expect(sent.calls.map((c) => c.name)).toEqual(['rpc_create_sale', 'rpc_create_sale'])
    expect(sent.calls.every((c) => !('p_items' in c.params))).toBe(true)
  })

  it('sends the items with the sale, in one call', async () => {
    await createSale({ ...sale, items: [{ id: rice, quantity: 2 }] })
    expect(sent.calls).toHaveLength(1)
    expect(sent.calls[0]?.name).toBe('rpc_create_sale_with_items')
    expect(sent.calls[0]?.params.p_items).toEqual([{ id: rice, quantity: 2 }])
    expect(sent.calls[0]?.params.p_amount_minor).toBe(5000)
  })

  it('refuses a quantity that is not above zero before anything is sent', async () => {
    await expect(createSale({ ...sale, items: [{ id: rice, quantity: 0 }] })).rejects.toThrow(/quantity|too small|expected/i)
    expect(sent.calls).toHaveLength(0)
  })

  it('sends item lines with prices in one call, amounts as numbers', async () => {
    await createSale({
      ...sale,
      amountMinor: 73000n,
      receivedMinor: 73000n,
      lines: [
        { name: 'Rice 5 kg', quantity: 2, unitPriceMinor: 25000n, stockItemId: rice },
        { name: 'Sugar', quantity: 1, unitPriceMinor: 23000n },
      ],
    })
    expect(sent.calls).toHaveLength(1)
    expect(sent.calls[0]?.name).toBe('rpc_create_sale_with_items')
    expect(sent.calls[0]?.params.p_lines).toEqual([
      { name: 'Rice 5 kg', quantity: 2, unit_price_minor: 25000, stock_item_id: rice },
      { name: 'Sugar', quantity: 1, unit_price_minor: 23000 },
    ])
    expect(JSON.stringify(sent.calls[0]?.params)).toContain('"unit_price_minor":25000')
  })

  it('refuses lines that do not add up to the amount before anything is sent', async () => {
    await expect(
      createSale({ ...sale, lines: [{ name: 'Rice', quantity: 1, unitPriceMinor: 4000n }] }),
    ).rejects.toThrow(/lines/)
    expect(sent.calls).toHaveLength(0)
  })

  it('keeps the lines in the saved copy when the phone is offline', async () => {
    sent.offline = true
    await createSale({ ...sale, lines: [{ name: 'Rice', quantity: 2, unitPriceMinor: 2500n }] })
    expect(sent.kept).toHaveLength(1)
    expect(sent.kept[0]?.rpc).toBe('rpc_create_sale_with_items')
    expect(sent.kept[0]?.params.p_lines).toEqual([{ name: 'Rice', quantity: 2, unit_price_minor: 2500 }])
    expect(sent.calls).toHaveLength(0)
  })

  it('sends an optional prescription ref through rpc_create_sale_with_items', async () => {
    await createSale({ ...sale, prescriptionRef: 'RX-204' })
    expect(sent.calls).toHaveLength(1)
    expect(sent.calls[0]?.name).toBe('rpc_create_sale_with_items')
    expect(sent.calls[0]?.params.p_prescription_ref).toBe('RX-204')
    expect(sent.calls[0]?.params.p_items).toEqual([])
  })

  it('sends a discount through the extended function, with the amount to pay', async () => {
    await createSale({ ...sale, amountMinor: 4500n, receivedMinor: 4500n, discount: { minor: 500n, percent: 10 } })
    expect(sent.calls[0]?.name).toBe('rpc_create_sale_with_items')
    expect(sent.calls[0]?.params).toMatchObject({ p_amount_minor: 4500, p_discount_minor: 500, p_discount_percent: 10 })
  })

  it('refuses items that do not add up to the amount plus the discount', async () => {
    await expect(
      createSale({ ...sale, amountMinor: 4500n, receivedMinor: 4500n, discount: { minor: 400n, percent: null },
        lines: [{ name: 'Rice', quantity: 1, unitPriceMinor: 5000n }] }),
    ).rejects.toThrow(/lines/)
    expect(sent.calls).toHaveLength(0)
  })
})
