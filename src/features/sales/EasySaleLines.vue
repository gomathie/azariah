<script setup lang="ts">
/**
 * "What was sold?" on the easy-mode sale (design `2026-12-14-easy-mode-lines-design.md`). The person taps + beside
 * a stock item; its price fills in and the sale's amount becomes the total of the lines (ADR-018). An item with no
 * price asks for the price of one on a number pad, for this sale only. "Other item" adds something not in stock: its
 * name on the keyboard, its price on the number pad. The lines are the same list the full form saves.
 */
import { computed, nextTick, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppInput from '@/components/ui/AppInput.vue'
import NumberPad from '@/components/ui/NumberPad.vue'
import { stockList, type StockItem } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { addOtherLine, addStockLine, countOf, stepLine } from '@/features/sales/easyLines'
import { linesTotal, MAX_LINE_NAME, MAX_LINES, type SaleLine } from '@/features/sales/lines'
import { formatMoney, parseMoney } from '@/utils/money'

const props = withDefaults(
  defineProps<{
    businessId: string | null | undefined
    currency: string
    minorUnit: number
    /** "buy" on the easy spending form: the buying price fills in and there is no shelf limit. */
    mode?: 'sale' | 'buy'
    /** Whether stock items are listed; the spending form lists them only for a stock purchase. */
    pickStock?: boolean
  }>(),
  { mode: 'sale', pickStock: true },
)
const buying = computed(() => props.mode === 'buy')
const lines = defineModel<SaleLine[]>({ default: () => [] })
const { t, locale } = useI18n()
const features = useFeatures()

const stock = ref<StockItem[]>([])
const open = ref(lines.value.length > 0)
const find = ref('')

async function loadStock() {
  const id = props.businessId
  stock.value = []
  if (!id) return
  try {
    await features.ensure()
    if (!features.has('stock') && !features.has('pharmacy')) return
    const found = await stockList(id)
    if (props.businessId === id) stock.value = found.items
  } catch {
    // No list (offline before it was fetched): Other item still works.
  }
}
watch(() => props.businessId, loadStock, { immediate: true })
// After a sale is saved the form empties the list; what is left on the shelf is fetched again.
watch(
  () => lines.value.length,
  (now, before) => {
    if (now === 0 && before > 0) void loadStock()
  },
)

const money = (minor: bigint) => formatMoney(minor, props.currency, locale.value)
const number = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(value)
const onShelf = (item: StockItem) => Math.max(0, Math.floor(item.quantity))
/** How many may go on this list: what is on the shelf for a sale, no limit for a purchase. */
const limit = (item: StockItem) => (buying.value ? null : onShelf(item))
const priceOf = (item: StockItem) => {
  const minor = buying.value ? item.cost_minor : item.price_minor
  return minor ? BigInt(minor) : null
}
// A pharmacy takes stock in through Receive (batches and expiry dates), never through spending.
const pickable = computed(() =>
  props.pickStock && !(buying.value && features.has('pharmacy')) ? stock.value : [],
)
const title = computed(() => (buying.value ? t('expense.lines.title') : t('sale.items.title')))
/** The price on this sale if the item is on it (a price given for this sale only), else the item's own. */
const shownPrice = (item: StockItem) => lines.value.find((l) => l.stockItemId === item.id)?.unitPriceMinor ?? priceOf(item)
const shown = computed(() => {
  const text = find.value.trim().toLowerCase()
  return text
    ? pickable.value.filter((i) => i.name.toLowerCase().includes(text) || (i.generic_name?.toLowerCase().includes(text) ?? false))
    : pickable.value
})
/** Lines not tied to a stock item on this list: other items, and lines typed on the full form. */
const otherLines = computed(() =>
  lines.value
    .map((line, index) => ({ line, index }))
    .filter(({ line }) => !line.stockItemId || !pickable.value.some((s) => s.id === line.stockItemId)),
)
const total = computed(() => linesTotal(lines.value))
const summary = computed(() => lines.value.map((l) => `${number(l.quantity)} × ${l.name}`).join(', '))
const full = computed(() => lines.value.length >= MAX_LINES)

function more(item: StockItem) {
  const price = priceOf(item)
  const already = lines.value.find((l) => l.stockItemId === item.id)
  if (already || price) {
    lines.value = addStockLine(lines.value, item, already?.unitPriceMinor ?? price ?? 0n, limit(item))
    return
  }
  void ask({ kind: 'price', item })
}
function less(item: StockItem) {
  const at = lines.value.findIndex((l) => l.stockItemId === item.id)
  if (at >= 0) lines.value = stepLine(lines.value, at, -1)
}
const stepOther = (index: number, by: 1 | -1) => (lines.value = stepLine(lines.value, index, by))

// The panel that asks for a price: for a stock item with none, or for an other item with its name.
type Asking = { kind: 'price'; item: StockItem } | { kind: 'other' }
const asking = ref<Asking | null>(null)
const priceText = ref('')
const otherName = ref('')
const askPrice = computed(() => parseMoney(priceText.value, props.minorUnit))
const canAdd = computed(
  () => askPrice.value !== null && askPrice.value > 0n && (asking.value?.kind !== 'other' || otherName.value.trim().length > 0),
)
const panel = ref<HTMLElement | null>(null)

async function ask(what: Asking) {
  priceText.value = ''
  otherName.value = ''
  asking.value = what
  await nextTick()
  panel.value?.querySelector<HTMLElement>('input, button')?.focus()
}
function addAsked() {
  const what = asking.value
  const price = askPrice.value
  if (!what || !canAdd.value || price === null) return
  lines.value =
    what.kind === 'price'
      ? addStockLine(lines.value, what.item, price, limit(what.item))
      : addOtherLine(lines.value, otherName.value, price)
  asking.value = null
}
function onKey(event: KeyboardEvent) {
  if (event.key === 'Escape') asking.value = null
}
</script>

<template>
  <fieldset class="rounded-xl border border-slate-200 bg-white" data-testid="easy-lines">
    <legend class="sr-only">{{ title }}</legend>
    <button
      type="button"
      class="w-full min-h-12 px-4 py-3 flex items-center justify-between gap-3 text-left"
      :aria-expanded="open"
      data-testid="easy-lines-open"
      @click="open = !open"
    >
      <span class="min-w-0">
        <span class="block font-medium text-slate-900">{{ title }}</span>
        <span v-if="summary" class="block text-sm text-slate-700 break-words" data-testid="easy-lines-summary">{{ summary }}</span>
        <span v-else class="block text-sm text-slate-600">{{ t('easy.lines.hint') }}</span>
      </span>
      <span class="shrink-0 text-sm text-brand-800 underline">{{ open ? t('sale.items.close') : t('sale.items.choose') }}</span>
    </button>

    <div v-if="open" class="border-t border-slate-200 px-4 py-3 space-y-3">
      <AppInput v-if="pickable.length > 8" v-model="find" :label="t('sale.items.find')" inputmode="search" :maxlength="80" />
      <ul class="divide-y divide-slate-200">
        <li v-for="item in shown" :key="item.id" class="py-2 flex items-center justify-between gap-3" data-testid="easy-line-stock">
          <span class="min-w-0">
            <span class="block text-slate-900 break-words">{{ item.name }}</span>
            <span class="block text-sm" :class="!buying && onShelf(item) === 0 ? 'text-amber-900' : 'text-slate-600'">
              {{ shownPrice(item) !== null ? money(shownPrice(item)!) : t('easy.lines.noPrice') }}
              ·
              {{ !buying && onShelf(item) === 0 ? t('sale.items.noneLeft') : t('sale.items.left', { n: number(onShelf(item)) }) }}
            </span>
          </span>
          <span class="shrink-0 flex items-center gap-1">
            <button
              type="button"
              class="size-11 rounded-full border border-slate-300 bg-white text-2xl leading-none text-slate-900 disabled:opacity-40"
              :disabled="countOf(lines, item.id) === 0"
              :aria-label="t('sale.items.less', { name: item.name })"
              data-testid="easy-line-less"
              @click="less(item)"
            >
              −
            </button>
            <span class="w-9 text-center text-lg font-semibold tabular-nums text-slate-900" aria-live="polite" data-testid="easy-line-count">{{
              number(countOf(lines, item.id))
            }}</span>
            <button
              type="button"
              class="size-11 rounded-full border border-brand-700 bg-white text-2xl leading-none text-brand-800 disabled:opacity-40"
              :disabled="(limit(item) !== null && countOf(lines, item.id) >= limit(item)!) || (countOf(lines, item.id) === 0 && full)"
              :aria-label="t('sale.items.more', { name: item.name })"
              data-testid="easy-line-more"
              @click="more(item)"
            >
              +
            </button>
          </span>
        </li>
      </ul>
      <p v-if="pickable.length > 0 && shown.length === 0" class="text-sm text-slate-600">{{ t('sale.items.noMatch') }}</p>

      <ul v-if="otherLines.length > 0" class="divide-y divide-slate-200 border-t border-slate-200">
        <li v-for="{ line, index } in otherLines" :key="index" class="py-2 flex items-center justify-between gap-3" data-testid="easy-line-other">
          <span class="min-w-0">
            <span class="block text-slate-900 break-words">{{ line.name }}</span>
            <span class="block text-sm text-slate-600">{{ money(line.unitPriceMinor) }}</span>
          </span>
          <span class="shrink-0 flex items-center gap-1">
            <button
              type="button"
              class="size-11 rounded-full border border-slate-300 bg-white text-2xl leading-none text-slate-900"
              :aria-label="t('sale.items.less', { name: line.name })"
              data-testid="easy-line-less"
              @click="stepOther(index, -1)"
            >
              −
            </button>
            <span class="w-9 text-center text-lg font-semibold tabular-nums text-slate-900" aria-live="polite" data-testid="easy-line-count">{{
              number(line.quantity)
            }}</span>
            <button
              type="button"
              class="size-11 rounded-full border border-brand-700 bg-white text-2xl leading-none text-brand-800"
              :aria-label="t('sale.items.more', { name: line.name })"
              data-testid="easy-line-more"
              @click="stepOther(index, 1)"
            >
              +
            </button>
          </span>
        </li>
      </ul>

      <button
        v-if="!full"
        type="button"
        class="btn btn-secondary w-full min-h-12"
        data-testid="easy-line-add-other"
        @click="ask({ kind: 'other' })"
      >
        {{ t('easy.lines.other') }}
      </button>

      <p v-if="lines.length > 0" class="flex items-baseline justify-between gap-3 rounded-xl bg-slate-100 px-4 py-3" data-testid="easy-lines-total">
        <span class="text-sm text-slate-700">{{ t('sale.lines.worked') }}</span>
        <span class="text-lg font-semibold tabular-nums text-slate-900">{{ money(total) }}</span>
      </p>
    </div>
  </fieldset>

  <Teleport to="body">
    <div v-if="asking" class="fixed inset-0 z-40 flex items-end md:items-center justify-center bg-slate-900/40" @keydown="onKey">
      <div
        ref="panel"
        class="w-full max-w-lg rounded-t-2xl md:rounded-2xl bg-white p-4 space-y-4 max-h-[100dvh] overflow-y-auto"
        role="dialog"
        aria-modal="true"
        aria-labelledby="easy-line-ask-title"
        data-testid="easy-line-ask"
      >
        <h2 id="easy-line-ask-title" class="text-lg font-semibold text-slate-900">
          {{ asking.kind === 'price' ? t('easy.lines.priceFor', { name: asking.item.name }) : t('easy.lines.otherTitle') }}
        </h2>
        <AppInput
          v-if="asking.kind === 'other'"
          v-model="otherName"
          :label="t('easy.lines.name')"
          :maxlength="MAX_LINE_NAME"
          data-testid="easy-line-name"
        />
        <div class="rounded-2xl border-2 border-brand-700 bg-white px-3 py-3" data-testid="easy-line-price">
          <span class="block text-sm font-medium text-slate-700">{{ t('easy.lines.priceOf') }}</span>
          <span class="block text-4xl font-semibold tabular-nums break-all text-slate-900">{{ priceText === '' ? '0' : priceText }}</span>
          <span class="block text-sm text-slate-600">{{ currency }}</span>
        </div>
        <p v-if="asking.kind === 'price'" class="text-sm text-slate-600">{{ t('easy.lines.priceOnce') }}</p>
        <NumberPad v-model="priceText" :minor-unit="minorUnit" />
        <div class="grid grid-cols-2 gap-3">
          <button type="button" class="btn btn-secondary min-h-12" data-testid="easy-line-cancel" @click="asking = null">{{ t('app.cancel') }}</button>
          <button type="button" class="btn btn-primary min-h-12" :disabled="!canAdd" data-testid="easy-line-confirm" @click="addAsked">
            {{ t('easy.lines.add') }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>
