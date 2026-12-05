import { getSupabase } from '@/lib/supabase/client'
import { callRpc } from '@/lib/supabase/rpc'

/** What an account manager is told about themselves. null for everyone else. */
export interface MyAccountManager {
  code: string
  effective_percent: number
  payments_on: boolean
  hold_days: number
  min_payout_minor: number
  earning_months?: number | null
}

export const getMyAccountManager = () => callRpc<MyAccountManager | null>('rpc_my_account_manager', {})

/** One shop the manager brought. No shop id and no figure from the shop's books, by design. */
export interface ReferredShop {
  name: string
  business_type: string
  joined_at: string
  percent: number
  state: 'active' | 'quiet' | 'never'
  plus_until: string | null
  plus_days_left: number | null
  last_paid_at: string | null
  earned_minor: number
  currency_code: string
  /** The last day this shop's payments earn the manager a share. null or absent means no limit. */
  earns_until?: string | null
}

export const getMyShops = () => callRpc<{ total: number; rows: ReferredShop[] }>('rpc_my_referred_shops', { p_limit: 100 })

export interface EarningTotals {
  currency_code: string
  /** Earned, but still inside the waiting days. */
  waiting_minor: number
  /** Ready to be paid to the manager. */
  payable_minor: number
  paid_out_minor: number
}

export interface EarningMonth {
  /** 'YYYY-MM' */
  month: string
  currency_code: string
  earned_minor: number
  paid_out_minor: number
}

export interface Earning {
  shop_name: string
  base_amount_minor: number
  percent: number
  amount_minor: number
  currency_code: string
  status: 'owed' | 'paid_out' | 'cancelled'
  created_at: string
  payable_at: string
  paid_out_at: string | null
  payout_reference: string | null
}

export interface MyEarnings {
  totals: EarningTotals[]
  months: EarningMonth[]
  rows: Earning[]
}

export const getMyEarnings = (before: string | null = null) =>
  callRpc<MyEarnings>('rpc_my_commissions', { p_before: before, p_limit: 25 })

/**
 * Who is behind a link, for a person who has no account yet. Never throws: a link must open
 * even when this cannot be read (offline, or a database without account managers).
 */
export async function getInviter(code: string): Promise<{ valid: boolean; name: string | null }> {
  try {
    const { data, error } = await getSupabase().rpc('public_referral_inviter' as never, { p_code: code } as never)
    if (error || !data) return { valid: false, name: null }
    const row = data as { valid?: boolean; name?: string | null }
    return { valid: row.valid === true, name: typeof row.name === 'string' ? row.name : null }
  } catch {
    return { valid: false, name: null }
  }
}
