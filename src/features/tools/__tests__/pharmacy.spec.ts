import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { totalUnits } from '@/features/tools/pharmacyApi'
import PharmacyView from '@/features/tools/PharmacyView.vue'
import { resetFeaturesForTests } from '@/features/tools/features'
import { useBusinessStore } from '@/stores/business'

const rpc = vi.hoisted(() => ({
  calls: [] as { name: string; params: Record<string, unknown> }[],
  dashboard: {
    as_of: '2026-12-12',
    items: [
      { id: 'item-1', name: 'Panadol 500mg', generic_name: 'Paracetamol', unit_label: 'Card', pack_size: 10, low_at: 5, quantity: 13, sold_30d: 4, low: false },
    ],
    batches: [
      { id: 'b-exp', item_id: 'item-1', item_name: 'Panadol 500mg', generic_name: 'Paracetamol', unit_label: 'Card', batch_no: 'BN-01', expiry_date: '2026-12-01', created_at: '2026-11-01T00:00:00Z', quantity: 3, expiry_state: 'expired' },
      { id: 'b-ok', item_id: 'item-1', item_name: 'Panadol 500mg', generic_name: 'Paracetamol', unit_label: 'Card', batch_no: 'BN-02', expiry_date: '2027-06-01', created_at: '2026-11-15T00:00:00Z', quantity: 10, expiry_state: 'ok' },
    ],
    expired_count: 1,
    expiring_30d_count: 0,
    expiring_90d_count: 0,
  },
}))

vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    rpc.calls.push({ name, params })
    if (name === 'rpc_my_features') return ['pharmacy']
    if (name === 'rpc_pharmacy_dashboard') return rpc.dashboard
    return { ok: true }
  },
}))

const stubs = {
  PageHeader: true,
  RouterLink: { props: ['to'], template: '<a><slot /></a>' },
}

describe('pharmacy management', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    resetFeaturesForTests()
    rpc.calls = []
  })

  it('converts boxes and extra units to selling units cleanly', () => {
    expect(totalUnits(2, 10, 3)).toBe(23)
    expect(totalUnits(0, 12, 5)).toBe(5)
    expect(totalUnits(-1, 10, 0)).toBe(0)
  })

  it('shows expired summary counts and batches on PharmacyView', async () => {
    const pinia = createPinia()
    setActivePinia(pinia)
    const business = useBusinessStore()
    business.businesses = [
      { id: 'shop-1', name: 'Care Pharmacy', business_type: 'pharmacy', country_code: 'GH', timezone: 'Africa/Accra', currency_code: 'GHS', minor_unit: 2, role: 'owner' },
    ] as never
    business.select('shop-1')

    const wrapper = mount(PharmacyView, { global: { plugins: [pinia, i18n], stubs } })
    await flushPromises()

    expect(wrapper.get('[data-testid="pharmacy-expired-count"]').text()).toBe('1')
    const rows = wrapper.findAll('[data-testid="pharmacy-batch-row"]')
    expect(rows).toHaveLength(2)
    expect(rows[0]?.text()).toContain('Panadol 500mg')
    expect(rows[0]?.text()).toContain('Paracetamol')
    expect(rows[0]?.text()).toContain('BN-01')

    await wrapper.get('[data-testid="pharmacy-writeoff-btn"]').trigger('click')
    await wrapper.get('[data-testid="pharmacy-confirm-writeoff"]').trigger('click')
    await flushPromises()
    expect(rpc.calls.some((c) => c.name === 'rpc_write_off_expired' && c.params.p_batch_id === 'b-exp')).toBe(true)
  })
})
