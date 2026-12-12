import { callRpc } from '@/lib/supabase/rpc'

export type ExpiryState = 'expired' | 'soon_30' | 'soon_90' | 'ok'

export interface PharmacyItem {
  id: string
  name: string
  generic_name: string | null
  unit_label: string
  pack_size: number
  low_at: number
  quantity: number
  sold_30d: number
  low: boolean
}

export interface PharmacyBatch {
  id: string
  item_id: string
  item_name: string
  generic_name: string | null
  unit_label: string
  batch_no: string
  expiry_date: string | null
  created_at: string
  quantity: number
  expiry_state: ExpiryState
}

export interface PharmacyDashboard {
  as_of: string
  items: PharmacyItem[]
  batches: PharmacyBatch[]
  expired_count: number
  expiring_30d_count: number
  expiring_90d_count: number
}

const op = () => crypto.randomUUID()

/** Total base units from packs and loose units. */
export function totalUnits(packs: number, packSize: number, extraUnits: number): number {
  const safePacks = Number.isFinite(packs) && packs > 0 ? packs : 0
  const safeSize = Number.isFinite(packSize) && packSize >= 1 ? packSize : 1
  const safeExtra = Number.isFinite(extraUnits) && extraUnits > 0 ? extraUnits : 0
  return Math.round((safePacks * safeSize + safeExtra) * 100) / 100
}

export const pharmacyDashboard = (businessId: string) =>
  callRpc<PharmacyDashboard>('rpc_pharmacy_dashboard', { p_business_id: businessId })

export const savePharmacyItem = (
  businessId: string,
  itemId: string | null,
  input: { name: string; genericName: string | null; unitLabel: string; packSize: number; lowAt: number },
) =>
  callRpc<{ id: string }>('rpc_save_pharmacy_item', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_item_id: itemId,
    p_name: input.name,
    p_generic_name: input.genericName,
    p_unit_label: input.unitLabel,
    p_pack_size: input.packSize,
    p_low_at: input.lowAt,
  })

export const receivePharmacyBatch = (
  businessId: string,
  input: { itemId: string; batchNo: string; expiryDate: string | null; packs: number; extraUnits: number },
) =>
  callRpc<{ batch_id: string; added: number }>('rpc_receive_pharmacy_batch', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_item_id: input.itemId,
    p_batch_no: input.batchNo,
    p_expiry_date: input.expiryDate,
    p_packs: input.packs,
    p_extra_units: input.extraUnits,
  })

export const writeOffExpired = (businessId: string, batchId: string) =>
  callRpc<{ batch_id: string; written_off: number }>('rpc_write_off_expired', {
    p_client_operation_id: op(),
    p_business_id: businessId,
    p_batch_id: batchId,
  })
