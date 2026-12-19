import { flushPromises, mount } from '@vue/test-utils'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { i18n } from '@/i18n'
import SoldWhat from '../SoldWhat.vue'

const saleSuggestions = vi.hoisted(() => vi.fn<(businessId: string) => Promise<string[]>>())
vi.mock('@/features/sales/api', () => ({ saleSuggestions }))

const open = () => mount(SoldWhat, { props: { businessId: 'b1', modelValue: '' }, global: { plugins: [i18n] } })

describe('What did you sell?', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    saleSuggestions.mockReset()
  })

  it('fills the words with a tap', async () => {
    saleSuggestions.mockResolvedValue(['Bread', 'Eggs'])
    const wrapper = open()
    await flushPromises()
    const chips = wrapper.findAll('[data-testid="sale-suggestion"]')
    expect(chips.map((c) => c.text())).toEqual(['Bread', 'Eggs'])
    await chips[1]!.trigger('click')
    expect(wrapper.emitted('update:modelValue')).toEqual([['Eggs']])
  })

  it('still takes typed words when suggestions cannot be fetched', async () => {
    saleSuggestions.mockRejectedValue(new Error('offline'))
    const wrapper = open()
    await flushPromises()
    expect(wrapper.findAll('[data-testid="sale-suggestion"]')).toHaveLength(0)
    await wrapper.find('input').setValue('Oil')
    expect(wrapper.emitted('update:modelValue')).toEqual([['Oil']])
  })
})
