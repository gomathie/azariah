import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { AdminIntegration } from '@/features/support/api'
import { i18n } from '@/i18n'
import IntegrationsPanel from '../IntegrationsPanel.vue'

const rpcMock = vi.hoisted(() => vi.fn<(fn: string, params?: Record<string, unknown>) => Promise<unknown>>())
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: rpcMock,
}))

async function openPanel(
  initial: AdminIntegration = {
    provider: 'google_vision',
    enabled: false,
    has_key: false,
    key_hint: null,
    updated_at: null,
  },
) {
  rpcMock.mockResolvedValueOnce([initial])
  const wrapper = mount(IntegrationsPanel, {
    global: { plugins: [i18n] },
  })
  await flushPromises()
  return wrapper
}

describe('IntegrationsPanel', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    rpcMock.mockReset()
  })

  it('reveals the API key form when toggled on and requires a key before saving', async () => {
    const wrapper = await openPanel()
    expect(wrapper.find('form').exists()).toBe(false)

    await wrapper.find('[role="switch"]').trigger('click')
    expect(wrapper.find('form').exists()).toBe(true)
    expect(rpcMock).toHaveBeenCalledTimes(1)

    await wrapper.find('form').trigger('submit')
    expect(wrapper.find('[role="alert"]').text()).toContain('Enter an API key before turning this integration on.')
    expect(rpcMock).toHaveBeenCalledTimes(1)

    rpcMock.mockResolvedValueOnce({
      provider: 'google_vision',
      enabled: true,
      has_key: true,
      key_hint: '...5678',
      updated_at: '2026-12-12T12:00:00Z',
    })
    await wrapper.find('input[type="password"]').setValue('  AIzaKey5678  ')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(rpcMock).toHaveBeenLastCalledWith('rpc_admin_set_integration', {
      p_provider: 'google_vision',
      p_enabled: true,
      p_api_key: 'AIzaKey5678',
      p_clear_key: false,
    })
    expect(wrapper.text()).toContain('Saved key ending ...5678.')
    expect((wrapper.find('input[type="password"]').element as HTMLInputElement).value).toBe('')
  })

  it('switches off immediately when a key is already stored and supports removing the key', async () => {
    const wrapper = await openPanel({
      provider: 'google_vision',
      enabled: true,
      has_key: true,
      key_hint: '...9999',
      updated_at: '2026-12-12T12:00:00Z',
    })

    rpcMock.mockResolvedValueOnce({
      provider: 'google_vision',
      enabled: false,
      has_key: true,
      key_hint: '...9999',
      updated_at: '2026-12-12T12:01:00Z',
    })
    await wrapper.find('[role="switch"]').trigger('click')
    await flushPromises()
    expect(rpcMock).toHaveBeenLastCalledWith('rpc_admin_set_integration', {
      p_provider: 'google_vision',
      p_enabled: false,
      p_api_key: null,
      p_clear_key: false,
    })

    rpcMock.mockResolvedValueOnce({
      provider: 'google_vision',
      enabled: true,
      has_key: true,
      key_hint: '...9999',
      updated_at: '2026-12-12T12:02:00Z',
    })
    await wrapper.find('[role="switch"]').trigger('click')
    await flushPromises()

    rpcMock.mockResolvedValueOnce({
      provider: 'google_vision',
      enabled: false,
      has_key: false,
      key_hint: null,
      updated_at: '2026-12-12T12:03:00Z',
    })
    await wrapper.find('[data-testid="integration-clear"]').trigger('click')
    await flushPromises()
    expect(rpcMock).toHaveBeenLastCalledWith('rpc_admin_set_integration', {
      p_provider: 'google_vision',
      p_enabled: false,
      p_api_key: null,
      p_clear_key: true,
    })
  })
})
