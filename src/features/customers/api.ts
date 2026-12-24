import { getSupabase } from '@/lib/supabase/client'
import { callRpc, RpcError } from '@/lib/supabase/rpc'
import { CollectionInput } from '@/types/schemas'
import { minorForRpc } from '@/utils/money'

export interface CollectionResult {
  transaction_id: string
  business_date: string
  amount_minor: number
  contact_id: string
  outstanding_minor: number
}

export interface StatementRow {
  /** Missing on a database without the account book. */
  transaction_id?: string
  date: string
  kind: string
  description: string
  debit_minor: number
  credit_minor: number
  balance_minor: number
}

export async function recordCollection(input: CollectionInput): Promise<CollectionResult> {
  const parsed = CollectionInput.parse({
    ...input,
    clientOperationId: input.clientOperationId || crypto.randomUUID(),
  })
  try {
    return await callRpc<CollectionResult>('rpc_record_collection', {
      p_client_operation_id: parsed.clientOperationId,
      p_business_id: parsed.businessId,
      p_occurred_at: parsed.occurredAt,
      p_contact_id: parsed.contactId,
      p_amount_minor: minorForRpc(parsed.amountMinor),
      p_money_account_id: parsed.moneyAccountId,
      p_note: parsed.note,
    })
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
}

export async function getCustomerStatement(
  businessId: string,
  contactId: string,
  from: string | null = null,
  to: string | null = null,
): Promise<StatementRow[]> {
  const rows = await callRpc<StatementRow[]>('rpc_get_customer_statement', {
    p_business_id: businessId,
    p_contact_id: contactId,
    p_from: from,
    p_to: to,
  })
  return rows ?? []
}

export interface DepositResult {
  transaction_id: string
  business_date: string
  amount_minor: number
  contact_id: string
  deposit_minor: number
}

/**
 * Money a customer pays ahead, before they owe anything. It is kept for them and pays for what
 * they buy next. The database refuses it while the customer still owes (AZ_PAY_DEBT_FIRST).
 */
export async function recordDeposit(input: CollectionInput): Promise<DepositResult> {
  const parsed = CollectionInput.parse({
    ...input,
    clientOperationId: input.clientOperationId || crypto.randomUUID(),
  })
  try {
    return await callRpc<DepositResult>('rpc_record_deposit', {
      p_client_operation_id: parsed.clientOperationId,
      p_business_id: parsed.businessId,
      p_occurred_at: parsed.occurredAt,
      p_contact_id: parsed.contactId,
      p_amount_minor: minorForRpc(parsed.amountMinor),
      p_money_account_id: parsed.moneyAccountId,
      p_note: parsed.note,
    })
  } catch (error) {
    if (error instanceof RangeError) throw new RpcError('AZ_INVALID_AMOUNT', error.message, error)
    throw error
  }
}

/** Pays what the customer owes from what they paid ahead. Needed only when both exist, after an entry was undone. */
export function payFromDeposit(businessId: string, contactId: string, clientOperationId: string = crypto.randomUUID()) {
  return callRpc<{ used_minor: number; contact_id: string }>('rpc_use_deposit', {
    p_client_operation_id: clientOperationId,
    p_business_id: businessId,
    p_contact_id: contactId,
  })
}

export interface CustomerMoney {
  owedMinor: bigint
  depositMinor: bigint
}

/** What customers have paid ahead, by customer. Empty on a database that has no deposits yet. */
export async function getDeposits(businessId: string, contactId?: string): Promise<Record<string, number>> {
  let query = getSupabase().from('v_customer_deposits').select('contact_id, deposit_minor').eq('business_id', businessId)
  if (contactId) query = query.eq('contact_id', contactId)
  const { data, error } = await query
  if (error) return {}
  return Object.fromEntries((data ?? []).map((row) => [String(row.contact_id), Number(row.deposit_minor ?? 0)]))
}

/** What one customer owes and what they have paid ahead, from the books (not worked out on the phone). */
export async function getCustomerMoney(businessId: string, contactId: string): Promise<CustomerMoney> {
  const [owed, deposits] = await Promise.all([
    getSupabase()
      .from('v_customer_balances')
      .select('outstanding_minor')
      .eq('business_id', businessId)
      .eq('contact_id', contactId)
      .maybeSingle(),
    getDeposits(businessId, contactId),
  ])
  if (owed.error) throw owed.error
  const owedMinor = BigInt(owed.data?.outstanding_minor ?? 0)
  return { owedMinor: owedMinor > 0n ? owedMinor : 0n, depositMinor: BigInt(deposits[contactId] ?? 0) }
}

/** After an over-payment: what goes to the debt and what is kept as a deposit. */
export function splitPayment(typedMinor: bigint, owedMinor: bigint): { payMinor: bigint; depositMinor: bigint } {
  const owed = owedMinor > 0n ? owedMinor : 0n
  const payMinor = typedMinor < owed ? typedMinor : owed
  return { payMinor, depositMinor: typedMinor - payMinor }
}
