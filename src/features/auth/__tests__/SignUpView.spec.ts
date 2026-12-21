import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import { RpcError } from '@/lib/supabase/rpc'
import SignUpView from '../SignUpView.vue'

const authMock = vi.hoisted(() => ({
  signUp: vi.fn<(email: string, password: string) => Promise<{ needsEmailConfirmation: boolean; alreadyRegistered: boolean }>>(),
}))
const apiMock = vi.hoisted(() => ({
  setMyUsername: vi.fn<(username: string, operationId: string) => Promise<{ username: string }>>(),
}))
const replace = vi.hoisted(() => vi.fn<(to: unknown) => Promise<void>>())

vi.mock('@/stores/auth', () => ({ useAuthStore: () => authMock }))
vi.mock('@/features/settings/api', () => ({ setMyUsername: apiMock.setMyUsername }))
vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ replace }),
}))

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function open() {
  return mount(SignUpView, {
    global: { plugins: [i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
}

async function fill(wrapper: ReturnType<typeof open>, username = '') {
  await wrapper.get('input[type="email"]').setValue('kofi@example.test')
  await wrapper.get('input[autocomplete="new-password"]').setValue('password-123')
  if (username) await wrapper.get('input[autocomplete="username"]').setValue(username)
}

describe('SignUpView', () => {
  beforeEach(() => {
    authMock.signUp.mockReset()
    apiMock.setMyUsername.mockReset()
    replace.mockReset()
    i18n.global.locale.value = 'en'
    authMock.signUp.mockResolvedValue({ needsEmailConfirmation: false, alreadyRegistered: false })
  })

  it('claims the typed username once when the account is made', async () => {
    apiMock.setMyUsername.mockResolvedValue({ username: 'kofi.shop' })
    const wrapper = open()
    await fill(wrapper, '  Kofi.Shop ')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(apiMock.setMyUsername).toHaveBeenCalledTimes(1)
    const [name, operationId] = apiMock.setMyUsername.mock.calls[0] as [string, string]
    expect(name).toBe('kofi.shop')
    expect(operationId).toMatch(UUID)
    expect(replace).toHaveBeenCalledWith({ name: 'onboarding' })
  })

  it('keeps the account and says so when the username is taken', async () => {
    apiMock.setMyUsername.mockRejectedValue(new RpcError('AZ_USERNAME_TAKEN', 'AZ_USERNAME_TAKEN'))
    const wrapper = open()
    await fill(wrapper, 'kofi.shop')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.text()).toContain('Your account is ready, but that username was not saved. Choose another in Profile.')
    expect(wrapper.text()).toContain('That username is already taken. Choose another.')
    expect(wrapper.text()).toContain('Continue')
    expect(replace).not.toHaveBeenCalled()
  })

  it('refuses a name that breaks the rules before making the account', async () => {
    const wrapper = open()
    await fill(wrapper, 'kofi@shop')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(authMock.signUp).not.toHaveBeenCalled()
    expect(apiMock.setMyUsername).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('It cannot contain an at sign.')
  })

  it('saves nothing about a username when none was typed, and ignores a double tap', async () => {
    let release: (value: { needsEmailConfirmation: boolean; alreadyRegistered: boolean }) => void = () => {}
    authMock.signUp.mockImplementation(() => new Promise((resolve) => (release = resolve)))
    const wrapper = open()
    await fill(wrapper)
    await wrapper.get('form').trigger('submit')
    await wrapper.get('form').trigger('submit')
    expect(authMock.signUp).toHaveBeenCalledTimes(1)
    release({ needsEmailConfirmation: false, alreadyRegistered: false })
    await flushPromises()
    expect(apiMock.setMyUsername).not.toHaveBeenCalled()
    expect(replace).toHaveBeenCalledWith({ name: 'onboarding' })
  })

  it('says a username can be added in Profile when the email must be confirmed first', async () => {
    authMock.signUp.mockResolvedValue({ needsEmailConfirmation: true, alreadyRegistered: false })
    const wrapper = open()
    await fill(wrapper, 'kofi.shop')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(apiMock.setMyUsername).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('You can add a username in Profile after you sign in.')
  })
})
