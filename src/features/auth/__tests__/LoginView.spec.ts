import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import LoginView from '../LoginView.vue'

const authMock = vi.hoisted(() => ({ signIn: vi.fn<(identifier: string, password: string) => Promise<void>>() }))
const replace = vi.hoisted(() => vi.fn<(to: unknown) => Promise<void>>())

vi.mock('@/stores/auth', () => ({ useAuthStore: () => authMock }))
vi.mock('vue-router', async (original) => ({
  ...(await original<typeof import('vue-router')>()),
  useRouter: () => ({ replace }),
  useRoute: () => ({ query: {} }),
}))

function open() {
  return mount(LoginView, {
    global: { plugins: [i18n], stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
}

describe('LoginView', () => {
  beforeEach(() => {
    authMock.signIn.mockReset()
    replace.mockReset()
    i18n.global.locale.value = 'en'
  })

  it('has one field for an email or a username', () => {
    const wrapper = open()
    expect(wrapper.text()).toContain('Email or username')
    const field = wrapper.get('input[autocomplete="username"]')
    expect(field.attributes('type')).not.toBe('email')
  })

  it('gives the trimmed text to sign in and goes on to the real screen', async () => {
    authMock.signIn.mockResolvedValue(undefined)
    const wrapper = open()
    await wrapper.get('input[autocomplete="username"]').setValue('  kofi.shop  ')
    await wrapper.get('input[autocomplete="current-password"]').setValue('secret-123')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(authMock.signIn).toHaveBeenCalledWith('kofi.shop', 'secret-123')
    expect(replace).toHaveBeenCalledWith('/')
  })

  it('shows the sentence that covers a username too', async () => {
    authMock.signIn.mockRejectedValue(Object.assign(new Error('sign-in failed'), { code: 'AZ_BAD_LOGIN' }))
    const wrapper = open()
    await wrapper.get('input[autocomplete="username"]').setValue('kofi.shop')
    await wrapper.get('input[autocomplete="current-password"]').setValue('wrong-password')
    await wrapper.get('form').trigger('submit')
    await flushPromises()
    expect(wrapper.text()).toContain('The email, username or password is not right. Check them and try again.')
  })

  it('ignores a second tap while signing in', async () => {
    let release: () => void = () => {}
    authMock.signIn.mockImplementation(() => new Promise<void>((resolve) => (release = resolve)))
    const wrapper = open()
    await wrapper.get('input[autocomplete="username"]').setValue('kofi.shop')
    await wrapper.get('input[autocomplete="current-password"]').setValue('secret-123')
    await wrapper.get('form').trigger('submit')
    await wrapper.get('form').trigger('submit')
    expect(authMock.signIn).toHaveBeenCalledTimes(1)
    release()
    await flushPromises()
  })
})
