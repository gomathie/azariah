import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useBusinessStore } from '@/stores/business'
import type { DirectoryShopRow } from '../api'
import ShopDrawer from '../ShopDrawer.vue'

const calls = vi.hoisted(() => ({
  list: [] as { name: string; params: Record<string, unknown> }[],
  hold: null as Promise<void> | null,
}))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    calls.list.push({ name, params })
    if (calls.hold) await calls.hold
    if (name === 'rpc_admin_set_business_type') return { id: params.p_business_id, business_type: params.p_business_type }
    return null
  },
}))
vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ push: async () => undefined }),
}))

const shop: DirectoryShopRow = {
  id: 'shop-1', name: 'Sunrise Mini Mart', business_type: 'retail', country_code: 'GH', currency_code: 'GHS',
  status: 'active', created_at: '2026-11-01T00:00:00Z', owner_email: 'owner@example.test', member_count: 1,
  last_entry_date: null, support_expires_at: null, plus_until: null, payments_mode: 'default', plus_mode: 'default',
}

async function open(rights: string[], over: Partial<DirectoryShopRow> = {}) {
  setActivePinia(createPinia())
  const business = useBusinessStore()
  business.platformAdmin = true
  business.adminRights = rights
  const wrapper = mount(ShopDrawer, { props: { shop: { ...shop, ...over }, generalOn: true }, global: { plugins: [i18n] } })
  await flushPromises()
  return wrapper
}

describe('Azaria Plus for one shop, in the shop panel', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    calls.list = []
    calls.hold = null
  })

  it('needs_the_right: an admin without the plus right sees no control', async () => {
    expect((await open(['view_shops', 'billing'])).find('[data-testid="shop-plus"]').exists()).toBe(false)
    expect((await open(['view_shops', 'plus'])).find('[data-testid="shop-plus"]').exists()).toBe(true)
  })

  it('reason_needed: nothing is sent until a reason is typed, then the mode and reason go together', async () => {
    const wrapper = await open(['view_shops', 'plus'])
    const box = wrapper.find('[data-testid="shop-plus"]')
    expect(box.text()).toContain('The usual rule')
    await box.findAll('button').find((b) => b.text() === 'Switch Premium on')?.trigger('click')
    await box.find('form').trigger('submit')
    await flushPromises()
    expect(calls.list.some((c) => c.name === 'rpc_admin_set_business_plus')).toBe(false)
    await box.find('input').setValue('Demo for the market day')
    await box.find('form').trigger('submit')
    await flushPromises()
    const sent = calls.list.find((c) => c.name === 'rpc_admin_set_business_plus')
    expect(sent?.params).toEqual({ p_business_id: 'shop-1', p_mode: 'on', p_reason: 'Demo for the market day' })
    expect(wrapper.emitted('changed')?.[0]?.[0]).toMatchObject({ plus_mode: 'on' })
  })

  it('needs_edit_shops: only an admin who may change a shop sees the kind control', async () => {
    expect((await open(['view_shops', 'plus'])).find('[data-testid="shop-kind-change"]').exists()).toBe(false)
    expect((await open(['view_shops', 'edit_shops'])).find('[data-testid="shop-kind-change"]').exists()).toBe(true)
  })

  it('kind_reason_needed: nothing is sent until a different kind and a reason are given, then one id is kept', async () => {
    const wrapper = await open(['view_shops', 'edit_shops'])
    await wrapper.find('[data-testid="shop-kind-change"]').trigger('click')
    const form = wrapper.find('[data-testid="shop-kind-form"]')
    await form.trigger('submit')
    await flushPromises()
    expect(calls.list.some((c) => c.name === 'rpc_admin_set_business_type')).toBe(false)
    await form.find('select').setValue('salon')
    await form.find('input').setValue('Wrong kind at set-up')
    let release: () => void = () => undefined
    calls.hold = new Promise<void>((resolve) => {
      release = resolve
    })
    const first = form.trigger('submit')
    const second = form.trigger('submit')
    await flushPromises()
    const sent = calls.list.filter((c) => c.name === 'rpc_admin_set_business_type')
    expect(sent).toHaveLength(1)
    release()
    await Promise.all([first, second])
    await flushPromises()
    expect(sent[0]?.params).toMatchObject({
      p_business_id: 'shop-1',
      p_business_type: 'salon',
      p_reason: 'Wrong kind at set-up',
    })
    expect(typeof sent[0]?.params.p_client_operation_id).toBe('string')
    expect(wrapper.emitted('changed')?.[0]?.[0]).toMatchObject({ business_type: 'salon' })
  })

  it('a shop switched off can go back to the usual rule with one tap and no reason', async () => {
    const wrapper = await open(['view_shops', 'plus'], { plus_mode: 'off' })
    const box = wrapper.find('[data-testid="shop-plus"]')
    expect(box.text()).toContain('Switched off by the team')
    await box.findAll('button').find((b) => b.text() === 'Go back to the usual rule')?.trigger('click')
    await flushPromises()
    expect(calls.list.find((c) => c.name === 'rpc_admin_set_business_plus')?.params).toEqual({ p_business_id: 'shop-1', p_mode: 'default', p_reason: null })
  })
})
