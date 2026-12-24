import { callRpc } from '@/lib/supabase/rpc'
import { getSupabase } from '@/lib/supabase/client'
import { minorForRpc } from '@/utils/money'

/** A Mobile Money fee or bank charge is saved in the same step as its entry, as spending in "Charges". */
export function recordWithCharge(
  businessId: string,
  kind: 'collection' | 'transfer' | 'expense' | 'stock_purchase',
  entry: Record<string, unknown>,
  chargeMinor: bigint,
) {
  return callRpc<{ transaction_id: string }>('rpc_record_with_charge', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_kind: kind,
    p_entry: entry,
    p_charge_minor: minorForRpc(chargeMinor),
  })
}

/** The charge saved with an entry, so the edit form opens with it. Null when there is none. */
export async function getCharge(businessId: string, transactionId: string): Promise<bigint | null> {
  const { data, error } = await getSupabase()
    .from('transactions')
    .select('amount_minor')
    .eq('business_id', businessId)
    .eq('charge_for_id' as never, transactionId)
    .eq('status', 'posted')
    .maybeSingle()
  if (error || !data) return null
  return BigInt((data as { amount_minor: number }).amount_minor)
}
