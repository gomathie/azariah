import { callRpc } from '@/lib/supabase/rpc'
import { getSupabase } from '@/lib/supabase/client'
import { minorForRpc } from '@/utils/money'

/** Supplier debts. Owed amounts and balances are worked out by the database (ADR-003). Needs a connection. */
export interface SupplierRow {
  id: string
  name: string
  owed_minor: number
  /** Paid ahead: held for this supplier and used on the next purchase on credit. */
  ahead_minor?: number
}

export interface SupplierLine {
  date: string
  kind: string
  description: string | null
  added_minor: number
  paid_minor: number
  balance_minor: number
  transaction_id: string
}

export const listSuppliers = (businessId: string) =>
  callRpc<{ total_minor: number; ahead_minor?: number; suppliers: SupplierRow[] }>('rpc_list_suppliers', { p_business_id: businessId })

export const getSupplier = (businessId: string, supplierId: string) =>
  callRpc<{ name: string; owed_minor: number; ahead_minor?: number; lines: SupplierLine[] }>('rpc_get_supplier', {
    p_business_id: businessId,
    p_contact_id: supplierId,
  })

/** Spending bought on credit, fully or partly. */
export const recordSpendOnCredit = (businessId: string, kind: 'expense' | 'stock_purchase', entry: Record<string, unknown>) =>
  callRpc<{ transaction_id: string }>('rpc_record_spend_on_credit', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_kind: kind,
    p_entry: entry,
  })

export const paySupplier = (input: {
  businessId: string
  /** An existing supplier, or null with a name for one not yet on the list. */
  supplierId: string | null
  supplierName?: string
  occurredAt: string
  amountMinor: bigint
  accountId: string
  note: string | null
}) =>
  callRpc<{ transaction_id: string }>('rpc_pay_supplier', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: input.businessId,
    p_occurred_at: input.occurredAt,
    p_contact_id: input.supplierId,
    p_amount_minor: minorForRpc(input.amountMinor),
    p_money_account_id: input.accountId,
    p_note: input.note,
    p_supplier_name: input.supplierName ?? null,
  })

/** True when this spending entry was bought on credit, so it is undone and entered again rather than edited. */
export async function boughtOnCredit(businessId: string, transactionId: string): Promise<boolean> {
  const { data, error } = await getSupabase()
    .from('payables')
    .select('id')
    .eq('business_id', businessId)
    .eq('transaction_id', transactionId)
    .maybeSingle()
  return !error && !!data
}
