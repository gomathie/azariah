import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useBusinessStore } from '@/stores/business'
import ShopPayDetails from '../ShopPayDetails.vue'

const api = vi.hoisted(() => ({
  saved: { bank_name: null, account_name: null, account_number: null, bank_branch: null, momo_number: null, momo_name: null } as Record<string, string | null>,
  calls: [] as Record<string, string | null>[],
  release: null as null | (() => void),
}))

vi.mock('@/features/settings/api', () => ({
  getPayDetails: async () => ({ ...api.saved }),
  setPayDetails: async (_id: string, details: Record<string, string | null>) => {
    api.calls.push(details)
    await new Promise<void>((resolve) => (api.release = resolve))
    return details
  },
}))

async function open() {
  const pinia = createPinia()
  setActivePinia(pinia)
  i18n.global.locale.value = 'en'
  const business = useBusinessStore()
  business.businesses = [
    { id: 'biz', name: 'Wilford Visuals', business_type: 'services', country_code: 'GH', timezone: 'Africa/Accra', currency_code: 'GHS', minor_unit: 2, role: 'owner' },
  ]
  business.currentBusinessId = 'biz'
  const wrapper = mount(ShopPayDetails, { global: { plugins: [pinia, i18n] } })
  await flushPromises()
  return wrapper
}

function field(wrapper: Awaited<ReturnType<typeof open>>, label: string) {
  const l = wrapper.findAll('label').find((each) => each.text() === label)
  return wrapper.find(`#${l?.attributes('for')}`)
}

describe('How customers pay you', () => {
  beforeEach(() => {
    api.calls = []
    api.release = null
  })

  it('a double tap on Save sends the details once', async () => {
    const wrapper = await open()
    await field(wrapper, 'Mobile Money number').setValue('024 123 4567')
    const form = wrapper.find('form')
    await form.trigger('submit')
    await form.trigger('submit')
    expect(api.calls).toHaveLength(1)
    api.release?.()
    await flushPromises()
    expect(wrapper.text()).toContain('Saved. Your invoices now show it.')
  })

  it('says what is missing before anything is sent', async () => {
    const wrapper = await open()
    await field(wrapper, 'Bank name').setValue('GCB Bank')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(api.calls).toHaveLength(0)
    expect(wrapper.text()).toContain('For a bank, fill in the bank name, the account name and the account number.')
  })
})
