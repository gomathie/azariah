import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import ProfileMenu from '../ProfileMenu.vue'

vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ push: async () => undefined, replace: async () => undefined }),
}))

describe('ProfileMenu', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    i18n.global.locale.value = 'en'
    const auth = useAuthStore()
    auth.session = { user: { id: 'u1', email: 'ama@example.test' } } as never
    const business = useBusinessStore()
    business.businesses = [
      {
        id: 'b1',
        name: 'Ama Shop',
        business_type: 'retail',
        country_code: 'GH',
        timezone: 'Africa/Accra',
        currency_code: 'GHS',
        minor_unit: 2,
        role: 'owner',
      },
    ]
    business.currentBusinessId = 'b1'
  })

  it('lists account and shop links without About Azaria', async () => {
    const wrapper = mount(ProfileMenu, {
      global: {
        plugins: [i18n],
        stubs: { RouterLink: { props: ['to'], template: '<a><slot /></a>' } },
      },
    })

    await wrapper.find('button[aria-haspopup="true"]').trigger('click')
    const text = wrapper.text()
    expect(text).toContain('Profile')
    expect(text).toContain('Settings')
    expect(text).toContain('Money accounts')
    expect(text).toContain('Help')
    expect(text).not.toContain('About Azaria')
  })
})
