import { callRpc } from '@/lib/supabase/rpc'

/** Closed days: up to when, whether this person may still correct them, and (owner only) who else could. */
export interface ClosedBooks {
  closed_on: string | null
  may_change: boolean
  people: { user_id: string; name: string; role: string; allowed: boolean }[]
}

export const getClosedBooks = (businessId: string) => callRpc<ClosedBooks>('rpc_closed_books', { p_business_id: businessId })

export const closeBooks = (businessId: string, through: string | null) =>
  callRpc('rpc_close_books', { p_client_operation_id: crypto.randomUUID(), p_business_id: businessId, p_through: through })

export const setClosedRight = (businessId: string, userId: string, allowed: boolean) =>
  callRpc('rpc_set_closed_right', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_user_id: userId,
    p_allowed: allowed,
  })
