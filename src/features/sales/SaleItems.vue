<script setup lang="ts">
/**
 * "What was sold?" on the sale form, for a shop that has the Stock tool. Optional: the person taps + beside each
 * item that left the shelf, and saving the sale takes them off the stock. A shop without the tool, or with no
 * items, or a phone that is offline before the list was fetched, sees nothing here and sells as before.
 */
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppInput from '@/components/ui/AppInput.vue'
import { stockList, type StockItem } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { dayName } from '@/features/tools/useToolData'

export interface SoldItem {
  id: string
  name: string
  quantity: number
}

const props = defineProps<{ businessId: string | null | undefined }>()
const chosen = defineModel<SoldItem[]>({ default: () => [] })
const { t, locale } = useI18n()
const features = useFeatures()

const items = ref<StockItem[]>([])
const open = ref(false)
const find = ref('')

watch(
  () => props.businessId,
  async (id) => {
    items.value = []
    if (!id) return
    try {
      await features.ensure()
      if (!features.has('stock') && !features.has('pharmacy')) return
      const found = await stockList(id)
      if (props.businessId === id) items.value = found.items
    } catch {
      // No list, no section. The sale itself is never held up by stock.
    }
  },
  { immediate: true },
)

const number = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(value)
const quantityOf = (id: string) => chosen.value.find((c) => c.id === id)?.quantity ?? 0
/** Whole pieces that can still be taken from the shelf. */
const canTake = (item: StockItem) => Math.max(0, Math.floor(item.quantity))
const shown = computed(() => {
  const text = find.value.trim().toLowerCase()
  return text
    ? items.value.filter(
        (i) => i.name.toLowerCase().includes(text) || (i.generic_name?.toLowerCase().includes(text) ?? false),
      )
    : items.value
})
const summary = computed(() => chosen.value.map((c) => `${number(c.quantity)} × ${c.name}`).join(', '))

function change(item: StockItem, by: number) {
  const next = Math.min(canTake(item), Math.max(0, quantityOf(item.id) + by))
  const rest = chosen.value.filter((c) => c.id !== item.id)
  chosen.value = next > 0 ? [...rest, { id: item.id, name: item.name, quantity: next }] : rest
}

// After a sale is saved the form empties its list; what is left on the shelf is fetched again.
watch(
  () => chosen.value.length,
  async (now, before) => {
    if (now !== 0 || before === 0 || !props.businessId) return
    try {
      items.value = (await stockList(props.businessId)).items
    } catch {
      // The old figures stay; the database decides what is really taken.
    }
  },
)
</script>

<template>
  <fieldset v-if="items.length > 0" class="rounded-xl border border-slate-200 bg-white" data-testid="sale-items">
    <legend class="sr-only">{{ t('sale.items.title') }}</legend>
    <button
      type="button"
      class="w-full min-h-12 px-4 py-3 flex items-center justify-between gap-3 text-left"
      :aria-expanded="open"
      data-testid="sale-items-open"
      @click="open = !open"
    >
      <span class="min-w-0">
        <span class="block font-medium text-slate-900">{{ t('sale.items.title') }}</span>
        <span v-if="summary" class="block text-sm text-slate-700 break-words" data-testid="sale-items-summary">{{ summary }}</span>
        <span v-else class="block text-sm text-slate-600">{{ t('sale.items.hint') }}</span>
      </span>
      <span class="shrink-0 text-sm text-brand-800 underline">{{ open ? t('sale.items.close') : t('sale.items.choose') }}</span>
    </button>

    <div v-if="open" class="border-t border-slate-200 px-4 py-3 space-y-3">
      <AppInput v-if="items.length > 8" v-model="find" :label="t('sale.items.find')" inputmode="search" :maxlength="80" />
      <ul class="divide-y divide-slate-200">
        <li v-for="item in shown" :key="item.id" class="py-2 flex items-center justify-between gap-3" data-testid="sale-item">
          <span class="min-w-0">
            <span class="block text-slate-900 break-words">
              {{ item.name }}
              <span v-if="item.generic_name" class="text-xs text-slate-600">· {{ item.generic_name }}</span>
            </span>
            <span class="block text-sm" :class="canTake(item) === 0 ? 'text-amber-900' : 'text-slate-600'">
              {{
                canTake(item) === 0
                  ? t('sale.items.noneLeft')
                  : item.unit_label && item.unit_label !== 'unit'
                    ? `${number(item.quantity)} ${item.unit_label}`
                    : t('sale.items.left', { n: number(item.quantity) })
              }}
              <template v-if="item.next_expiry"> · {{ t('tools.pharmacy.nextExpiry', { date: dayName(item.next_expiry, locale) }) }}</template>
            </span>
          </span>
          <span class="shrink-0 flex items-center gap-1">
            <button
              type="button"
              class="size-11 rounded-full border border-slate-300 bg-white text-2xl leading-none text-slate-900 disabled:opacity-40"
              :disabled="quantityOf(item.id) === 0"
              :aria-label="t('sale.items.less', { name: item.name })"
              data-testid="sale-item-less"
              @click="change(item, -1)"
            >
              −
            </button>
            <span class="w-9 text-center text-lg font-semibold tabular-nums text-slate-900" aria-live="polite" data-testid="sale-item-quantity">{{
              number(quantityOf(item.id))
            }}</span>
            <button
              type="button"
              class="size-11 rounded-full border border-brand-700 bg-white text-2xl leading-none text-brand-800 disabled:opacity-40"
              :disabled="quantityOf(item.id) >= canTake(item)"
              :aria-label="t('sale.items.more', { name: item.name })"
              data-testid="sale-item-more"
              @click="change(item, 1)"
            >
              +
            </button>
          </span>
        </li>
      </ul>
      <p v-if="shown.length === 0" class="text-sm text-slate-600">{{ t('sale.items.noMatch') }}</p>
    </div>
  </fieldset>
</template>
