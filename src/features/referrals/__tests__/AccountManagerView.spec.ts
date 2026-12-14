import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useBusinessStore } from '@/stores/business'
import AccountManagerView from '../AccountManagerView.vue'
import type { MyEarnings, ReferredShop } from '../api'

const answers = vi.hoisted(() => ({ shops: null as unknown, earnings: null as unknown }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string) => (name === 'rpc_my_referred_shops' ? answers.shops : answers.earnings),
}))
vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ replace: async () => undefined }),
}))

const shop = (over: Partial<ReferredShop>): ReferredShop => ({
  name: 'Sunrise Mini Mart',
  business_type: 'retail',
  joined_at: '2026-11-01T10:00:00Z',
  percent: 5,
  state: 'active',
  plus_until: null,
  plus_days_left: null,
  last_paid_at: null,
  earned_minor: 0,
  currency_code: 'GHS',
  ...over,
})
const nothing: MyEarnings = { totals: [], months: [], rows: [] }

async function open(paymentsOn = true, earningMonths: number | null = null) {
  setActivePinia(createPinia())
  useBusinessStore().accountManager = { code: 'KOFI7', effectivePercent: 5, paymentsOn, holdDays: 14, minPayoutMinor: 5000, earningMonths }
  const wrapper = mount(AccountManagerView, {
    global: { plugins: [i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
  await flushPromises()
  return wrapper
}

describe('the account manager page', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    answers.shops = { total: 0, rows: [] }
    answers.earnings = nothing
  })

  it('shows_code_and_link, and a WhatsApp link that carries it', async () => {
    const wrapper = await open()
    expect(wrapper.find('[data-testid="partner-code"]').text()).toBe('KOFI7')
    expect(wrapper.find('[data-testid="partner-link"]').text()).toMatch(/\/join\/KOFI7$/)
    const share = wrapper.findAll('a').find((a) => a.text() === 'Share on WhatsApp')
    expect(decodeURIComponent(share?.attributes('href') ?? '')).toContain('/join/KOFI7')
    expect(wrapper.text()).toContain('You earn 5% of what your shops pay')
  })

  it('payments_off_note: says nothing is earned yet, only while payments are off', async () => {
    expect((await open(false)).find('[data-testid="partner-payments-off"]').exists()).toBe(true)
    expect((await open(true)).find('[data-testid="partner-payments-off"]').exists()).toBe(false)
  })

  it('formats_money: with nothing earned it shows zeros, not blanks', async () => {
    const wrapper = await open()
    expect(wrapper.find('[data-testid="partner-payable"]').text()).toMatch(/0\.00/)
    expect(wrapper.text()).toContain('No shops yet')
  })

  it('formats_money: what is ready to pay is shown as money', async () => {
    answers.earnings = { ...nothing, totals: [{ currency_code: 'GHS', waiting_minor: 400, payable_minor: 800, paid_out_minor: 0 }] }
    const wrapper = await open()
    expect(wrapper.find('[data-testid="partner-payable"]').text()).toMatch(/8\.00/)
  })

  it('a shop whose Plus ends this week is flagged and gets a ready WhatsApp message', async () => {
    answers.shops = {
      total: 2,
      rows: [
        shop({ name: 'Ama Salon', plus_until: '2026-12-08T00:00:00Z', plus_days_left: 3, percent: 8, earned_minor: 640 }),
        shop({ name: 'Quiet Corner', state: 'active' }),
      ],
    }
    const wrapper = await open()
    const rows = wrapper.findAll('[data-testid="partner-shop"]')
    expect(rows).toHaveLength(2)
    expect(rows[0]?.text()).toContain('Premium ends in 3 days')
    expect(rows[0]?.text()).toContain('your share 8%')
    expect(decodeURIComponent(rows[0]?.find('a').attributes('href') ?? '')).toContain('Ama Salon')
    // A shop that is using Azaria and is not about to lapse needs no message.
    expect(rows[1]?.find('a').exists()).toBe(false)
  })

  it('earning_limit: says how long a shop earns and when each shop stops', async () => {
    answers.shops = {
      total: 2,
      rows: [
        shop({ name: 'Still Earning', earns_until: '2999-01-01T00:00:00Z' }),
        shop({ name: 'Time Over', earns_until: '2020-01-01T00:00:00Z' }),
      ],
    }
    const wrapper = await open(true, 6)
    expect(wrapper.text()).toContain('You earn from a shop for 6 months after it joins.')
    const lines = wrapper.findAll('[data-testid="partner-earns-until"]')
    expect(lines[0]?.text()).toContain('You earn from this shop until')
    expect(lines[1]?.text()).toContain('Your earning time for this shop ended on')
  })

  it('earning_limit: with no limit nothing about it is shown', async () => {
    answers.shops = { total: 1, rows: [shop({ earns_until: null })] }
    const wrapper = await open()
    expect(wrapper.text()).not.toContain('You earn from a shop for')
    expect(wrapper.find('[data-testid="partner-earns-until"]').exists()).toBe(false)
  })

  it('a shop that never started gets a message too', async () => {
    answers.shops = { total: 1, rows: [shop({ state: 'never' })] }
    const row = (await open()).find('[data-testid="partner-shop"]')
    expect(row.text()).toContain('Not started')
    expect(decodeURIComponent(row.find('a').attributes('href') ?? '')).toContain('Record your first sale')
  })
})
