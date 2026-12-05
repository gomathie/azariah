import { callRpc } from '@/lib/supabase/rpc'
import { getSupabase } from '@/lib/supabase/client'

export interface MembershipRow {
  id: string
  role: string
  status: string
  invited_email: string | null
  user_id: string
}

export async function listShopPeople(businessId: string): Promise<ShopPerson[]> {
  const data = await callRpc<ShopPerson[]>('rpc_list_shop_people', { p_business_id: businessId })
  return data ?? []
}

export interface ShopPerson {
  id: string
  name: string
  device_name: string
  role: 'staff' | 'manager'
}

export async function addShopPerson(
  businessId: string,
  name: string,
  deviceName: string,
  role: 'staff' | 'manager',
) {
  return callRpc<ShopPerson>('rpc_add_shop_person', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_name: name,
    p_device_name: deviceName,
    p_role: role,
  })
}

export async function listMembers(businessId: string): Promise<MembershipRow[]> {
  const { data, error } = await getSupabase()
    .from('business_memberships')
    .select('id, role, status, invited_email, user_id')
    .eq('business_id', businessId)
    .order('created_at')
  if (error) throw error
  return data ?? []
}

export async function inviteMember(businessId: string, email: string, role: string) {
  return callRpc('rpc_invite_member', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_email: email,
    p_role: role,
  })
}

export async function changeMembership(
  businessId: string,
  membershipId: string,
  role: string | null,
  status: string | null,
) {
  return callRpc('rpc_change_membership', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_membership_id: membershipId,
    p_role: role,
    p_status: status,
  })
}

export async function exportBusiness(businessId: string) {
  return callRpc<Record<string, unknown>>('rpc_export_business_data', { p_business_id: businessId })
}

export interface SupportAccess {
  active: { id: string; expires_at: string; created_at: string; reason: string | null } | null
  history: { action: string; at: string }[]
}

export async function getSupportAccess(businessId: string): Promise<SupportAccess> {
  return callRpc<SupportAccess>('rpc_list_support_access', { p_business_id: businessId })
}

/** Ways of getting paid a shop can switch on. Cash and Mobile Money are always on. */
export type PaymentMethod = 'bank' | 'cheque'

/** Which optional ways of getting paid are on for this shop. */
export async function getPaymentMethods(businessId: string): Promise<Record<PaymentMethod, boolean>> {
  const { data, error } = await getSupabase()
    .from('money_accounts')
    .select('type')
    .eq('business_id', businessId)
    .eq('is_active', true)
    .in('type', ['bank', 'cheque'])
  if (error) throw error
  const types = new Set((data ?? []).map((row) => row.type as string))
  return { bank: types.has('bank'), cheque: types.has('cheque') }
}

export async function setPaymentMethod(businessId: string, method: PaymentMethod, enabled: boolean) {
  return callRpc('rpc_set_payment_method', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_method: method,
    p_enabled: enabled,
  })
}

/** The shop's phone, printed on invoices and receipts. Null when not set. */
export async function getBusinessPhone(businessId: string): Promise<string | null> {
  const { data, error } = await getSupabase().from('businesses').select('phone').eq('id', businessId).single()
  if (error) throw error
  return (data as { phone: string | null }).phone
}

/** Blank clears it. The database checks the number again. */
export async function setBusinessPhone(businessId: string, phone: string) {
  return callRpc<{ phone: string | null }>('rpc_set_business_phone', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_phone: phone,
  })
}

/** Owner only. Papers already issued keep the name they were issued with. */
export async function updateBusinessName(businessId: string, name: string) {
  return callRpc<{ name: string }>('rpc_update_business_name', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: businessId,
    p_name: name,
  })
}

/** The signed-in person's own name. Row security lets a person read and change only their own row. */
export async function getMyName(userId: string): Promise<string> {
  const { data, error } = await getSupabase().from('profiles').select('display_name').eq('id', userId).single()
  if (error) throw error
  return (data as { display_name: string | null }).display_name ?? ''
}

export async function setMyName(userId: string, name: string): Promise<string> {
  const { data, error } = await getSupabase()
    .from('profiles')
    .update({ display_name: name })
    .eq('id', userId)
    .select('display_name')
    .single()
  if (error) throw error
  return (data as { display_name: string | null }).display_name ?? ''
}
