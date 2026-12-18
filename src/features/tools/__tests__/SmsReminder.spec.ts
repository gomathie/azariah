import { flushPromises, mount } from '@vue/test-utils'
import { describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import SmsReminder from '@/features/tools/SmsReminder.vue'
import { canSms } from '@/features/tools/smsApi'
import { RpcError } from '@/lib/supabase/rpc'

const sms = vi.hoisted(() => ({
  calls: [] as string[],
  next: null as null | (() => Promise<unknown>),
}))

vi.mock('@/features/tools/smsApi', async (original) => ({
  ...(await original<typeof import('@/features/tools/smsApi')>()),
  sendReminderSms: (_b: string, _c: string, operationId: string) => {
    sms.calls.push(operationId)
    return sms.next ? sms.next() : Promise.resolve({ state: 'sent', used: 1, limit: 50 })
  },
}))

const customer = {
  contact_id: 'c-1', name: 'Kofi', phone: '0241112222', outstanding_minor: 5000,
  oldest_date: '2026-12-01', days_owing: 17, last_reminded_at: null, due: true,
}

function make(left = 49) {
  return mount(SmsReminder, {
    props: { businessId: 'b-1', customer, shop: 'Sunrise Mini Mart', currency: 'GHS', momoNumber: '0241234567', left },
    global: { plugins: [i18n] },
  })
}

describe('SmsReminder', () => {
  it('shows the words before sending, and a double tap sends once', async () => {
    sms.calls = []
    let release: (v: unknown) => void = () => {}
    sms.next = () => new Promise((r) => (release = r))
    const w = make()
    await w.get('[data-testid="sms-open"]').trigger('click')
    expect(w.get('[data-testid="sms-preview"]').text()).toContain('you owe Sunrise Mini Mart GHS 50.00')
    await w.get('[data-testid="sms-send"]').trigger('click')
    await w.get('[data-testid="sms-send"]').trigger('click')
    release({ state: 'sent', used: 2, limit: 50 })
    await flushPromises()
    expect(sms.calls).toHaveLength(1)
    expect(w.find('[data-testid="sms-sent"]').exists()).toBe(true)
    expect(w.emitted('sent')?.[0]).toEqual([{ state: 'sent', used: 2, limit: 50 }])
  })

  it('a retry after a failure reuses the same operation id', async () => {
    sms.calls = []
    let first = true
    sms.next = () => {
      if (first) {
        first = false
        return Promise.reject(new RpcError('network', 'x'))
      }
      return Promise.resolve({ state: 'maybe_sent', used: 1, limit: 50 })
    }
    const w = make()
    await w.get('[data-testid="sms-open"]').trigger('click')
    await w.get('[data-testid="sms-send"]').trigger('click')
    await flushPromises()
    expect(w.find('[data-testid="sms-problem"]').exists()).toBe(true)
    await w.get('[data-testid="sms-send"]').trigger('click')
    await flushPromises()
    expect(sms.calls).toHaveLength(2)
    expect(sms.calls[0]).toBe(sms.calls[1])
    expect(w.find('[data-testid="sms-maybe"]').exists()).toBe(true)
  })

  it('offers WhatsApp when none are left', async () => {
    sms.next = () => Promise.reject(new RpcError('AZ_SMS_USED_UP', 'x'))
    const w = make()
    await w.get('[data-testid="sms-open"]').trigger('click')
    await w.get('[data-testid="sms-send"]').trigger('click')
    await flushPromises()
    expect(w.get('[data-testid="sms-problem"]').text()).toContain('WhatsApp')
    expect(make(0).find('[data-testid="sms-none-left"]').exists()).toBe(true)
  })

  it('knows a Ghana number', () => {
    expect(canSms('024 111 2222')).toBe(true)
    expect(canSms('+233 20 111 2222')).toBe(true)
    expect(canSms('+44 7700 900123')).toBe(false)
    expect(canSms(null)).toBe(false)
  })
})
