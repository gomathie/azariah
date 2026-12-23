import type { RouteLocationRaw } from 'vue-router'
import { callRpc } from '@/lib/supabase/rpc'
import { localDate } from '@/utils/dates'

/**
 * Changing a saved entry in one step (ADR-018; design 2026-12-18-change-entries-design.md). The old entry is undone
 * and the corrected one saved by the database together. Needs a connection: it is never queued.
 */
export type ChangeBlocked = 'not_changeable' | 'reversed' | 'not_allowed' | 'has_payments' | 'not_sale'

export interface EntryForChange {
  transaction_id: string
  kind: string
  occurred_at: string
  amount_minor: number
  money_account_id: string | null
  from_account_id: string | null
  to_account_id: string | null
  contact_id: string | null
  category_id: string | null
  description: string | null
  note: string | null
  lines: { name: string; quantity: number; unit_price_minor: number; stock_item_id: string | null }[]
  blocked: ChangeBlocked | null
}

export const getEntryForChange = (businessId: string, transactionId: string) =>
  callRpc<EntryForChange>('rpc_get_entry_for_change', { p_business_id: businessId, p_transaction_id: transactionId })

/** One open form keeps one operation id, so a retry cannot change the entry twice (rule 10). */
export const correctEntry = (businessId: string, transactionId: string, reason: string, entry: Record<string, unknown>, operationId: string) =>
  callRpc<{ transaction_id: string }>('rpc_correct_entry', {
    p_client_operation_id: operationId,
    p_business_id: businessId,
    p_transaction_id: transactionId,
    p_reason: reason,
    p_entry: entry,
  })

/** The sentence for a form that may not change this entry. */
export function blockedKey(blocked: ChangeBlocked): string {
  if (blocked === 'reversed') return 'errors.AZ_ALREADY_REVERSED'
  if (blocked === 'has_payments') return 'errors.AZ_SALE_HAS_PAYMENTS'
  if (blocked === 'not_allowed') return 'change.notYours'
  return 'errors.generic'
}

export interface ChangeableRow {
  id: string
  kind: string
  status: string
  business_date: string
  created_by?: string | null
  contact_id?: string | null
}

/** Where Change opens for this entry, or null when this kind is not changed from the daybook. */
export function changeRoute(row: ChangeableRow): RouteLocationRaw | null {
  const query = { change: row.id }
  switch (row.kind) {
    case 'sale':
      return { name: 'add-sale', query }
    case 'expense':
    case 'stock_purchase':
      return { name: 'add-expense', query }
    case 'collection':
    case 'deposit_received':
      return row.contact_id ? { name: 'record-payment', params: { contactId: row.contact_id }, query } : null
    case 'transfer':
      return { name: 'transfer', query }
    case 'owner_contribution':
    case 'owner_withdrawal':
      return { name: 'owner-money', query }
    default:
      return null
  }
}

/**
 * Whether to offer Change. The database decides for real; this only hides a button that would be refused.
 * Owner and manager: any posted entry. Staff: their own, saved on the shop's today.
 */
export function mayOfferChange(row: ChangeableRow, role: string | undefined, userId: string | undefined, timeZone?: string, now = new Date()): boolean {
  if (row.status !== 'posted' || !changeRoute(row)) return false
  if (role === 'owner' || role === 'manager') return true
  return role === 'staff' && !!userId && row.created_by === userId && row.business_date === localDate(now, timeZone)
}

/** A date as the form's date-and-time field wants it. */
export function localInput(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}
