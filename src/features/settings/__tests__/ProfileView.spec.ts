import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { RpcError } from '@/lib/supabase/rpc'
import ProfileView from '../ProfileView.vue'

const authMock = vi.hoisted(() => ({
  user: { id: 'user-1', email: 'kofi@example.test' },
  changePassword: vi.fn<(current: string, next: string) => Promise<void>>(),
}))
const apiMock = vi.hoisted(() => ({
  getMyName: vi.fn<(id: string) => Promise<string>>(),
  setMyName: vi.fn<(id: string, name: string) => Promise<string>>(),
  getMyUsername: vi.fn<() => Promise<string | null>>(),
  setMyUsername: vi.fn<(username: string, operationId: string) => Promise<{ username: string }>>(),
}))
const push = vi.hoisted(() => vi.fn<(to: unknown) => Promise<void>>())

vi.mock('@/stores/auth', () => ({ useAuthStore: () => authMock }))
vi.mock('@/stores/sync', () => ({ useSyncStore: () => ({ sendBeforeLeaving: async () => 0 }) }))
vi.mock('@/features/settings/api', () => apiMock)
vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ push }),
}))

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function open() {
  return mount(ProfileView, {
    global: { plugins: [i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
}

const usernameForm = (wrapper: ReturnType<typeof open>) =>
  wrapper.findAll('form').find((f) => f.find('input[autocomplete="username"]').exists())!

describe('ProfileView username', () => {
  beforeEach(() => {
    apiMock.getMyName.mockReset().mockResolvedValue('Kofi')
    apiMock.setMyName.mockReset()
    apiMock.getMyUsername.mockReset()
    apiMock.setMyUsername.mockReset()
    push.mockReset()
    i18n.global.locale.value = 'en'
  })

  it('shows the chosen username as a plain line with no form', async () => {
    apiMock.getMyUsername.mockResolvedValue('kofi.shop')
    const wrapper = open()
    await flushPromises()
    expect(wrapper.text()).toContain('kofi.shop')
    expect(wrapper.find('input[autocomplete="username"]').exists()).toBe(false)
  })

  it('warns that the username cannot be changed and saves it once on a double tap', async () => {
    apiMock.getMyUsername.mockResolvedValue(null)
    let release: (value: { username: string }) => void = () => {}
    apiMock.setMyUsername.mockImplementation(() => new Promise((resolve) => (release = resolve)))
    const wrapper = open()
    await flushPromises()
    expect(wrapper.text()).toContain('You can choose your username once. It cannot be changed later.')
    await wrapper.get('input[autocomplete="username"]').setValue('  Kofi.Shop ')
    await usernameForm(wrapper).trigger('submit')
    await usernameForm(wrapper).trigger('submit')
    expect(apiMock.setMyUsername).toHaveBeenCalledTimes(1)
    const [name, operationId] = apiMock.setMyUsername.mock.calls[0] as [string, string]
    expect(name).toBe('kofi.shop')
    expect(operationId).toMatch(UUID)
    release({ username: 'kofi.shop' })
    await flushPromises()
    expect(wrapper.text()).toContain('Username saved. You can now sign in with it.')
    expect(wrapper.text()).toContain('kofi.shop')
    expect(wrapper.find('input[autocomplete="username"]').exists()).toBe(false)
  })

  it('shows the reason when the username is taken', async () => {
    apiMock.getMyUsername.mockResolvedValue(null)
    apiMock.setMyUsername.mockRejectedValue(new RpcError('AZ_USERNAME_TAKEN', 'AZ_USERNAME_TAKEN'))
    const wrapper = open()
    await flushPromises()
    await wrapper.get('input[autocomplete="username"]').setValue('kofi.shop')
    await usernameForm(wrapper).trigger('submit')
    await flushPromises()
    expect(wrapper.text()).toContain('That username is already taken. Choose another.')
    expect(wrapper.find('input[autocomplete="username"]').exists()).toBe(true)
  })

  it('hides the username form when it cannot be loaded', async () => {
    apiMock.getMyUsername.mockRejectedValue(new Error('down'))
    const wrapper = open()
    await flushPromises()
    expect(wrapper.find('input[autocomplete="username"]').exists()).toBe(false)
    expect(wrapper.text()).not.toContain('You can choose your username once')
  })
})
