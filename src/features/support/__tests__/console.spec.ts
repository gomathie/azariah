import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { activityOf, type AdminDashboard } from '../api'
import DashboardPanel from '../DashboardPanel.vue'
import Sparkline from '../ui/SparkLine.vue'

const answer = vi.hoisted(() => ({ value: null as unknown }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async () => answer.value,
}))

const empty: AdminDashboard = {
  shops: { total: 0, active: 0, quiet: 0, never: 0, suspended: 0, new_7d: 0, new_prev_7d: 0 },
  accounts: { total: 0, new_7d: 0, new_prev_7d: 0, no_shop: 0, unconfirmed: 0 },
  series: { days: Array.from({ length: 30 }, (_, i) => `2026-11-${String(i + 1).padStart(2, '0')}`), new_shops: Array(30).fill(0), active_shops: Array(30).fill(0) },
  attention: { not_started_count: 0, not_started: [], no_shop_count: 0 },
  recent_shops: [],
  payments_on: false,
  team: 1,
}

const open = async () => {
  const wrapper = mount(DashboardPanel, {
    global: { plugins: [i18n], stubs: { RouterLink: { props: ['to'], template: '<a :data-to="JSON.stringify(to)"><slot /></a>' } } },
  })
  await flushPromises()
  return wrapper
}

describe('Sparkline', () => {
  const ys = (values: number[]) =>
    (mount(Sparkline, { props: { values, label: 'line' } }).find('polyline').attributes('points') ?? '')
      .split(' ')
      .map((p) => Number(p.split(',')[1]))

  it('draws one flat line along the bottom when every value is zero', () => {
    const y = ys(Array(30).fill(0))
    expect(y).toHaveLength(30)
    expect(new Set(y).size).toBe(1)
    expect(y[0]).toBe(30)
  })

  it('puts the largest value at the top', () => {
    const y = ys([0, 5, 10])
    expect(y[2]).toBe(2)
    expect(y[0]).toBe(30)
    expect(y[1]).toBe(16)
  })

  it('is named for screen readers', () => {
    const svg = mount(Sparkline, { props: { values: [1], label: 'New shops' } }).find('svg')
    expect(svg.attributes('role')).toBe('img')
    expect(svg.attributes('aria-label')).toBe('New shops')
  })
})

describe('DashboardPanel', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
  })

  it('dashboard_empty_state: a new database shows zeros and flat lines, no errors and nothing to attend to', async () => {
    answer.value = empty
    const wrapper = await open()
    expect(wrapper.find('[role="alert"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="needs-attention"]').exists()).toBe(false)
    expect(wrapper.findAll('polyline')).toHaveLength(2)
    expect(wrapper.text()).toContain('Free for everyone')
  })

  it('money_tiles_hidden_without_key', async () => {
    answer.value = empty
    expect((await open()).find('[data-testid="tile-money"]').exists()).toBe(false)
    answer.value = {
      ...empty,
      money: { collected_30d: [{ currency_code: 'GHS', amount_minor: 11000 }], paid_30d: 2, pending_over_1d: 1, plus_active: 2, plus_ending_7d: 0, ending: [] },
    }
    const wrapper = await open()
    expect(wrapper.find('[data-testid="tile-money"]').text()).toContain('110.00')
    expect(wrapper.find('[data-testid="needs-attention"]').text()).toContain('1 payment pending for more than a day')
  })

  it('each thing that needs attention links to the list already filtered', async () => {
    answer.value = { ...empty, attention: { not_started_count: 7, not_started: [], no_shop_count: 3 } }
    const wrapper = await open()
    const box = wrapper.find('[data-testid="needs-attention"]')
    expect(box.text()).toContain('7 shops signed up and have not started')
    expect(box.text()).toContain('3 accounts have no shop')
    const links = box.findAll('a').map((a) => a.attributes('data-to'))
    expect(links[0]).toContain('"activity":"never"')
    expect(links[1]).toContain('"filter":"no_shop"')
  })

  it('shows direction against the week before, and nothing when it did not move', async () => {
    answer.value = { ...empty, shops: { ...empty.shops, total: 12, new_7d: 5, new_prev_7d: 2 } }
    const wrapper = await open()
    expect(wrapper.text()).toContain('3 more than last week')
    expect(wrapper.text()).not.toContain('fewer than last week')
  })
})

describe('activityOf', () => {
  const today = new Date('2026-12-05T12:00:00')
  it('uses what the database said when it said so', () => {
    expect(activityOf({ activity: 'quiet', last_entry_date: '2026-12-05' }, today)).toBe('quiet')
  })
  it('works it out for a row from the older list', () => {
    expect(activityOf({ last_entry_date: null }, today)).toBe('never')
    expect(activityOf({ last_entry_date: '2026-12-01' }, today)).toBe('active')
    expect(activityOf({ last_entry_date: '2026-11-20' }, today)).toBe('quiet')
  })
})
