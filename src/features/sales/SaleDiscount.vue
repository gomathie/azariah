<script setup lang="ts">
import { computed, useId } from 'vue'
import { useI18n } from 'vue-i18n'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { discountMinor, discountProblem, type DiscountEntry, type DiscountKind } from '@/features/sales/discount'
import { formatMoney } from '@/utils/money'

// One discount on the whole sale (Azaria Premium). The parent shows this only to a Premium shop.
const props = defineProps<{
  /** The typed amount or the items' total, before the discount. */
  subtotal: bigint | null
  currency: string
  minorUnit: number
}>()
const entry = defineModel<DiscountEntry | null>({ default: null })
const { t, locale } = useI18n()
const percentId = useId()
const money = (minor: bigint) => formatMoney(minor, props.currency, locale.value)

const off = computed(() => discountMinor(props.subtotal, entry.value))
const problem = computed(() => (props.subtotal === null ? null : discountProblem(props.subtotal, entry.value)))
const toPay = computed(() => (props.subtotal !== null && off.value !== null && problem.value === null ? props.subtotal - off.value : null))

function open() {
  entry.value = { kind: 'amount', amountMinor: null, percentText: '' }
}
function setKind(kind: DiscountKind) {
  if (entry.value) entry.value = { ...entry.value, kind }
}
function setAmount(value: bigint | null) {
  if (entry.value) entry.value = { ...entry.value, amountMinor: value }
}
function setPercent(event: Event) {
  if (entry.value) entry.value = { ...entry.value, percentText: (event.target as HTMLInputElement).value }
}
</script>

<template>
  <section class="space-y-3" data-testid="sale-discount">
    <button
      v-if="!entry"
      type="button"
      class="min-h-11 text-sm font-medium text-brand-800 underline"
      data-testid="sale-discount-add"
      @click="open"
    >
      {{ t('sale.discount.add') }}
    </button>

    <div v-else class="rounded-xl border border-slate-200 bg-white p-3 space-y-3">
      <div class="flex items-center justify-between gap-3">
        <h2 class="text-sm font-medium text-slate-700">{{ t('sale.discount.title') }}</h2>
        <div class="inline-flex rounded-full border border-slate-300 p-0.5" role="group" :aria-label="t('sale.discount.how')">
          <button
            v-for="kind in (['amount', 'percent'] as const)"
            :key="kind"
            type="button"
            class="min-h-10 min-w-14 rounded-full px-3 text-sm font-semibold"
            :class="entry.kind === kind ? 'bg-brand-700 text-white' : 'text-slate-700'"
            :aria-pressed="entry.kind === kind"
            :data-testid="`sale-discount-${kind}`"
            @click="setKind(kind)"
          >
            {{ kind === 'amount' ? currency : '%' }}
          </button>
        </div>
      </div>

      <MoneyInput
        v-if="entry.kind === 'amount'"
        :model-value="entry.amountMinor"
        :label="t('sale.discount.amount')"
        :currency="currency"
        :minor-unit="minorUnit"
        @update:model-value="setAmount"
      />
      <div v-else class="space-y-1">
        <label :for="percentId" class="block text-sm font-medium text-slate-700">{{ t('sale.discount.percent') }}</label>
        <input
          :id="percentId"
          :value="entry.percentText"
          inputmode="decimal"
          maxlength="5"
          class="block w-full min-h-12 rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 focus:border-brand-600 focus:ring-2 focus:ring-brand-200"
          @input="setPercent"
        />
      </div>

      <p v-if="problem && (entry.amountMinor !== null || entry.percentText !== '')" class="text-sm text-red-700" role="alert">
        {{ t(problem) }}
      </p>

      <dl v-if="toPay !== null && subtotal !== null && off !== null" class="rounded-xl bg-slate-100 px-4 py-3 space-y-1 text-sm" data-testid="sale-discount-summary">
        <div class="flex justify-between gap-3">
          <dt class="text-slate-700">{{ t('sale.discount.subtotal') }}</dt>
          <dd class="tabular-nums text-slate-900">{{ money(subtotal) }}</dd>
        </div>
        <div class="flex justify-between gap-3">
          <dt class="text-slate-700">{{ t('sale.discount.title') }}</dt>
          <dd class="tabular-nums text-slate-900">−{{ money(off) }}</dd>
        </div>
        <div class="flex justify-between gap-3 text-base font-semibold">
          <dt class="text-slate-900">{{ t('sale.discount.toPay') }}</dt>
          <dd class="tabular-nums text-slate-900" data-testid="sale-discount-to-pay">{{ money(toPay) }}</dd>
        </div>
      </dl>

      <button type="button" class="min-h-11 text-sm text-red-800 underline" data-testid="sale-discount-remove" @click="entry = null">
        {{ t('sale.discount.remove') }}
      </button>
    </div>
  </section>
</template>
