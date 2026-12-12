import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { createMemoryHistory, createRouter } from 'vue-router'
import { i18n } from '@/i18n'
import { useBusinessStore } from '@/stores/business'
import SupportConsoleView from '../SupportConsoleView.vue'

vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async () => null,
}))

const panel = (name: string) => ({ template: `<div data-panel="${name}" />` })

const open = async (ownShopsOnly: boolean, address = '/support', superAdmin = false) => {
  const pinia = createPinia()
  setActivePinia(pinia)
  const business = useBusinessStore()
  business.platformAdmin = true
  business.superAdmin = superAdmin
  business.adminRights = ['view_shops', 'plus']
  business.ownShopsOnly = ownShopsOnly
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/support', name: 'support-console', component: SupportConsoleView },
      { path: '/guide/:which', name: 'guide', component: panel('guide') },
      { path: '/', name: 'home', component: panel('home') },
    ],
  })
  await router.push(address)
  const wrapper = mount(SupportConsoleView, {
    global: {
      plugins: [pinia, router, i18n],
      stubs: {
        PageHeader: true,
        BrandMark: true,
        DashboardPanel: panel('overview'),
        ShopsPanel: panel('shops'),
        AccountsPanel: panel('accounts'),
        IntegrationsPanel: panel('integrations'),
      },
    },
  })
  await flushPromises()
  return wrapper
}

describe('SupportConsoleView', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
  })

  it('opens an ordinary admin on the overview, with shops and accounts beside it', async () => {
    const wrapper = await open(false)
    expect(wrapper.find('[data-panel="overview"]').exists()).toBe(true)
    expect(wrapper.find('aside').text()).toContain('Accounts')
    expect(wrapper.find('[data-testid="own-shops-only"]').exists()).toBe(false)
  })

  it('opens an admin who is an account manager on their shops, with no overview and no accounts', async () => {
    const wrapper = await open(true)
    expect(wrapper.find('[data-panel="shops"]').exists()).toBe(true)
    expect(wrapper.find('[data-panel="overview"]').exists()).toBe(false)
    expect(wrapper.find('aside').text()).not.toContain('Accounts')
    expect(wrapper.find('[data-testid="own-shops-only"]').text()).toBe('You see only the shops you brought to Azaria.')
  })

  it('does not open the accounts section for them from a typed address', async () => {
    const wrapper = await open(true, '/support?section=accounts')
    expect(wrapper.find('[data-panel="accounts"]').exists()).toBe(false)
    expect(wrapper.find('[data-panel="shops"]').exists()).toBe(true)
  })

  it('keeps mobile tabs swipeable without a visible scrollbar', async () => {
    const wrapper = await open(false)
    const mobileNav = wrapper.find('nav.md\\:hidden')
    expect(mobileNav.exists()).toBe(true)
    expect(mobileNav.classes()).toContain('overflow-x-auto')
    expect(mobileNav.classes()).toContain('no-scrollbar')
  })

  it('shows the integrations section to superadmins only', async () => {
    const staff = await open(false, '/support?section=integrations', false)
    expect(staff.find('aside').text()).not.toContain('Integrations')
    expect(staff.find('[data-panel="integrations"]').exists()).toBe(false)

    const superAdmin = await open(false, '/support?section=integrations', true)
    expect(superAdmin.find('aside').text()).toContain('Integrations')
    expect(superAdmin.find('[data-panel="integrations"]').exists()).toBe(true)
  })
})
