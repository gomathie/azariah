import { callRpc } from '@/lib/supabase/rpc'
import { minorForRpc } from '@/utils/money'

/**
 * Early features (ADR-015): Azaria Plus tools the team switches on for one shop at a time.
 * The database refuses each call while its feature is off; the app only hides what would be refused.
 */
export const EARLY_FEATURES = [
  'collect',
  'branding',
  'oversight',
  'weekly_summary',
  'stock',
  'loan_record',
  'branches',
  'tax',
  'paper',
  'pharmacy',
] as const
export type EarlyFeature = (typeof EARLY_FEATURES)[number]

const op = () => crypto.randomUUID()

export async function myFeatures(businessId: string): Promise<EarlyFeature[]> {
  const list = await callRpc<string[] | null>('rpc_my_features', { p_business_id: businessId })
  return (list ?? []).filter((f): f is EarlyFeature => (EARLY_FEATURES as readonly string[]).includes(f))
}

// 1. Get your money back -----------------------------------------------------------------------------------

export interface CollectCustomer {
  contact_id: string
  name: string
  phone: string | null
  outstanding_minor: number
  oldest_date: string | null
  days_owing: number | null
  last_reminded_at: string | null
  due: boolean
}
export interface CollectList {
  settings: { momo_number: string | null; momo_name: string | null; remind_every_days: number }
  total_minor: number
  due_count: number
  customers: CollectCustomer[]
}

export const collectList = (businessId: string) => callRpc<CollectList>('rpc_collect_list', { p_business_id: businessId })

export const saveCollectSettings = (businessId: string, momoNumber: string, momoName: string, days: number) =>
  callRpc('rpc_save_collect_settings', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_momo_number: momoNumber,
    p_momo_name: momoName,
    p_remind_every_days: days,
  })

export const logReminder = (businessId: string, contactId: string) =>
  callRpc('rpc_log_reminder', { p_client_operation_id: op(), p_business_id: businessId, p_contact_id: contactId })

export const shareCustomerStatement = (businessId: string, contactId: string) =>
  callRpc<{ token: string }>('rpc_share_customer_statement', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_contact_id: contactId,
  })

export const stopCustomerStatement = (businessId: string, contactId: string) =>
  callRpc<{ stopped: boolean }>('rpc_stop_customer_statement', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_contact_id: contactId,
  })

export interface Branding {
  logo: string | null
  colour: string | null
  hide_footer: boolean
}

export interface SharedCustomerStatement {
  business_name: string
  business_phone: string | null
  momo_number: string | null
  momo_name: string | null
  customer_name: string
  currency_code: string
  as_of: string
  outstanding_minor: number
  lines: { date: string; description: string; amount_minor: number; left_minor: number }[]
  branding: Branding | null
}

export const getSharedCustomerStatement = (token: string) =>
  callRpc<SharedCustomerStatement | null>('public_get_customer_statement', { p_token: token })

// 2. Your name on your receipts ----------------------------------------------------------------------------

export const getBranding = (businessId: string) => callRpc<Branding>('rpc_get_branding', { p_business_id: businessId })

export const saveBranding = (businessId: string, branding: Branding) =>
  callRpc('rpc_save_branding', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_logo: branding.logo,
    p_colour: branding.colour,
    p_hide_footer: branding.hide_footer,
  })

// 3. Know your shop when you are away ----------------------------------------------------------------------

export interface DaySummary {
  date: string
  is_today: boolean
  sales_minor: number
  sales_count: number
  received_minor: number
  spent_minor: number
  spent_count: number
  people: { name: string | null; entries: number }[]
  undone: { kind: string; amount_minor: number; entry_date: string; by: string | null; at: string }[]
  counts: {
    id?: string
    /** True once the difference has been written down. */
    adjusted?: boolean
    account: string
    expected_minor: number
    counted_minor: number
    difference_minor: number
    note: string | null
    by: string | null
    at: string
  }[]
}

export const daySummary = (businessId: string, date: string | null) =>
  callRpc<DaySummary>('rpc_day_summary', { p_business_id: businessId, p_date: date })

export const closeDay = (businessId: string, accountId: string, countedMinor: bigint, note: string | null) =>
  callRpc<{ expected_minor: number; counted_minor: number; difference_minor: number }>('rpc_close_day', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_money_account_id: accountId,
    p_counted_minor: minorForRpc(countedMinor),
    p_note: note,
  })

// 4. The week in plain words -------------------------------------------------------------------------------

export interface WeekSummary {
  from: string
  to: string
  sales_minor: number
  sales_count: number
  sales_before_minor: number
  received_minor: number
  spent_minor: number
  spent_before_minor: number
  best_day: string | null
  best_day_minor: number | null
  owing_count: number
  owing_minor: number
}

export const weekSummary = (businessId: string) => callRpc<WeekSummary>('rpc_week_summary', { p_business_id: businessId })

// 5. Stock --------------------------------------------------------------------------------------------------

export interface StockItem {
  id: string
  name: string
  generic_name?: string | null
  unit_label?: string
  pack_size?: number
  low_at: number
  quantity: number
  sold_30d: number
  low: boolean
  next_expiry?: string | null
  /** Selling price of one, in minor units; the sale form fills it in when the item is picked. */
  price_minor?: number | null
  /** Buying price of one: what the last stock purchase paid. Fills in the spending form. */
  cost_minor?: number | null
}

export const stockList = (businessId: string) =>
  callRpc<{ items: StockItem[]; low_count: number }>('rpc_stock_list', { p_business_id: businessId })

export const saveStockItem = (businessId: string, itemId: string | null, name: string, lowAt: number, quantity: number) =>
  callRpc<{ id: string }>('rpc_save_stock_item', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_item_id: itemId,
    p_name: name,
    p_low_at: lowAt,
    p_quantity: quantity,
  })

/** The selling price of one item, in minor units; null clears it. The sale form fills it in when the item is picked. */
export const setStockPrice = (businessId: string, itemId: string, priceMinor: bigint | null) =>
  callRpc<{ id: string; price_minor: number | null }>('rpc_set_stock_price', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_item_id: itemId,
    p_price_minor: priceMinor === null ? null : minorForRpc(priceMinor),
  })

export const moveStock = (businessId: string, itemId: string, kind: 'in' | 'sold' | 'count', quantity: number) =>
  callRpc<{ id: string; quantity: number }>('rpc_stock_move', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_item_id: itemId,
    p_kind: kind,
    p_quantity: quantity,
  })

export const removeStockItem = (businessId: string, itemId: string) =>
  callRpc('rpc_remove_stock_item', { p_client_operation_id: op(), p_business_id: businessId, p_item_id: itemId })

// 6. A record for a lender ---------------------------------------------------------------------------------

export interface BusinessStatement {
  business_name: string
  business_type: string
  business_phone: string | null
  currency_code: string
  using_since: string
  as_of: string
  months: {
    month: string
    sales_minor: number
    sales_count: number
    received_minor: number
    spent_minor: number
    days_with_entries: number
  }[]
  customers_owe_minor: number
  money_available_minor: number
  loans_to_pay_minor: number
}
export interface StatementShare {
  token: string
  months: number
  created_at: string
}

export const businessStatement = (businessId: string, months: number) =>
  callRpc<{ statement: BusinessStatement; share: StatementShare | null }>('rpc_business_statement', {
    p_business_id: businessId,
    p_months: months,
  })

export const shareBusinessStatement = (businessId: string, months: number) =>
  callRpc<StatementShare>('rpc_share_business_statement', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_months: months,
  })

export const stopBusinessStatement = (businessId: string) =>
  callRpc<{ stopped: boolean }>('rpc_stop_business_statement', { p_client_operation_id: op(), p_business_id: businessId })

export const getSharedBusinessStatement = (token: string) =>
  callRpc<(BusinessStatement & { made_at: string; months_asked: number }) | null>('public_get_business_statement', {
    p_token: token,
  })

// 7. All your shops ----------------------------------------------------------------------------------------

export interface ShopSummary {
  id: string
  name: string
  currency_code: string
  role: 'owner' | 'manager'
  sales_today_minor: number
  sales_week_minor: number
  money_available_minor: number
  customers_owe_minor: number
}

export const myShopsSummary = () => callRpc<ShopSummary[]>('rpc_my_shops_summary', {})

// 8. Tax helper --------------------------------------------------------------------------------------------

export interface TaxSummary {
  year: number
  rate_percent: number | null
  months: { month: string; sales_minor: number; estimate_minor: number | null }[]
  sales_minor: number
  estimate_minor: number | null
}

export const taxSummary = (businessId: string, year: number | null) =>
  callRpc<TaxSummary>('rpc_tax_summary', { p_business_id: businessId, p_year: year })

export const saveTaxRate = (businessId: string, ratePercent: number) =>
  callRpc('rpc_save_tax_rate', { p_client_operation_id: op(), p_business_id: businessId, p_rate_percent: ratePercent })

/** Writes a count difference into the books, with a reason. */
export const adjustCount = (businessId: string, countId: string, reason: string) =>
  callRpc('rpc_adjust_count', { p_client_operation_id: crypto.randomUUID(), p_business_id: businessId, p_count_id: countId, p_reason: reason })

export interface CountRow {
  id: string
  date: string
  account: string
  expected_minor: number
  counted_minor: number
  difference_minor: number
  note: string | null
  by: string
  adjusted: boolean
}

/** The latest counts, for the owner or a manager. */
export const listCounts = (businessId: string) => callRpc<CountRow[]>('rpc_list_counts', { p_business_id: businessId })
