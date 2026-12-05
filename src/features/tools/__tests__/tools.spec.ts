import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import en from '@/i18n/en.json'
import { EARLY_FEATURES } from '@/features/tools/api'
import { resetFeaturesForTests, useFeatures } from '@/features/tools/features'
import { safeColour, safeLogo } from '@/features/tools/logo'
import ToolsView from '@/features/tools/ToolsView.vue'
import WeekView from '@/features/tools/WeekView.vue'
import { useBusinessStore } from '@/stores/business'

const answers = vi.hoisted(() => ({ value: {} as Record<string, unknown>, fail: [] as string[] }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string) => {
    if (answers.fail.includes(name)) throw new Error('down')
    return answers.value[name] ?? null
  },
}))

const stubs = {
  PageHeader: true,
  RouterLink: { props: ['to'], template: '<a :data-to="JSON.stringify(to)"><slot /></a>' },
}

function shop(role: 'owner' | 'manager' | 'staff' | 'viewer' = 'owner') {
  const pinia = createPinia()
  setActivePinia(pinia)
  const business = useBusinessStore()
  business.businesses = [
    { id: 'shop-1', name: 'Sunrise Mini Mart', business_type: 'retail', country_code: 'GH', timezone: 'Africa/Accra', currency_code: 'GHS', minor_unit: 2, role },
  ] as never
  business.select('shop-1')
  return pinia
}

describe('early features', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    resetFeaturesForTests()
    answers.value = {}
    answers.fail = []
  })

  it('has a name and a line of help for every feature', () => {
    for (const feature of EARLY_FEATURES) {
      expect((en.tools.names as Record<string, string>)[feature]).toBeTruthy()
      expect((en.tools.about as Record<string, string>)[feature]).toBeTruthy()
    }
  })

  it('shows nothing when the database is down or does not know early features', async () => {
    shop()
    answers.fail = ['rpc_my_features']
    const features = useFeatures()
    await features.ensure()
    expect(features.features.value).toEqual([])
    expect(features.has('stock')).toBe(false)
  })

  it('ignores a feature name it does not know', async () => {
    shop()
    answers.value = { rpc_my_features: ['stock', 'teleport'] }
    const features = useFeatures()
    await features.ensure()
    expect(features.features.value).toEqual(['stock'])
  })

  it('lists only the tools that are on, and only those the person may open', async () => {
    const pinia = shop('staff')
    answers.value = { rpc_my_features: ['collect', 'loan_record', 'tax', 'stock'] }
    const wrapper = mount(ToolsView, { global: { plugins: [pinia, i18n], stubs } })
    await flushPromises()
    expect(wrapper.find('[data-testid="tool-collect"]').exists()).toBe(true)
    expect(wrapper.find('[data-testid="tool-stock"]').exists()).toBe(true)
    // The lender statement is the owner's, and tax is for the owner or manager.
    expect(wrapper.find('[data-testid="tool-loan_record"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="tool-tax"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="tool-branding"]').exists()).toBe(false)
  })

  it('says so when no tool is on', async () => {
    const pinia = shop()
    answers.value = { rpc_my_features: [] }
    const wrapper = mount(ToolsView, { global: { plugins: [pinia, i18n], stubs } })
    await flushPromises()
    expect(wrapper.find('[data-testid="tools-empty"]').exists()).toBe(true)
  })

  it('tells the week in sentences and never works out a profit', async () => {
    const pinia = shop()
    answers.value = {
      rpc_week_summary: {
        from: '2026-11-29', to: '2026-12-05', sales_minor: 50000, sales_count: 4, sales_before_minor: 30000,
        received_minor: 5000, spent_minor: 20000, spent_before_minor: 0, best_day: '2026-12-03', best_day_minor: 25000,
        owing_count: 2, owing_minor: 7000,
      },
    }
    const wrapper = mount(WeekView, { global: { plugins: [pinia, i18n], stubs: { ...stubs, ListenButton: true } } })
    await flushPromises()
    const text = wrapper.find('[data-testid="week-sentences"]').text()
    expect(text).toContain('in 4 sales')
    expect(text).toContain('more than the week before')
    expect(text).toContain('2 customers still owe you')
    expect(text.toLowerCase()).not.toContain('profit')
    // 500 sold and 200 spent: the difference, 300, is never shown.
    expect(text).not.toMatch(/300\.00/)
  })

  it('uses a logo or a colour only when it is exactly what the database allows', () => {
    expect(safeLogo('data:image/png;base64,iVBORw0KGgo=')).toBe('data:image/png;base64,iVBORw0KGgo=')
    expect(safeLogo('data:image/svg+xml;base64,PHN2Zz4=')).toBeNull()
    expect(safeLogo('javascript:alert(1)')).toBeNull()
    expect(safeLogo('https://example.com/logo.png')).toBeNull()
    expect(safeColour('#aa3300')).toBe('#aa3300')
    expect(safeColour('red; background:url(x)')).toBeNull()
    expect(safeColour('#AA3300')).toBeNull()
  })
})
