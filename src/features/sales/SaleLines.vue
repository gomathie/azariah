<script setup lang="ts">
/**
 * "Add items (optional)" on the sale, invoice and paid-now receipt forms (ADR-018), for every shop.
 * Each line is a name, how many and the price of one; the line amount and the total are worked out here
 * the same way the database does. While there is a line, the form's amount is the total of the lines.
 * A shop with the Stock tool can also pick an item from its stock; its saved price fills in.
 * The spending form uses it with mode "buy": the buying price fills in, there is no shelf limit (a purchase
 * adds), and picking from stock is offered only for a stock purchase outside a pharmacy.
 */
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppInput from '@/components/ui/AppInput.vue'
import { stockList, type StockItem } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { lineMinor, linesTotal, MAX_LINE_NAME, MAX_LINES, MAX_QUANTITY, type SaleLine } from '@/features/sales/lines'
import { formatMoney, parseMoney, toMajorString } from '@/utils/money'

const props = withDefaults(
  defineProps<{
    businessId: string | null | undefined
    currency: string
    minorUnit: number
    /** "buy" on the spending form. */
    mode?: 'sale' | 'buy'
    /** Whether stock items may be picked; the spending form allows it only for a stock purchase. */
    pickStock?: boolean
  }>(),
  { mode: 'sale', pickStock: true },
)
const buying = computed(() => props.mode === 'buy')
const lines = defineModel<SaleLine[]>({ default: () => [] })
const { t, locale } = useI18n()
const features = useFeatures()

interface Row {
  key: number
  name: string
  quantityText: string
  priceText: string
  stockItemId: string | null
  /** Whole pieces on the shelf, for a line picked from stock. */
  max: number | null
}

let nextKey = 1
// Lines already on the sale (added in easy mode before switching to this form) are shown, not dropped.
const rows = ref<Row[]>(
  lines.value.map((line) => ({
    key: nextKey++,
    name: line.name,
    quantityText: String(line.quantity),
    priceText: toMajorString(line.unitPriceMinor, props.minorUnit),
    stockItemId: line.stockItemId ?? null,
    max: null,
  })),
)
const stock = ref<StockItem[]>([])
const picking = ref(false)
const find = ref('')

const quantityOf = (row: Row) => {
  const value = Number(row.quantityText.replace(',', '.'))
  return Number.isFinite(value) ? value : 0
}
const priceOf = (row: Row) => parseMoney(row.priceText, props.minorUnit) ?? 0n
const amountOf = (row: Row) => (quantityOf(row) > 0 && priceOf(row) > 0n ? lineMinor(quantityOf(row), priceOf(row)) : 0n)
const total = computed(() => linesTotal(lines.value))
const money = (minor: bigint) => formatMoney(minor, props.currency, locale.value)

function publish() {
  lines.value = rows.value.map((row) => ({
    name: row.name.trim(),
    quantity: quantityOf(row),
    unitPriceMinor: priceOf(row),
    ...(row.stockItemId ? { stockItemId: row.stockItemId } : {}),
  }))
}

// The form empties the list after a save; the rows follow, and what is left on the shelf is fetched again.
watch(
  () => lines.value.length,
  (now) => {
    if (now === 0 && rows.value.length > 0) {
      rows.value = []
      picking.value = false
      void loadStock()
    }
  },
)

function add(row?: Partial<Row>) {
  if (rows.value.length >= MAX_LINES) return
  rows.value.push({ key: nextKey++, name: '', quantityText: '1', priceText: '', stockItemId: null, max: null, ...row })
  publish()
}

function remove(row: Row) {
  rows.value = rows.value.filter((r) => r.key !== row.key)
  publish()
}

function step(row: Row, by: number) {
  const ceiling = row.max ?? MAX_QUANTITY
  const next = Math.min(ceiling, Math.max(1, Math.round((quantityOf(row) + by) * 100) / 100))
  row.quantityText = String(next)
  publish()
}

function settleQuantity(row: Row) {
  const value = quantityOf(row)
  if (value > 0 && row.max !== null && value > row.max) row.quantityText = String(row.max)
  publish()
}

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
    // No list, no picking. Typed lines still work.
  }
}
watch(() => props.businessId, loadStock, { immediate: true })

// A pharmacy takes stock in through Receive (batches and expiry dates), never through spending.
const canPick = computed(
  () => props.pickStock && stock.value.length > 0 && !(buying.value && features.has('pharmacy')),
)
const onShelf = (item: StockItem) => Math.max(0, Math.floor(item.quantity))
const fillPrice = (item: StockItem) => (buying.value ? item.cost_minor : item.price_minor)

// Switching a purchase to day-to-day spending keeps the typed lines but no longer links them to stock.
watch(
  () => props.pickStock,
  (allowed) => {
    if (allowed) return
    picking.value = false
    if (!rows.value.some((r) => r.stockItemId)) return
    for (const row of rows.value) {
      row.stockItemId = null
      row.max = null
    }
    publish()
  },
)
const shown = computed(() => {
  const text = find.value.trim().toLowerCase()
  return text
    ? stock.value.filter(
        (i) => i.name.toLowerCase().includes(text) || (i.generic_name?.toLowerCase().includes(text) ?? false),
      )
    : stock.value
})

function pick(item: StockItem) {
  const already = rows.value.find((r) => r.stockItemId === item.id)
  if (already) {
    step(already, 1)
  } else {
    add({
      name: item.name.slice(0, MAX_LINE_NAME),
      stockItemId: item.id,
      max: buying.value ? null : onShelf(item),
      priceText: fillPrice(item) ? toMajorString(BigInt(fillPrice(item)!), props.minorUnit) : '',
    })
  }
  picking.value = false
  find.value = ''
}
</script>

<template>
  <section class="space-y-3" data-testid="sale-lines">
    <template v-if="rows.length > 0">
      <h2 class="text-sm font-medium text-slate-700">{{ buying ? t('expense.lines.title') : t('sale.lines.title') }}</h2>
      <ul class="space-y-3">
        <li
          v-for="(row, index) in rows"
          :key="row.key"
          class="rounded-xl border border-slate-200 bg-white p-3 space-y-3"
          data-testid="sale-line"
        >
          <AppInput
            v-model="row.name"
            :label="t('sale.lines.name', { n: index + 1 })"
            :maxlength="MAX_LINE_NAME"
            data-testid="sale-line-name"
            @update:model-value="publish"
          />
          <div class="grid grid-cols-[auto_1fr] items-end gap-3">
            <div class="space-y-1">
              <span class="block text-sm font-medium text-slate-700" :id="`line-qty-${row.key}`">{{ t('sale.lines.quantity') }}</span>
              <span class="flex items-center gap-1">
                <button
                  type="button"
                  class="size-11 rounded-full border border-slate-300 bg-white text-2xl leading-none text-slate-900 disabled:opacity-40"
                  :disabled="quantityOf(row) <= 1"
                  :aria-label="t('sale.items.less', { name: row.name || t('sale.lines.thisItem') })"
                  @click="step(row, -1)"
                >
                  −
                </button>
                <input
                  v-model="row.quantityText"
                  type="text"
                  inputmode="decimal"
                  autocomplete="off"
                  class="w-16 min-h-12 rounded-xl border border-slate-300 bg-white px-2 text-center text-base tabular-nums text-slate-900"
                  :aria-labelledby="`line-qty-${row.key}`"
                  data-testid="sale-line-quantity"
                  @input="publish"
                  @blur="settleQuantity(row)"
                />
                <button
                  type="button"
                  class="size-11 rounded-full border border-brand-700 bg-white text-2xl leading-none text-brand-800 disabled:opacity-40"
                  :disabled="row.max !== null && quantityOf(row) >= row.max"
                  :aria-label="t('sale.items.more', { name: row.name || t('sale.lines.thisItem') })"
                  @click="step(row, 1)"
                >
                  +
                </button>
              </span>
            </div>
            <AppInput
              v-model="row.priceText"
              :label="t('sale.lines.price')"
              inputmode="decimal"
              :maxlength="16"
              data-testid="sale-line-price"
              @update:model-value="publish"
            />
          </div>
          <div class="flex items-center justify-between gap-3">
            <button type="button" class="min-h-11 text-sm text-red-800 underline" data-testid="sale-line-remove" @click="remove(row)">
              {{ t('sale.lines.remove') }}
            </button>
            <span class="text-right">
              <span v-if="row.max !== null" class="block text-xs text-slate-600">{{ t('sale.items.left', { n: row.max }) }}</span>
              <span class="font-semibold tabular-nums text-slate-900" data-testid="sale-line-amount">{{ money(amountOf(row)) }}</span>
            </span>
          </div>
        </li>
      </ul>
      <p class="flex items-baseline justify-between gap-3 rounded-xl bg-slate-100 px-4 py-3" data-testid="sale-lines-total">
        <span class="text-sm text-slate-700">{{ t('sale.lines.worked') }}</span>
        <span class="text-lg font-semibold tabular-nums text-slate-900">{{ money(total) }}</span>
      </p>
    </template>

    <div v-if="rows.length < MAX_LINES" class="flex flex-wrap gap-x-5 gap-y-1">
      <button type="button" class="min-h-11 text-sm font-medium text-brand-800 underline" data-testid="sale-lines-add" @click="add()">
        {{ rows.length === 0 ? (buying ? t('expense.lines.add') : t('sale.lines.add')) : t('sale.lines.addAnother') }}
      </button>
      <button
        v-if="canPick"
        type="button"
        class="min-h-11 text-sm font-medium text-brand-800 underline"
        :aria-expanded="picking"
        data-testid="sale-lines-pick"
        @click="picking = !picking"
      >
        {{ t('sale.lines.pickStock') }}
      </button>
    </div>

    <div v-if="picking" class="rounded-xl border border-slate-200 bg-white px-4 py-3 space-y-3" data-testid="sale-lines-stock">
      <AppInput v-if="stock.length > 8" v-model="find" :label="t('sale.items.find')" inputmode="search" :maxlength="80" />
      <ul class="divide-y divide-slate-200">
        <li v-for="item in shown" :key="item.id">
          <button
            type="button"
            class="w-full min-h-12 py-2 flex items-center justify-between gap-3 text-left disabled:opacity-50"
            :disabled="!buying && onShelf(item) === 0"
            data-testid="sale-lines-stock-item"
            @click="pick(item)"
          >
            <span class="min-w-0">
              <span class="block text-slate-900 break-words">{{ item.name }}</span>
              <span class="block text-sm text-slate-600">
                {{ !buying && onShelf(item) === 0 ? t('sale.items.noneLeft') : t('sale.items.left', { n: onShelf(item) }) }}
              </span>
            </span>
            <span v-if="fillPrice(item)" class="shrink-0 tabular-nums text-slate-900">{{ money(BigInt(fillPrice(item)!)) }}</span>
          </button>
        </li>
      </ul>
      <p v-if="shown.length === 0" class="text-sm text-slate-600">{{ t('sale.items.noMatch') }}</p>
    </div>
  </section>
</template>
