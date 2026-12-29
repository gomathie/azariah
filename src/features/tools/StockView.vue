<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { moveStock, removeStockItem, saveStockItem, setStockPrice, stockList, type StockItem } from '@/features/tools/api'
import { useBusinessStore } from '@/stores/business'
import { formatMoney, parseMoney, toMajorString } from '@/utils/money'
import { useFeatures } from '@/features/tools/features'
import { dayName, useToolData } from '@/features/tools/useToolData'

/**
 * What is on the shelf. Items that are running low come first. Three things can happen to an item: more
 * arrived, some were sold, or someone counted. A sale that lists its items from stock (SaleLines.vue, EasySaleLines.vue) takes them off here
 * by itself, and undoing that sale puts them back.
 */
const { t, locale } = useI18n()
const features = useFeatures()
onMounted(() => void features.ensure())
const { data, error, loading, load, run, manages, role } = useToolData(stockList)
const canMove = () => role.value !== 'viewer'

const adding = ref(false)
const name = ref('')
const quantity = ref('')
const lowAt = ref('')
const saving = ref(false)

/** The item whose amount is being changed, and how. */
const open = ref<{ id: string; kind: 'in' | 'sold' | 'count' } | null>(null)
const amount = ref('')
const removing = ref<string | null>(null)
/** The item whose selling price is being set. */
const pricing = ref<string | null>(null)
const priceText = ref('')
const business = useBusinessStore()
const currency = () => business.current?.currency_code ?? 'GHS'
const minorUnit = () => business.current?.minor_unit ?? 2
const money = (minor: number) => formatMoney(BigInt(minor), currency(), locale.value)

function startPrice(item: StockItem) {
  pricing.value = item.id
  priceText.value = item.price_minor ? toMajorString(BigInt(item.price_minor), minorUnit()) : ''
  open.value = null
  removing.value = null
}

async function savePrice(item: StockItem) {
  if (saving.value) return
  const blank = priceText.value.trim() === ''
  const price = blank ? null : parseMoney(priceText.value, minorUnit())
  if (!blank && (price === null || price <= 0n)) {
    error.value = t('errors.AZ_INVALID_AMOUNT')
    return
  }
  saving.value = true
  const ok = await run((id) => setStockPrice(id, item.id, price))
  saving.value = false
  if (!ok) return
  pricing.value = null
  await load()
}

const number = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(value)
/** A typed amount as a number, or null when it is not a number from 0 to a million. */
function typed(text: string): number | null {
  const clean = text.trim().replace(',', '.')
  if (!/^\d+(\.\d{1,2})?$/.test(clean)) return null
  const value = Number(clean)
  return value <= 1000000 ? value : null
}

async function addItem() {
  const q = quantity.value.trim() === '' ? 0 : typed(quantity.value)
  const low = lowAt.value.trim() === '' ? 0 : typed(lowAt.value)
  if (!name.value.trim() || q === null || low === null) {
    error.value = t('errors.AZ_INVALID_INPUT')
    return
  }
  saving.value = true
  const ok = await run((id) => saveStockItem(id, null, name.value.trim(), low, q))
  saving.value = false
  if (!ok) return
  name.value = ''
  quantity.value = ''
  lowAt.value = ''
  adding.value = false
  await load()
}

function start(item: StockItem, kind: 'in' | 'sold' | 'count') {
  open.value = { id: item.id, kind }
  amount.value = ''
  removing.value = null
}

async function saveMove() {
  const target = open.value
  const value = typed(amount.value)
  if (!target || value === null || (target.kind !== 'count' && value === 0)) {
    error.value = t('errors.AZ_INVALID_INPUT')
    return
  }
  saving.value = true
  const ok = await run((id) => moveStock(id, target.id, target.kind, value))
  saving.value = false
  if (!ok) return
  open.value = null
  await load()
}

async function remove(item: StockItem) {
  saving.value = true
  const ok = await run((id) => removeStockItem(id, item.id))
  saving.value = false
  removing.value = null
  if (ok) await load()
}
useFeatureUsage('stock')
</script>

<template>
  <PageHeader :title="t('tools.names.stock')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <AppAlert v-if="data.low_count > 0" kind="warning" data-testid="stock-low">{{ t('tools.stock.lowCount', { n: data.low_count }, data.low_count) }}</AppAlert>

      <div v-if="features.has('pharmacy')" class="rounded-xl border border-brand-200 bg-brand-50 px-4 py-3 flex items-center justify-between gap-3">
        <span class="text-sm text-brand-900">{{ t('tools.pharmacy.stockHint') }}</span>
        <RouterLink :to="{ name: 'tool-pharmacy' }" class="text-sm font-semibold text-brand-800 underline shrink-0">{{ t('tools.names.pharmacy') }}</RouterLink>
      </div>

      <AppButton v-if="manages && !adding" block class="md:w-auto" data-testid="stock-add" @click="adding = true">{{ t('tools.stock.add') }}</AppButton>
      <form v-if="adding" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" @submit.prevent="addItem">
        <AppInput v-model="name" :label="t('tools.stock.name')" :maxlength="80" required :placeholder="t('tools.stock.namePlaceholder')" />
        <AppInput v-model="quantity" :label="t('tools.stock.haveNow')" inputmode="decimal" :maxlength="10" />
        <AppInput v-model="lowAt" :label="t('tools.stock.warnAt')" inputmode="decimal" :maxlength="10" :hint="t('tools.stock.warnHint')" />
        <div class="flex gap-2">
          <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
          <AppButton variant="ghost" @click="adding = false">{{ t('app.cancel') }}</AppButton>
        </div>
      </form>

      <div v-if="data.items.length === 0 && !adding" class="rounded-xl border border-slate-200 bg-white p-4 space-y-1">
        <p class="font-medium text-slate-900">{{ t('tools.stock.emptyTitle') }}</p>
        <p class="text-slate-600">{{ t('tools.stock.emptyBody') }}</p>
      </div>

      <ul class="space-y-3">
        <li v-for="item in data.items" :key="item.id" class="rounded-xl border bg-white p-4 space-y-3" :class="item.low ? 'border-amber-300' : 'border-slate-200'" data-testid="stock-row">
          <div class="flex items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="font-semibold text-slate-900 break-words">
                {{ item.name }}
                <span v-if="item.generic_name" class="text-sm font-normal text-slate-600">· {{ item.generic_name }}</span>
              </p>
              <p class="text-sm text-slate-700" data-testid="stock-price">
                {{ item.price_minor ? t('tools.stock.priceIs', { price: money(item.price_minor) }) : t('tools.stock.noPrice') }}
              </p>
              <p v-if="item.cost_minor" class="text-sm text-slate-600" data-testid="stock-cost">
                {{ t('expense.lines.cost', { price: money(item.cost_minor) }) }}
              </p>
              <p v-if="item.low" class="text-sm font-medium text-amber-900">{{ t('tools.stock.low') }}</p>
              <p v-if="item.next_expiry" class="text-xs text-slate-600">{{ t('tools.pharmacy.nextExpiry', { date: dayName(item.next_expiry, locale) }) }}</p>
              <p v-if="item.sold_30d > 0" class="text-sm text-slate-600">{{ t('tools.stock.sold30', { n: number(item.sold_30d) }) }}</p>
            </div>
            <p class="shrink-0 text-right">
              <span class="block text-2xl font-semibold tabular-nums text-slate-900" data-testid="stock-quantity">{{ number(item.quantity) }}</span>
              <span class="block text-xs text-slate-600">{{ item.unit_label && item.unit_label !== 'unit' ? item.unit_label : t('tools.stock.left') }}</span>
            </p>
          </div>

          <div v-if="canMove() && open?.id !== item.id" class="grid grid-cols-3 gap-2">
            <AppButton variant="secondary" data-testid="stock-sold" @click="start(item, 'sold')">{{ t('tools.stock.sold') }}</AppButton>
            <AppButton variant="secondary" data-testid="stock-in" @click="start(item, 'in')">{{ t('tools.stock.arrived') }}</AppButton>
            <AppButton variant="secondary" data-testid="stock-count" @click="start(item, 'count')">{{ t('tools.stock.count') }}</AppButton>
          </div>

          <form v-if="open?.id === item.id" class="space-y-3" @submit.prevent="saveMove">
            <AppInput v-model="amount" :label="t(`tools.stock.ask.${open.kind}`)" inputmode="decimal" :maxlength="10" required />
            <div class="flex gap-2">
              <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
              <AppButton variant="ghost" @click="open = null">{{ t('app.cancel') }}</AppButton>
            </div>
          </form>

          <form v-if="pricing === item.id" class="space-y-3" data-testid="stock-price-form" @submit.prevent="savePrice(item)">
            <AppInput v-model="priceText" :label="t('tools.stock.price', { currency: currency() })" inputmode="decimal" :maxlength="16" :hint="t('tools.stock.priceHint')" />
            <div class="flex gap-2">
              <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
              <AppButton variant="ghost" @click="pricing = null">{{ t('app.cancel') }}</AppButton>
            </div>
          </form>

          <div v-if="manages && open?.id !== item.id && pricing !== item.id" class="flex flex-wrap gap-x-5">
            <button type="button" class="text-sm underline text-brand-800 min-h-11" data-testid="stock-set-price" @click="startPrice(item)">
              {{ item.price_minor ? t('tools.stock.changePrice') : t('tools.stock.setPrice') }}
            </button>
            <button v-if="removing !== item.id" type="button" class="text-sm underline text-slate-600 min-h-11" @click="removing = item.id">
              {{ t('tools.stock.remove') }}
            </button>
            <div v-else class="flex flex-wrap items-center gap-2">
              <AppButton variant="danger" :loading="saving" @click="remove(item)">{{ t('tools.stock.removeYes') }}</AppButton>
              <AppButton variant="ghost" @click="removing = null">{{ t('app.cancel') }}</AppButton>
            </div>
          </div>
        </li>
      </ul>

      <p class="text-sm text-slate-600">{{ t('tools.stock.note') }}</p>
    </template>
  </section>
</template>
