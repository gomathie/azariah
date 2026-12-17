import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { defineComponent, ref } from 'vue'
import { i18n } from '@/i18n'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import SaleLines from '@/features/sales/SaleLines.vue'
import { linesTotal, type SaleLine } from '@/features/sales/lines'
import { resetFeaturesForTests } from '@/features/tools/features'
import { useBusinessStore } from '@/stores/business'

const answers = vi.hoisted(() => ({ value: {} as Record<string, unknown> }))
vi.mock('@/lib/supabase/rpc', async (original) => ({
  ...(await original<typeof import('@/lib/supabase/rpc')>()),
  callRpc: async (name: string) => answers.value[name] ?? null,
}))

/** The same wiring the sale, invoice and receipt forms use. */
const Form = defineComponent({
  components: { SaleLines, MoneyInput },
  setup() {
    const amount = ref<bigint | null>(null)
    const lines = ref<SaleLine[]>([])
    return { amount, lines, linesTotal }
  },
  watch: {
    lines(now: SaleLine[], before: SaleLine[]) {
      if (now.length > 0) this.amount = linesTotal(now)
      else if (before.length > 0) this.amount = null
    },
  },
  template: `
    <MoneyInput v-if="lines.length === 0" v-model="amount" label="Amount" currency="GHS" :minor-unit="2" />
    <SaleLines v-model="lines" business-id="shop-1" currency="GHS" :minor-unit="2" />`,
})

function shop() {
  setActivePinia(createPinia())
  const business = useBusinessStore()
  business.businesses = [
    { id: 'shop-1', name: 'Sunrise Mini Mart', business_type: 'retail', country_code: 'GH', timezone: 'Africa/Accra', currency_code: 'GHS', minor_unit: 2, role: 'owner' },
  ] as never
  business.select('shop-1')
}

async function mountForm() {
  const wrapper = mount(Form, { global: { plugins: [i18n] }, attachTo: document.body })
  await flushPromises()
  return wrapper
}

const field = (wrapper: Awaited<ReturnType<typeof mountForm>>, label: RegExp) => {
  const found = wrapper.findAll('label').find((l) => label.test(l.text()))
  if (!found) throw new Error(`no field ${label}`)
  return wrapper.find(`#${found.attributes('for')}`)
}

describe('item lines on a sale', () => {
  beforeEach(() => {
    i18n.global.locale.value = 'en'
    resetFeaturesForTests()
    answers.value = {}
    shop()
  })

  it('starts closed with one link to add items, and no stock picking for a shop without Stock', async () => {
    const wrapper = await mountForm()
    expect(wrapper.find('[data-testid="sale-lines-add"]').text()).toBe('Add items (optional)')
    expect(wrapper.find('[data-testid="sale-lines-pick"]').exists()).toBe(false)
    expect(wrapper.findAll('[data-testid="sale-line"]')).toHaveLength(0)
    wrapper.unmount()
  })

  it('works out the line and the amount from how many and the price', async () => {
    const wrapper = await mountForm()
    await wrapper.find('[data-testid="sale-lines-add"]').trigger('click')
    await field(wrapper, /^Item 1$/).setValue('Rice 5 kg')
    await wrapper.find('[data-testid="sale-line-quantity"]').setValue('2')
    await field(wrapper, /Price each/).setValue('250')
    expect(wrapper.find('[data-testid="sale-line-amount"]').text()).toContain('500.00')
    expect(wrapper.find('[data-testid="sale-lines-total"]').text()).toContain('500.00')
    expect((wrapper.vm as unknown as { amount: bigint }).amount).toBe(50000n)
    expect(wrapper.text()).not.toContain('Amount\n')
    expect(wrapper.find('[data-testid="sale-lines-add"]').text()).toBe('Add another item')
    wrapper.unmount()
  })

  it('gives back an empty amount field to type in when the last line is removed', async () => {
    const wrapper = await mountForm()
    await wrapper.find('[data-testid="sale-lines-add"]').trigger('click')
    await field(wrapper, /Price each/).setValue('12')
    expect((wrapper.vm as unknown as { amount: bigint | null }).amount).toBe(1200n)
    await wrapper.find('[data-testid="sale-line-remove"]').trigger('click')
    expect(wrapper.findAll('[data-testid="sale-line"]')).toHaveLength(0)
    expect((wrapper.vm as unknown as { amount: bigint | null }).amount).toBeNull()
    const amountField = field(wrapper, /^Amount$/)
    expect((amountField.element as HTMLInputElement).value).toBe('')
    await amountField.setValue('30')
    expect((wrapper.vm as unknown as { amount: bigint | null }).amount).toBe(3000n)
    wrapper.unmount()
  })

  it('stops a typed name at 80 characters', async () => {
    const wrapper = await mountForm()
    await wrapper.find('[data-testid="sale-lines-add"]').trigger('click')
    expect(field(wrapper, /^Item 1$/).attributes('maxlength')).toBe('80')
    wrapper.unmount()
  })

  it('picks a priced item from stock and never asks for more than is on the shelf', async () => {
    answers.value = {
      rpc_my_features: ['stock'],
      rpc_stock_list: {
        items: [{ id: 'milo', name: 'Milo tin', low_at: 0, quantity: 2, sold_30d: 0, low: false, price_minor: 2500 }],
        low_count: 0,
      },
    }
    const wrapper = await mountForm()
    await wrapper.find('[data-testid="sale-lines-pick"]').trigger('click')
    await wrapper.find('[data-testid="sale-lines-stock-item"]').trigger('click')
    expect((field(wrapper, /^Item 1$/).element as HTMLInputElement).value).toBe('Milo tin')
    expect((field(wrapper, /Price each/).element as HTMLInputElement).value).toBe('25.00')
    const lines = (wrapper.vm as unknown as { lines: SaleLine[] }).lines
    expect(lines[0]).toMatchObject({ name: 'Milo tin', quantity: 1, unitPriceMinor: 2500n, stockItemId: 'milo' })
    const more = wrapper.findAll('[data-testid="sale-line"] button').find((b) => b.text() === '+')!
    await more.trigger('click')
    expect(more.attributes('disabled')).toBeDefined()
    await wrapper.find('[data-testid="sale-line-quantity"]').setValue('9')
    await wrapper.find('[data-testid="sale-line-quantity"]').trigger('blur')
    expect((wrapper.vm as unknown as { lines: SaleLine[] }).lines[0]?.quantity).toBe(2)
    wrapper.unmount()
  })

  it('on a stock purchase fills in the buying price and allows more than is on the shelf', async () => {
    answers.value = {
      rpc_my_features: ['stock'],
      rpc_stock_list: {
        items: [{ id: 'milo', name: 'Milo tin', low_at: 0, quantity: 0, sold_30d: 0, low: false, price_minor: 2500, cost_minor: 2000 }],
        low_count: 0,
      },
    }
    const lines = ref<SaleLine[]>([])
    const wrapper = mount(SaleLines, {
      props: { businessId: 'shop-1', currency: 'GHS', minorUnit: 2, mode: 'buy', modelValue: lines.value, 'onUpdate:modelValue': (v: SaleLine[]) => (lines.value = v) },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    await wrapper.find('[data-testid="sale-lines-pick"]').trigger('click')
    const item = wrapper.find('[data-testid="sale-lines-stock-item"]')
    expect(item.attributes('disabled')).toBeUndefined()
    await item.trigger('click')
    expect(lines.value[0]).toMatchObject({ name: 'Milo tin', unitPriceMinor: 2000n, stockItemId: 'milo' })
    const more = wrapper.findAll('[data-testid="sale-line"] button').find((b) => b.text() === '+')!
    for (let i = 0; i < 12; i++) await more.trigger('click')
    expect(lines.value[0]?.quantity).toBe(13)
    wrapper.unmount()
  })

  it('offers no stock picking on day-to-day spending, and drops the links when switched to it', async () => {
    answers.value = {
      rpc_my_features: ['stock'],
      rpc_stock_list: {
        items: [{ id: 'milo', name: 'Milo tin', low_at: 0, quantity: 5, sold_30d: 0, low: false, cost_minor: 2000 }],
        low_count: 0,
      },
    }
    const lines = ref<SaleLine[]>([])
    const wrapper = mount(SaleLines, {
      props: { businessId: 'shop-1', currency: 'GHS', minorUnit: 2, mode: 'buy', pickStock: true, modelValue: lines.value, 'onUpdate:modelValue': (v: SaleLine[]) => (lines.value = v) },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    await wrapper.find('[data-testid="sale-lines-pick"]').trigger('click')
    await wrapper.find('[data-testid="sale-lines-stock-item"]').trigger('click')
    expect(lines.value[0]?.stockItemId).toBe('milo')
    await wrapper.setProps({ pickStock: false })
    expect(wrapper.find('[data-testid="sale-lines-pick"]').exists()).toBe(false)
    expect(lines.value[0]?.name).toBe('Milo tin')
    expect(lines.value[0]?.stockItemId).toBeUndefined()
    wrapper.unmount()
  })

  it('offers no stock picking on spending in a pharmacy', async () => {
    answers.value = {
      rpc_my_features: ['stock', 'pharmacy'],
      rpc_stock_list: { items: [{ id: 'p', name: 'Paracetamol', low_at: 0, quantity: 5, sold_30d: 0, low: false }], low_count: 0 },
    }
    const wrapper = mount(SaleLines, {
      props: { businessId: 'shop-1', currency: 'GHS', minorUnit: 2, mode: 'buy' },
      global: { plugins: [i18n] },
    })
    await flushPromises()
    expect(wrapper.find('[data-testid="sale-lines-pick"]').exists()).toBe(false)
    wrapper.unmount()
  })
})
