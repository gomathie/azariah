import { watch } from 'vue'
import { useBusinessStore } from '@/stores/business'
import { callRpc } from '@/lib/supabase/rpc'

export type FeatureUsageKey =
  | 'home' | 'daybook' | 'sale' | 'expense' | 'invoice' | 'receipt' | 'customers' | 'reports'
  | 'accounts' | 'suppliers' | 'loans' | 'settings' | 'games' | 'collect' | 'oversight'
  | 'weekly_summary' | 'stock' | 'loan_record' | 'branches' | 'tax' | 'paper' | 'pharmacy'
export type GameUsageKey = 'ludo' | 'block_drop' | 'tic_tac_toe'

/** Best effort only: product metrics must never block a screen or a game. */
export async function trackUsage(kind: 'feature' | 'game', key: FeatureUsageKey | GameUsageKey, businessId: string) {
  try {
    await callRpc('rpc_track_product_usage', {
      p_client_operation_id: crypto.randomUUID(),
      p_business_id: businessId,
      p_usage_kind: kind,
      p_usage_key: key,
    })
  } catch {
    // Visits while offline or before the migration is installed are not counted.
  }
}

export function useFeatureUsage(key: FeatureUsageKey) {
  const business = useBusinessStore()
  watch(() => business.current?.id, (businessId) => {
    // Support sessions are for reviewing a shop; don't count the admin as a shop user.
    if (businessId && !business.supportBusiness) void trackUsage('feature', key, businessId)
  }, { immediate: true })
}

export function useGameUsage(key: GameUsageKey): () => void {
  const business = useBusinessStore()
  const record = () => {
    const businessId = business.current?.id
    if (businessId && !business.supportBusiness) void trackUsage('game', key, businessId)
  }
  watch(() => business.current?.id, (businessId) => {
    if (businessId) record()
  }, { immediate: true })
  return record
}
