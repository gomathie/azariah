import { callRpc, RpcError } from '@/lib/supabase/rpc'

export type PaymentsMode = 'default' | 'on' | 'off'

/** One line of the shop directory. It carries no sales, balances or customers by design. */
export interface DirectoryShop {
  id: string
  name: string
  business_type: string
  /** 'default' follows the switch for everyone; 'on' and 'off' are set for this shop alone. */
  payments_mode?: PaymentsMode
  /** Azaria Plus for this shop as the team set it: 'on', 'off', or 'default' for the usual rule (paid time, trial, or payments off). */
  plus_mode?: PaymentsMode
  country_code: string
  currency_code: string
  status: 'active' | 'suspended' | 'archived'
  created_at: string
  owner_email: string | null
  member_count: number
  last_entry_date: string | null
  support_expires_at: string | null
  /** Until when the shop has Azaria Plus. Missing on a database without the billing migration. */
  plus_until?: string | null
}

export async function listShops(search: string | null, before: string | null = null): Promise<DirectoryShop[]> {
  const rows = await callRpc<DirectoryShop[]>('rpc_admin_list_businesses', {
    p_search: search,
    p_limit: 25,
    p_before: before,
  })
  return rows ?? []
}

export async function setShopStatus(businessId: string, status: 'active' | 'suspended', reason: string) {
  return callRpc<{ id: string; status: string }>('rpc_admin_set_business_status', {
    p_business_id: businessId,
    p_status: status,
    p_reason: reason,
  })
}

export interface DiscountCode {
  id: string
  code: string
  percent_off: number
  /** null means the code never runs out. */
  valid_until: string | null
  max_uses: number | null
  note: string | null
  active: boolean
  created_at: string
  /** Payments that used the code and went through. */
  uses: number
}

export async function listDiscountCodes(): Promise<DiscountCode[]> {
  return (await callRpc<DiscountCode[]>('rpc_admin_list_discount_codes', {})) ?? []
}

export interface NewDiscountCode {
  code: string
  percentOff: number
  /** null for a code that never runs out. */
  validDays: number | null
  maxUses: number | null
  note: string | null
}

export function createDiscountCode(input: NewDiscountCode) {
  return callRpc<{ id: string; code: string }>('rpc_admin_create_discount_code', {
    p_code: input.code,
    p_percent_off: input.percentOff,
    p_valid_days: input.validDays,
    p_max_uses: input.maxUses,
    p_note: input.note,
  })
}

export function setDiscountCodeActive(id: string, active: boolean) {
  return callRpc<{ id: string; active: boolean }>('rpc_admin_set_discount_code_active', { p_id: id, p_active: active })
}

export interface AdminBillingProduct {
  code: string
  months: number
  amount_minor: number
  currency_code: string
  active: boolean
}

export interface AdminBillingSettings {
  payments_on: boolean
  updated_at: string | null
  products: AdminBillingProduct[]
}

/** The switch for all payments and every plan, also plans that are not offered. Platform admin only. */
export const getBillingSettings = () => callRpc<AdminBillingSettings>('rpc_admin_billing_settings', {})

export const setPaymentsOn = (on: boolean) =>
  callRpc<{ payments_on: boolean }>('rpc_admin_set_payments_on', { p_on: on })

export const updateBillingProduct = (code: string, amountMinor: number, active: boolean) =>
  callRpc<{ code: string }>('rpc_admin_update_billing_product', {
    p_code: code,
    p_amount_minor: amountMinor,
    p_active: active,
  })

export const ADMIN_RIGHTS = ['view_shops', 'edit_shops', 'suspend_shops', 'billing', 'plus'] as const
export type AdminRight = (typeof ADMIN_RIGHTS)[number]

export interface TeamAdmin {
  user_id: string
  email: string | null
  is_super: boolean
  rights: AdminRight[]
  note: string | null
  created_at: string
  is_me: boolean
  /** Also an account manager and not a superadmin: limited to the shops tagged to them. */
  own_shops_only?: boolean
}

/** Everyone on the support team. Superadmin only. */
export async function listAdmins(): Promise<TeamAdmin[]> {
  return (await callRpc<TeamAdmin[]>('rpc_admin_list_admins', {})) ?? []
}

/** Add a person to the team, or change what they may do. The person must already have an account. */
export const saveAdmin = (email: string, rights: AdminRight[], isSuper: boolean) =>
  callRpc<{ user_id: string }>('rpc_admin_save_admin', {
    p_email: email,
    p_rights: isSuper ? [] : rights,
    p_is_super: isSuper,
  })

export const removeAdmin = (userId: string) =>
  callRpc<{ removed: boolean }>('rpc_admin_remove_admin', { p_user_id: userId })

export const setShopPayments = (businessId: string, mode: PaymentsMode) =>
  callRpc<{ id: string; payments_mode: PaymentsMode }>('rpc_admin_set_business_payments', {
    p_business_id: businessId,
    p_mode: mode,
  })

/** Switches Azaria Plus on or off for one shop, or back to the usual rule. Needs the 'plus' right; a reason is kept in the audit trail. */
export const setShopPlus = (businessId: string, mode: PaymentsMode, reason: string | null) =>
  callRpc<{ id: string; plus_mode: PaymentsMode }>('rpc_admin_set_business_plus', {
    p_business_id: businessId,
    p_mode: mode,
    p_reason: reason,
  })

export interface Account {
  id: string
  email: string | null
  created_at: string
  last_sign_in_at: string | null
  confirmed: boolean
  is_admin: boolean
  shops: { id: string; name: string; role: 'owner' | 'manager' | 'staff' | 'viewer'; status: string }[]
}

/** Every account that was created, newest first. Any platform admin. */
export async function listAccounts(search: string | null, before: string | null = null): Promise<Account[]> {
  return (
    (await callRpc<Account[]>('rpc_admin_list_accounts', { p_search: search, p_limit: 25, p_before: before })) ?? []
  )
}

// --- Console refresh (migration 20261206000100) -------------------------------------------------

export type ShopActivity = 'active' | 'quiet' | 'never'

export interface AdminDashboard {
  shops: { total: number; active: number; quiet: number; never: number; suspended: number; new_7d: number; new_prev_7d: number }
  accounts: { total: number; new_7d: number; new_prev_7d: number; no_shop: number; unconfirmed: number }
  /** Thirty days, oldest first. */
  series: { days: string[]; new_shops: number[]; active_shops: number[] }
  attention: {
    not_started_count: number
    not_started: { id: string; name: string; owner_email: string | null; created_at: string }[]
    no_shop_count: number
  }
  recent_shops: { id: string; name: string; business_type: string; created_at: string; activity: ShopActivity }[]
  payments_on: boolean
  team: number
  /** Present only for an admin with the billing right. */
  money?: {
    collected_30d: { currency_code: string; amount_minor: number }[]
    paid_30d: number
    pending_over_1d: number
    plus_active: number
    plus_ending_7d: number
    ending: { id: string; name: string; plus_until: string }[]
  }
}

/** What changed and what needs a person. Counts, dates and names only; never a shop's books. */
export const getDashboard = () => callRpc<AdminDashboard>('rpc_admin_dashboard', {})

export interface UsageMetric { key: string; uses?: number; plays?: number; shops: number }
export interface UsageSummary {
  days: number
  active_shops: number
  feature_uses: number
  game_plays: number
  top_feature: UsageMetric | null
  top_game: UsageMetric | null
  features: UsageMetric[]
  games: UsageMetric[]
}

/** Aggregated visits only. The server limits this to an unrestricted platform admin. */
export const getUsageSummary = (days = 30) =>
  callRpc<UsageSummary>('rpc_admin_usage_summary', { p_days: days })

export interface ShopFilters {
  status?: 'active' | 'suspended'
  plan?: 'plus' | 'free'
  activity?: ShopActivity
  kind?: string
}

export interface Page<T> {
  /** How many match in all. Null when the database is older than the console and cannot say. */
  total: number | null
  rows: T[]
}

export type DirectoryShopRow = DirectoryShop & { activity?: ShopActivity }

/** A database that does not have the new function yet answers with a plain error; then the old list is used. */
const isMissingFunction = (e: unknown) => e instanceof RpcError && e.code === 'generic'

export async function searchShops(
  search: string | null,
  filters: ShopFilters = {},
  before: string | null = null,
): Promise<Page<DirectoryShopRow>> {
  try {
    const page = await callRpc<Page<DirectoryShopRow>>('rpc_admin_search_businesses', {
      p_search: search,
      p_limit: 25,
      p_before: before,
      p_status: filters.status ?? null,
      p_plan: filters.plan ?? null,
      p_activity: filters.activity ?? null,
      p_kind: filters.kind ?? null,
    })
    return { total: page?.total ?? null, rows: page?.rows ?? [] }
  } catch (e) {
    if (!isMissingFunction(e)) throw e
    return { total: null, rows: await listShops(search, before) }
  }
}

export type AccountFilter = 'no_shop' | 'unconfirmed'

/** Superadmin only. The email is typed again by the admin; the database checks it and the reason. */
export const deleteAccount = (userId: string, email: string, reason: string, clientOperationId: string) =>
  callRpc<{ id: string; deleted: boolean }>('rpc_admin_delete_account', {
    p_user_id: userId,
    p_email: email,
    p_reason: reason,
    p_client_operation_id: clientOperationId,
  })

/** Superadmin only. The shop name is typed again; the books go with the shop. */
export const deleteShop = (businessId: string, name: string, reason: string, clientOperationId: string) =>
  callRpc<{ id: string; deleted: boolean }>('rpc_admin_delete_shop', {
    p_business_id: businessId,
    p_name: name,
    p_reason: reason,
    p_client_operation_id: clientOperationId,
  })

/** Superadmin only. Several shops at once: the admin types how many they chose. One operation id for the batch. */
export const deleteShops = (businessIds: string[], count: number, reason: string, clientOperationId: string) =>
  callRpc<{ deleted: number; missing: number }>('rpc_admin_delete_shops', {
    p_business_ids: businessIds,
    p_count: count,
    p_reason: reason,
    p_client_operation_id: clientOperationId,
  })

export interface DuplicateShop {
  id: string
  name: string
  business_type: string
  status: string
  created_at: string
  entries: number
  last_entry_date: string | null
}
export interface DuplicateGroup {
  owner_email: string | null
  shops: DuplicateShop[]
}

/** Shops with the same owner and the same name. Refused for an admin limited to their own shops. */
export const duplicateShops = () => callRpc<DuplicateGroup[]>('rpc_admin_duplicate_shops', {})

/** Needs the edit_shops right. Only the kind changes; categories and entries stay as they are. */
export const setShopType = (businessId: string, businessType: string, reason: string, clientOperationId: string) =>
  callRpc<{ id: string; business_type: string }>('rpc_admin_set_business_type', {
    p_business_id: businessId,
    p_business_type: businessType,
    p_reason: reason,
    p_client_operation_id: clientOperationId,
  })

export async function searchAccounts(
  search: string | null,
  filter: AccountFilter | null = null,
  before: string | null = null,
): Promise<Page<Account>> {
  try {
    const page = await callRpc<Page<Account>>('rpc_admin_search_accounts', {
      p_search: search,
      p_limit: 25,
      p_before: before,
      p_filter: filter,
    })
    return { total: page?.total ?? null, rows: page?.rows ?? [] }
  } catch (e) {
    if (!isMissingFunction(e)) throw e
    return { total: null, rows: await listAccounts(search, before) }
  }
}

/** The activity of a shop from its last entry date, for a row that came from the older list. */
export function activityOf(shop: Pick<DirectoryShopRow, 'activity' | 'last_entry_date'>, today: Date = new Date()): ShopActivity {
  if (shop.activity) return shop.activity
  if (!shop.last_entry_date) return 'never'
  const days = (today.getTime() - new Date(`${shop.last_entry_date}T00:00:00`).getTime()) / 86_400_000
  return days < 7 ? 'active' : 'quiet'
}

// ---------------------------------------------------------------------------
// Account managers (ADR-013). Superadmin only; the database checks on every call.
// ---------------------------------------------------------------------------
export interface ManagerMoney {
  currency_code: string
  waiting_minor: number
  payable_minor: number
  paid_out_minor: number
}

export interface AccountManagerRow {
  user_id: string
  email: string | null
  name: string | null
  code: string
  /** The manager's own rate. null follows the default. */
  percent: number | null
  effective_percent: number
  active: boolean
  note: string | null
  created_at: string
  shop_count: number
  money: ManagerMoney[]
}

export interface CommissionSettings {
  default_percent: number
  /** Days between a payment and the day its share may be paid out. */
  hold_days: number
  min_payout_minor: number
  /** Months a shop earns for its manager, from the day it became theirs. null means no limit. */
  earning_months: number | null
}

export const listAccountManagers = () =>
  callRpc<{ settings: CommissionSettings; rows: AccountManagerRow[] }>('rpc_admin_list_account_managers', {})

/** Adds a manager or changes one. The person must already have an Azaria account. */
export const saveAccountManager = (email: string, percent: number | null, code: string | null) =>
  callRpc<{ user_id: string; code: string }>('rpc_admin_save_account_manager', {
    p_email: email,
    p_percent: percent,
    p_code: code,
  })

export const setAccountManagerActive = (userId: string, active: boolean) =>
  callRpc<{ active: boolean }>('rpc_admin_set_account_manager_active', { p_user_id: userId, p_active: active })

export const saveCommissionSettings = (settings: CommissionSettings) =>
  callRpc<CommissionSettings>('rpc_admin_save_commission_settings', {
    p_default_percent: settings.default_percent,
    p_hold_days: settings.hold_days,
    p_min_payout_minor: settings.min_payout_minor,
    p_earning_months: settings.earning_months,
  })

/** A shop with no manager whose owner named someone at set-up. */
export interface UnassignedShop {
  business_id: string
  name: string
  business_type: string
  created_at: string
  owner_email: string | null
  shop_phone: string | null
  heard_from: string
}

export const listUnassignedShops = async () =>
  (await callRpc<UnassignedShop[]>('rpc_admin_list_unassigned_shops', { p_before: null, p_limit: 50 })) ?? []

export interface ShopReferral {
  account_manager_id: string | null
  manager_email?: string | null
  manager_name?: string | null
  manager_active?: boolean | null
  /** The shop's own rate. null follows the manager. */
  percent?: number | null
  effective_percent?: number | null
  heard_from: string | null
}

export const getShopReferral = (businessId: string) =>
  callRpc<ShopReferral>('rpc_admin_shop_referral', { p_business_id: businessId })

/** Gives a shop to a manager, moves it, or (with no manager) takes it away. Future payments only. */
export const assignShop = (businessId: string, managerId: string | null, reason: string, percent: number | null = null) =>
  callRpc<{ business_id: string }>('rpc_admin_assign_shop', {
    p_business_id: businessId,
    p_account_manager_id: managerId,
    p_reason: reason,
    p_percent: managerId ? percent : null,
  })

export interface PayoutRow {
  id: string
  shop_name: string
  base_amount_minor: number
  percent: number
  amount_minor: number
  created_at: string
}

/** What one manager can be paid today, in one currency. */
export interface PayoutGroup {
  account_manager_id: string
  email: string | null
  name: string | null
  currency_code: string
  total_minor: number
  count: number
  above_minimum: boolean
  rows: PayoutRow[]
}

export const listPayouts = () => callRpc<{ min_payout_minor: number; groups: PayoutGroup[] }>('rpc_admin_list_payouts', {})

/** Records that these shares were paid to the manager, outside Azaria. */
export const markCommissionsPaid = (ids: string[], reference: string) =>
  callRpc<{ updated: number; total_minor: number }>('rpc_admin_mark_commissions_paid', { p_ids: ids, p_reference: reference })

/** For a payment that was refunded. Only a share that has not been paid out changes. */
export const cancelCommission = (id: string, reason: string) =>
  callRpc<{ updated: number }>('rpc_admin_cancel_commission', { p_id: id, p_reason: reason })

/** "5", "7.5" or "" as a rate. null when empty; undefined when it is not a rate between 0 and 50. */
export function parsePercent(text: string): number | null | undefined {
  const clean = text.trim().replace(',', '.')
  if (clean === '') return null
  if (!/^\d{1,2}(\.\d{1,2})?$/.test(clean)) return undefined
  const value = Number(clean)
  return value >= 0 && value <= 50 ? value : undefined
}

export type IntegrationProvider = 'google_vision'

export interface AdminIntegration {
  provider: IntegrationProvider
  enabled: boolean
  has_key: boolean
  key_hint: string | null
  updated_at: string | null
}

/** Platform third-party integrations. Superadmin only; raw API keys are never returned. */
export const listIntegrations = async () =>
  (await callRpc<AdminIntegration[] | null>('rpc_admin_list_integrations', {})) ?? []

export const setIntegration = (
  provider: IntegrationProvider,
  enabled: boolean,
  apiKey: string | null = null,
  clearKey = false,
) =>
  callRpc<AdminIntegration>('rpc_admin_set_integration', {
    p_provider: provider,
    p_enabled: enabled,
    p_api_key: apiKey,
    p_clear_key: clearKey,
  })

/** SMS reminders the shop sent this month (ADR-015). */
export const shopSms = (businessId: string) =>
  callRpc<{ used: number; limit: number }>('rpc_admin_shop_sms', { p_business_id: businessId })
