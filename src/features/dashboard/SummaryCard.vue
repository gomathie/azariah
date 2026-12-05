<script setup lang="ts">
import ListenButton from '@/components/ui/ListenButton.vue'
import { minorUnitFor } from '@/utils/locales'
import { formatMoney, formatSignedMoney } from '@/utils/money'
import { moneyForSpeech } from '@/utils/moneySpeech'

defineProps<{
  label: string
  minor: number | bigint
  currency: string
  locale: string
  /** Show + or − in front, for a figure that can go either way. */
  signed?: boolean
}>()
</script>

<template>
  <article class="h-full rounded-xl border border-slate-200 bg-white px-3 py-3">
    <div class="flex items-start justify-between gap-1">
      <h2 class="text-sm font-medium text-slate-600">{{ label }}</h2>
      <ListenButton class="-mt-2 -mr-2" :text="`${label}. ${moneyForSpeech(minor, currency, minorUnitFor(currency), locale)}`" />
    </div>
    <p class="text-lg font-semibold text-slate-900 tabular-nums break-words">
      {{ signed ? formatSignedMoney(BigInt(minor), currency, locale) : formatMoney(BigInt(minor), currency, locale) }}
    </p>
  </article>
</template>
