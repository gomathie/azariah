import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import BulkDeleteShops from '../BulkDeleteShops.vue'

const calls = vi.hoisted(() => ({
  list: [] as { name: string; params: Record<string, unknown> }[],
  release: null as (() => void) | null,
}))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string, params: Record<string, unknown>) => {
    calls.list.push({ name, params })
    await new Promise<void>((resolve) => (calls.release = resolve))
    return { deleted: (params.p_business_ids as string[]).length, missing: 0 }
  },
}))

function form() {
  return mount(BulkDeleteShops, { props: { ids: ['a', 'b'] }, global: { plugins: [i18n] } })
}

describe('deleting several shops at once', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    calls.list = []
    calls.release = null
  })

  it('count_must_match: nothing is sent until the number of shops and a reason are typed', async () => {
    const wrapper = form()
    const inputs = wrapper.findAll('input')
    await inputs[0]!.setValue('3')
    await inputs[1]!.setValue('copies')
    await wrapper.find('form').trigger('submit')
    expect(calls.list).toHaveLength(0)
    expect(wrapper.text()).toContain('Type the number of shops')
  })

  it('double_tap_deletes_once: a second tap while saving sends nothing, and the batch keeps one operation id', async () => {
    const wrapper = form()
    const inputs = wrapper.findAll('input')
    await inputs[0]!.setValue('2')
    await inputs[1]!.setValue('duplicate copies')
    await wrapper.find('form').trigger('submit')
    await wrapper.find('form').trigger('submit')
    expect(calls.list).toHaveLength(1)
    expect(calls.list[0]!.name).toBe('rpc_admin_delete_shops')
    expect(calls.list[0]!.params).toMatchObject({ p_business_ids: ['a', 'b'], p_count: 2, p_reason: 'duplicate copies' })
    calls.release?.()
    await flushPromises()
    expect(wrapper.emitted('deleted')?.[0]).toEqual([['a', 'b']])
  })
})
