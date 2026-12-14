import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import StockView from '@/features/tools/StockView.vue'
import { resetFeaturesForTests } from '@/features/tools/features'
import { useBusinessStore } from '@/stores/business'

const rpc = vi.hoisted(() => ({
  calls: [] as { name: string; params: Record<string, unknown> }[],
  hold: null as null | (() => void),
}))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    rpc.calls.push({ name, params })
    if (name === 'rpc_my_features') return ['stock']
    if (name === 'rpc_stock_list')
      return { items: [{ id: 'milo', name: 'Milo tin', low_at: 0, quantity: 4, sold_30d: 0, low: false, price_minor: null }], low_count: 0 }
    if (name === 'rpc_set_stock_price') await new Promise<void>((done) => (rpc.hold = done))
    return { id: 'milo', price_minor: 2500 }
  },
}))

describe('a selling price on a stock item', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    resetFeaturesForTests()
    rpc.calls = []
    setActivePinia(createPinia())
    const business = useBusinessStore()
    business.businesses = [
      { id: 'shop-1', name: 'Sunrise Mini Mart', business_type: 'retail', country_code: 'GH', timezone: 'Africa/Accra', currency_code: 'GHS', minor_unit: 2, role: 'owner' },
    ] as never
    business.select('shop-1')
  })

  it('saves 25 as 2500 pesewas, once, however many times Save is tapped', async () => {
    const wrapper = mount(StockView, { global: { plugins: [i18n], stubs: { PageHeader: true, RouterLink: true } } })
    await flushPromises()
    expect(wrapper.find('[data-testid="stock-price"]').text()).toBe('No selling price yet')
    await wrapper.find('[data-testid="stock-set-price"]').trigger('click')
    await wrapper.find('[data-testid="stock-price-form"] input').setValue('25')
    await wrapper.find('[data-testid="stock-price-form"]').trigger('submit')
    await wrapper.find('[data-testid="stock-price-form"]').trigger('submit')
    rpc.hold?.()
    await flushPromises()
    const sent = rpc.calls.filter((c) => c.name === 'rpc_set_stock_price')
    expect(sent).toHaveLength(1)
    expect(sent[0]?.params).toMatchObject({ p_business_id: 'shop-1', p_item_id: 'milo', p_price_minor: 2500 })
    expect(typeof sent[0]?.params.p_client_operation_id).toBe('string')
  })
})
