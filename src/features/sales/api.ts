import { saveForLater, browserIsOffline, type SavedOnDevice } from '@/lib/offline/save'
import { callRpc, RpcError } from '@/lib/supabase/rpc'
import { SaleInput } from '@/types/schemas'
import { minorForRpc } from '@/utils/money'

export interface SaleResult {
  transaction_id: string
  receivable_id: string | null
  business_date: string
  amount_minor: number
  received_minor: number
  credit_minor: number
}

export type SaleOutcome = SaleResult | SavedOnDevice

export async function createSale(input: SaleInput): Promise<SaleOutcome> {
  const parsed = SaleInput.parse({
    ...input,
    clientOperationId: input.clientOperationId || crypto.randomUUID(),
  })
  let params: Record<string, unknown>
  try {
    params = {
      p_client_operation_id: parsed.clientOperationId,
      p_business_id: parsed.businessId,
      p_occurred_at: parsed.occurredAt,
      p_amount_minor: minorForRpc(parsed.amountMinor),
      p_received_minor: minorForRpc(parsed.receivedMinor),
      p_money_account_id: parsed.moneyAccountId,
      p_contact_id: parsed.contactId,
      p_category_id: parsed.categoryId,
      p_description: parsed.description,
      p_note: parsed.note,
    }
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
  // A sale that names stock items, item lines, a discount or a prescription ref goes through the extended function.
  // A plain sale is sent via rpc_create_sale exactly as before.
  const items = parsed.items ?? []
  const rx = parsed.prescriptionRef?.trim() || null
  let lines: Record<string, unknown>[] = []
  try {
    lines = (parsed.lines ?? []).map((line) => ({
      name: line.name,
      quantity: line.quantity,
      unit_price_minor: minorForRpc(line.unitPriceMinor),
      ...(line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
    }))
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
  const discount = parsed.discount ?? null
  const extended = items.length > 0 || lines.length > 0 || rx !== null || discount !== null
  const rpc = extended ? 'rpc_create_sale_with_items' : 'rpc_create_sale'
  if (extended) {
    params.p_items = items
    if (rx) params.p_prescription_ref = rx
    if (lines.length > 0) params.p_lines = lines
    if (discount) {
      params.p_discount_minor = minorForRpc(discount.minor)
      if (discount.percent !== null) params.p_discount_percent = discount.percent
    }
  }
  const keep = () =>
    saveForLater({
      id: parsed.clientOperationId,
      businessId: parsed.businessId,
      kind: 'sale',
      payload: { rpc, params },
    })
  if (browserIsOffline()) return keep()
  try {
    return await callRpc<SaleResult>(rpc, params)
  } catch (error) {
    if (error instanceof RpcError && error.code === 'network') return keep()
    throw error
  }
}
