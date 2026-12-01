import { afterEach, describe, expect, it } from 'vitest'
import { mount } from '@vue/test-utils'
import { nextTick } from 'vue'
import { i18n } from '@/i18n'
import { updateReady } from '@/lib/pwa/update'
import UpdateBanner from '../UpdateBanner.vue'

describe('UpdateBanner', () => {
  afterEach(() => {
    updateReady.value = false
  })

  it('stays hidden until a new version has downloaded', async () => {
    i18n.global.locale.value = 'en'
    const wrapper = mount(UpdateBanner, { global: { plugins: [i18n] } })
    expect(wrapper.text()).toBe('')
    updateReady.value = true
    await nextTick()
    expect(wrapper.text()).toContain('A new version of Azaria is ready.')
    expect(wrapper.find('[role="status"]').exists()).toBe(true)
  })

  it('Later hides it without reloading', async () => {
    i18n.global.locale.value = 'en'
    updateReady.value = true
    const wrapper = mount(UpdateBanner, { global: { plugins: [i18n] } })
    const later = wrapper.findAll('button').find((b) => b.text() === 'Later')
    await later?.trigger('click')
    expect(updateReady.value).toBe(false)
    expect(wrapper.text()).toBe('')
  })
})
