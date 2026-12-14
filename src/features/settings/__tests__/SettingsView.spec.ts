import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useBusinessStore, type Business } from '@/stores/business'
import SettingsView from '../SettingsView.vue'

const billing = vi.hoisted(() => ({
  status: { payments_on: false, plus_until: null, has_plus: true, in_grace: false, trial_available: false, can_pay: true, products: [], payments: [] } as Record<string, unknown>,
}))

vi.mock('@/features/billing/api', () => ({ getBillingStatus: async () => billing.status }))
vi.mock('@/lib/offline/queue', () => ({ listPending: async () => [] }))
vi.mock('vue-router', async (original) => ({ ...(await original<typeof import('vue-router')>()), useRouter: () => ({ replace: async () => undefined }) }))

const shop = (role: Business['role']): Business => ({
  id: 'biz',
  name: 'Ama Shop',
  business_type: 'retail',
  country_code: 'GH',
  timezone: 'Africa/Accra',
  currency_code: 'GHS',
  minor_unit: 2,
  role,
})

async function open(role: Business['role']) {
  const pinia = createPinia()
  setActivePinia(pinia)
  i18n.global.locale.value = 'en'
  const business = useBusinessStore()
  business.businesses = [shop(role)]
  business.currentBusinessId = 'biz'
  const wrapper = mount(SettingsView, {
    global: { plugins: [pinia, i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
  await flushPromises()
  return wrapper
}

describe('SettingsView', () => {
  beforeEach(() => {
    billing.status = { payments_on: false, plus_until: null, has_plus: true, in_grace: false, trial_available: false, can_pay: true, products: [], payments: [] }
  })

  it('an owner sees six groups, with the data download as a quiet row', async () => {
    const wrapper = await open('owner')
    expect(wrapper.findAll('section').map((s) => s.attributes('data-testid'))).toEqual([
      'group-shop',
      'group-plus',
      'group-phone',
      'group-you',
      'group-help',
      'group-records',
    ])
    expect(wrapper.find('[data-testid="group-records"]').text()).toContain('Download all my data')
  })

  it('staff do not see "Your records"', async () => {
    const wrapper = await open('staff')
    expect(wrapper.find('[data-testid="group-records"]').exists()).toBe(false)
    expect(wrapper.findAll('section')).toHaveLength(5)
  })

  it('with payments off the Plus row reads "Free for now"', async () => {
    const wrapper = await open('owner')
    expect(wrapper.find('[data-testid="group-plus"]').text()).toContain('Free for now')
  })

  it('with payments on and an unused trial the Plus row reads "Try it free"', async () => {
    billing.status = { ...billing.status, payments_on: true, has_plus: false, trial_available: true }
    const wrapper = await open('owner')
    expect(wrapper.find('[data-testid="group-plus"]').text()).toContain('Try it free')
  })

  it('read aloud sits under Azaria Plus, and is switched off without Plus', async () => {
    const wrapper = await open('owner')
    const row = wrapper.find('[data-testid="group-plus"] [data-testid="listen-row"]')
    expect(row.exists()).toBe(true)
    expect(row.text()).toContain('Read aloud')
    billing.status = { ...billing.status, payments_on: true, has_plus: false, trial_available: true }
    const without = await open('owner')
    expect(without.find('[data-testid="listen-row"]').text()).toContain('Part of Azaria Premium')
  })

  it('says everything is sent when nothing waits on this phone', async () => {
    const wrapper = await open('owner')
    expect(wrapper.find('[data-testid="group-phone"]').text()).toContain('Everything is sent')
  })

  it('leaves Staff to Shop details, and Privacy to About', async () => {
    const text = (await open('owner')).text()
    expect(text).not.toContain('Who can use this shop')
    expect(text).not.toContain('Privacy')
  })
})
