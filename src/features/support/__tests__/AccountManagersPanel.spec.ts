import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import AccountManagersPanel from '../AccountManagersPanel.vue'
import { parsePercent, type AccountManagerRow } from '../api'

const calls = vi.hoisted(() => ({ list: [] as { name: string; params: Record<string, unknown> }[], answers: {} as Record<string, unknown> }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    calls.list.push({ name, params })
    return calls.answers[name] ?? null
  },
}))

const manager = (over: Partial<AccountManagerRow>): AccountManagerRow => ({
  user_id: 'am-1',
  email: 'kofi@example.test',
  name: 'Kofi',
  code: 'KOFI7',
  percent: null,
  effective_percent: 5,
  active: true,
  note: null,
  created_at: '2026-12-01T00:00:00Z',
  shop_count: 2,
  money: [],
  ...over,
})

async function open() {
  const wrapper = mount(AccountManagersPanel, { global: { plugins: [i18n] } })
  await flushPromises()
  return wrapper
}

describe('parsePercent', () => {
  it('reads a rate, with a dot or a comma', () => {
    expect(parsePercent('5')).toBe(5)
    expect(parsePercent(' 7,5 ')).toBe(7.5)
    expect(parsePercent('')).toBeNull()
  })
  it('refuses what is not a rate between 0 and 50', () => {
    expect(parsePercent('51')).toBeUndefined()
    expect(parsePercent('5.555')).toBeUndefined()
    expect(parsePercent('-1')).toBeUndefined()
    expect(parsePercent('five')).toBeUndefined()
  })
})

describe('AccountManagersPanel', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    calls.list = []
    calls.answers = {
      rpc_admin_list_account_managers: {
        settings: { default_percent: 5, hold_days: 14, min_payout_minor: 5000, earning_months: null },
        rows: [manager({}), manager({ user_id: 'am-2', email: 'ama@example.test', code: 'AMA22', percent: 12.5, effective_percent: 12.5 })],
      },
      rpc_admin_list_unassigned_shops: [
        { business_id: 'shop-1', name: 'Sunrise Mini Mart', business_type: 'retail', created_at: '2026-12-02T00:00:00Z', owner_email: 'owner@example.test', shop_phone: null, heard_from: 'Ama, 024 555 0101' },
      ],
      rpc_admin_list_payouts: {
        min_payout_minor: 5000,
        groups: [
          {
            account_manager_id: 'am-1', email: 'kofi@example.test', name: 'Kofi', currency_code: 'GHS', total_minor: 700, count: 2, above_minimum: false,
            rows: [
              { id: 'c-1', shop_name: 'Sunrise Mini Mart', base_amount_minor: 8000, percent: 5, amount_minor: 400, created_at: '2026-11-01T00:00:00Z' },
              { id: 'c-2', shop_name: 'Sunrise Mini Mart', base_amount_minor: 6000, percent: 5, amount_minor: 300, created_at: '2026-11-02T00:00:00Z' },
            ],
          },
        ],
      },
    }
  })

  it('lists_managers_with_effective_rate: a manager with no rate shows the default', async () => {
    const rows = (await open()).findAll('[data-testid="manager-row"]')
    expect(rows).toHaveLength(2)
    expect(rows[0]?.find('[data-testid="manager-rate"]').text()).toBe('5% (the default)')
    expect(rows[1]?.find('[data-testid="manager-rate"]').text()).toBe('12.5% (own rate)')
  })

  it('assign_needs_reason: Assign stays off until a manager is chosen and a reason typed', async () => {
    const wrapper = await open()
    const card = wrapper.find('[data-testid="unassigned-shop"]')
    expect(card.text()).toContain('Ama, 024 555 0101')
    const button = card.find('button[type="submit"]')
    expect(button.attributes('disabled')).toBeDefined()
    await card.find('select').setValue('am-2')
    expect(button.attributes('disabled')).toBeDefined()
    await card.find('input').setValue('Ama is her sister')
    expect(button.attributes('disabled')).toBeUndefined()
    await card.find('form').trigger('submit')
    await flushPromises()
    const sent = calls.list.find((c) => c.name === 'rpc_admin_assign_shop')
    expect(sent?.params).toMatchObject({ p_business_id: 'shop-1', p_account_manager_id: 'am-2', p_reason: 'Ama is her sister' })
  })

  it('mark_paid_needs_reference: no payout is recorded without a transaction number, and it sends every share', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(true)
    const wrapper = await open()
    const group = wrapper.find('[data-testid="payout-group"]')
    expect(group.text()).toContain('Below the minimum')
    const button = group.find('button[type="submit"]')
    expect(button.attributes('disabled')).toBeDefined()
    await group.find('input').setValue('MOMO-123')
    expect(button.attributes('disabled')).toBeUndefined()
    await group.find('form').trigger('submit')
    await flushPromises()
    const sent = calls.list.find((c) => c.name === 'rpc_admin_mark_commissions_paid')
    expect(sent?.params).toEqual({ p_ids: ['c-1', 'c-2'], p_reference: 'MOMO-123' })
  })

  it('a payout the admin does not confirm is not recorded', async () => {
    vi.spyOn(window, 'confirm').mockReturnValue(false)
    const wrapper = await open()
    const group = wrapper.find('[data-testid="payout-group"]')
    await group.find('input').setValue('MOMO-123')
    await group.find('form').trigger('submit')
    await flushPromises()
    expect(calls.list.some((c) => c.name === 'rpc_admin_mark_commissions_paid')).toBe(false)
  })

  it('a rate that is not a rate is refused before anything is sent', async () => {
    const wrapper = await open()
    const form = wrapper.findAll('form').find((f) => f.text().includes('Add an account manager'))
    const inputs = form?.findAll('input') ?? []
    await inputs[0]?.setValue('new@example.test')
    await inputs[1]?.setValue('80')
    await form?.trigger('submit')
    await flushPromises()
    expect(wrapper.text()).toContain('Type a rate between 0 and 50')
    expect(calls.list.some((c) => c.name === 'rpc_admin_save_account_manager')).toBe(false)
  })
  it('earning_months: a limit that is not 1 to 120 whole months is refused before anything is sent', async () => {
    const wrapper = await open()
    const form = wrapper.findAll('form').find((f) => f.find('[data-testid="am-earning-months"]').exists())
    const months = form?.find('[data-testid="am-earning-months"]')
    await (months?.element.tagName === 'INPUT' ? months : months?.find('input'))?.setValue('0')
    await form?.trigger('submit')
    await flushPromises()
    expect(calls.list.some((c) => c.name === 'rpc_admin_save_commission_settings')).toBe(false)
  })

  it('earning_months: the limit is sent with the other rules, and empty means no limit', async () => {
    const confirm = vi.spyOn(window, 'confirm').mockReturnValue(true)
    const wrapper = await open()
    const form = wrapper.findAll('form').find((f) => f.find('[data-testid="am-earning-months"]').exists())
    const months = form?.find('[data-testid="am-earning-months"]')
    const input = months?.element.tagName === 'INPUT' ? months : months?.find('input')
    await form?.trigger('submit')
    await flushPromises()
    await input?.setValue('12')
    await form?.trigger('submit')
    await flushPromises()
    const sent = calls.list.filter((c) => c.name === 'rpc_admin_save_commission_settings').map((c) => c.params.p_earning_months)
    expect(sent).toEqual([null, 12])
    confirm.mockRestore()
  })
})
