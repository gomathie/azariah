import { saveForLater, browserIsOffline, type SavedOnDevice } from '@/lib/offline/save'
import { callRpc, RpcError } from '@/lib/supabase/rpc'
import { ExpenseInput } from '@/types/schemas'
import type { SaleLine } from '@/features/sales/lines'
import { minorForRpc } from '@/utils/money'

export interface ExpenseResult {
  transaction_id: string
  business_date: string
  amount_minor: number
  kind: string
}

export type ExpenseOutcome = ExpenseResult | SavedOnDevice
export type ExpenseKind = 'operating' | 'stock'

/** "What was it for?": at least this many characters on the full form. */
export const MIN_DESCRIPTION = 2
export const MAX_DESCRIPTION = 80

export async function createExpense(input: ExpenseInput, kind: ExpenseKind): Promise<ExpenseOutcome> {
  const parsed = ExpenseInput.parse({
    ...input,
    clientOperationId: input.clientOperationId || crypto.randomUUID(),
  })
  const name = kind === 'stock' ? 'rpc_record_stock_purchase' : 'rpc_record_expense'
  let params: Record<string, unknown>
  try {
    params = {
      p_client_operation_id: parsed.clientOperationId,
      p_business_id: parsed.businessId,
      p_occurred_at: parsed.occurredAt,
      p_amount_minor: minorForRpc(parsed.amountMinor),
      p_money_account_id: parsed.moneyAccountId,
      p_category_id: parsed.categoryId,
      p_supplier_id: parsed.supplierId ?? null,
      p_description: parsed.description,
      p_note: parsed.note,
    }
    const lines = (parsed.lines ?? []).map((line) => ({
      name: line.name,
      quantity: line.quantity,
      unit_price_minor: minorForRpc(line.unitPriceMinor),
      // Only a stock purchase adds to the shelf; day-to-day spending never sends a stock link.
      ...(kind === 'stock' && line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
    }))
    if (lines.length > 0) params.p_lines = lines
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
  const keep = () =>
    saveForLater({
      id: parsed.clientOperationId,
      businessId: parsed.businessId,
      kind: 'expense',
      payload: { rpc: name, params },
    })
  if (browserIsOffline()) return keep()
  try {
    return await callRpc<ExpenseResult>(name, params)
  } catch (error) {
    if (error instanceof RpcError && error.code === 'network') return keep()
    throw error
  }
}

/** The description the lines give when nobody typed one: "Milo tin × 12, Bags". */
export function describeLines(lines: readonly Pick<SaleLine, 'name' | 'quantity'>[]): string {
  return lines
    .filter((l) => l.name.trim())
    .map((l) => (l.quantity === 1 ? l.name.trim() : `${l.name.trim()} × ${l.quantity}`))
    .join(', ')
    .slice(0, MAX_DESCRIPTION)
}

export interface ExpenseLine {
  name: string
  quantity: number
  unit_price_minor: number
  line_minor: number
  stock_item_id: string | null
}

export const expenseLines = (businessId: string, transactionId: string) =>
  callRpc<ExpenseLine[]>('rpc_expense_lines', { p_business_id: businessId, p_transaction_id: transactionId })

export interface RecentDescription {
  description: string
  kind: 'expense' | 'stock_purchase'
  category_id: string | null
  money_account_id: string | null
  at: string
}

export const recentDescriptions = (businessId: string) =>
  callRpc<RecentDescription[]>('rpc_recent_expense_descriptions', { p_business_id: businessId })

/** A spending entry with the same amount and words saved in the last hour, so the form can ask first. */
export const possibleDouble = (businessId: string, amountMinor: bigint, description: string) =>
  callRpc<{ found: boolean; at: string | null }>('rpc_possible_double_expense', {
    p_business_id: businessId,
    p_amount_minor: minorForRpc(amountMinor),
    p_description: description,
  })
