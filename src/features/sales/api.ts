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

/** Words to tap under "What did you sell?": recent sales first, then stock; at most eight. */
export const saleSuggestions = (businessId: string) =>
  callRpc<string[]>('rpc_sale_suggestions', { p_business_id: businessId })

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

/** A saved sale as the change form needs it (rpc_get_sale_for_change), and whether it may be changed. */
export interface SaleForChange {
  transaction_id: string
  occurred_at: string
  amount_minor: number
  received_minor: number
  money_account_id: string | null
  contact_id: string | null
  category_id: string | null
  description: string | null
  note: string | null
  prescription_ref: string | null
  lines: { name: string; quantity: number; unit_price_minor: number; stock_item_id: string | null }[]
  discount: { subtotal_minor: number; discount_minor: number; percent: number | null } | null
  /** Why it may not be changed: not a sale, already undone, or a later payment or deposit applied to it. */
  blocked: null | 'not_sale' | 'reversed' | 'has_payments'
}

export function getSaleForChange(businessId: string, transactionId: string) {
  return callRpc<SaleForChange>('rpc_get_sale_for_change', { p_business_id: businessId, p_transaction_id: transactionId })
}

export interface CorrectionResult extends SaleResult {
  replaces_transaction_id: string
  reversal_transaction_id: string
}

/**
 * Replaces a saved sale with a corrected one, in one step (design 2026-12-14-change-sale-design.md). Owner or
 * manager; needs a connection (it is never queued). A retry with the same operation id changes nothing.
 */
export async function correctSale(transactionId: string, reason: string, input: SaleInput): Promise<CorrectionResult> {
  const parsed = SaleInput.parse(input)
  let params: Record<string, unknown>
  try {
    params = {
      p_client_operation_id: parsed.clientOperationId,
      p_business_id: parsed.businessId,
      p_transaction_id: transactionId,
      p_reason: reason,
      p_occurred_at: parsed.occurredAt,
      p_amount_minor: minorForRpc(parsed.amountMinor),
      p_received_minor: minorForRpc(parsed.receivedMinor),
      p_money_account_id: parsed.moneyAccountId,
      p_contact_id: parsed.contactId,
      p_category_id: parsed.categoryId,
      p_description: parsed.description,
      p_note: parsed.note,
      p_lines: (parsed.lines ?? []).map((line) => ({
        name: line.name,
        quantity: line.quantity,
        unit_price_minor: minorForRpc(line.unitPriceMinor),
        ...(line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
      })),
      p_prescription_ref: parsed.prescriptionRef?.trim() || null,
      p_discount_minor: parsed.discount ? minorForRpc(parsed.discount.minor) : null,
      p_discount_percent: parsed.discount?.percent ?? null,
    }
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
  return callRpc<CorrectionResult>('rpc_correct_sale', params)
}
