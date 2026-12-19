import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { useBusinessStore } from '@/stores/business'
import HomeView from '../HomeView.vue'

// Extra keys a test wants on the dashboard answer, such as what is owed on loans.
const extra = vi.hoisted(() => ({ value: {} as Record<string, number> }))
const balance = vi.hoisted(() => ({ cash: 15500 }))

vi.mock('@/features/dashboard/api', () => ({
  getDashboard: async () => ({
    ...extra.value,
    sales_minor: 20000,
    money_received_minor: 20000,
    operating_expenses_minor: 2500,
    stock_purchases_minor: 8000,
    net_cash_movement_minor: 26500,
    customer_debts_minor: 0,
    accounts: [{ id: 'cash', name: 'Cash', type: 'cash', balance_minor: balance.cash }],
  }),
}))

vi.mock('@/features/daybook/api', () => ({
  getDaybook: async () => ({ rows: [], nextCursor: null }),
}))

describe('HomeView', () => {
  let pinia: ReturnType<typeof createPinia>

  beforeEach(() => {
    extra.value = {}
    balance.cash = 15500
    pinia = createPinia()
    setActivePinia(pinia)
    i18n.global.locale.value = 'en'
    const business = useBusinessStore()
    business.businesses = [
      {
        id: 'biz',
        name: 'Ama Shop',
        business_type: 'retail',
        country_code: 'GH',
        timezone: 'Africa/Accra',
        currency_code: 'GHS',
        minor_unit: 2,
        role: 'owner',
      },
    ]
    business.currentBusinessId = 'biz'
  })

  it('shows the cash picture and does not present sales minus spending as profit', async () => {
    const wrapper = mount(HomeView, {
      global: {
        plugins: [pinia, i18n],
        stubs: { RouterLink: { template: '<a><slot /></a>' } },
      },
    })
    await flushPromises()
    const text = wrapper.text()
    expect(text).toContain('Sales')
    expect(text).toContain('Money received')
    expect(text).toContain('Operating expenses paid')
    expect(text).toContain('Stock purchases paid')
    expect(text).toContain('Net cash movement')
    expect(text).toContain('Customer debts')
    expect(text).toContain('is not your profit')
    expect(text).not.toMatch(/Sales\s*[−-]\s*Spending\s*=\s*Profit/)
  })

  const mountHome = () =>
    mount(HomeView, {
      global: { plugins: [pinia, i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
    })

  it('shows what is owed on loans when the shop owes something', async () => {
    extra.value = { loans_owed_minor: 75000 }
    const wrapper = mountHome()
    await flushPromises()
    const card = wrapper.find('[data-testid="home-loans"]')
    expect(card.exists()).toBe(true)
    expect(card.text()).toContain('You owe on loans')
    expect(card.text()).toContain('750.00')
  })

  it('shows nothing about loans when nothing is owed, or the database is older', async () => {
    extra.value = { loans_owed_minor: 0 }
    const none = mountHome()
    await flushPromises()
    expect(none.find('[data-testid="home-loans"]').exists()).toBe(false)

    extra.value = {}
    const older = mountHome()
    await flushPromises()
    expect(older.find('[data-testid="home-loans"]').exists()).toBe(false)
  })

  it('marks a balance below zero in red with words for a screen reader, and leaves other balances alone', async () => {
    const fine = mountHome()
    await flushPromises()
    expect(fine.find('[data-testid="balance-below-zero"]').exists()).toBe(false)

    balance.cash = -7500
    const short = mountHome()
    await flushPromises()
    // The total and the account it comes from.
    const marks = short.findAll('[data-testid="balance-below-zero"]')
    expect(marks).toHaveLength(2)
    expect(marks[0]!.classes()).toContain('text-red-700')
    expect(marks[0]!.text()).toContain('Below zero')
    expect(marks[0]!.text()).toContain('75.00')
  })
})
