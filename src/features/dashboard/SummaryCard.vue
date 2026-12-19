<script setup lang="ts">
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import { minorUnitFor } from '@/utils/locales'
import { formatMoney, formatSignedMoney } from '@/utils/money'
import { moneyForSpeech } from '@/utils/moneySpeech'

withDefaults(
  defineProps<{
    label: string
    minor: number | bigint
    currency: string
    locale: string
    /** Show + or − in front, for a figure that can go either way. */
    signed?: boolean
    /** A small picture beside the label, tinted by what the figure is: money in, money out, owed, or neither. */
    icon?: IconName
    tone?: 'in' | 'out' | 'owed' | 'plain'
    /** The card opens another screen, so it shows an arrow. */
    opens?: boolean
  }>(),
  { signed: false, icon: undefined, tone: 'plain', opens: false },
)

const TONES = {
  in: 'bg-emerald-50 text-emerald-700',
  out: 'bg-amber-50 text-amber-800',
  owed: 'bg-brand-50 text-brand-700',
  plain: 'bg-slate-100 text-slate-700',
} as const
</script>

<template>
  <article class="h-full rounded-2xl border border-slate-200 bg-white p-3 shadow-sm">
    <div class="flex items-center gap-2">
      <span v-if="icon" class="size-8 shrink-0 rounded-xl flex items-center justify-center" :class="TONES[tone]" aria-hidden="true">
        <AppIcon :name="icon" class="size-4.5" />
      </span>
      <h2 class="min-w-0 flex-1 text-sm font-medium text-slate-600 leading-snug">{{ label }}</h2>
      <ListenButton class="-my-2 -mr-2 shrink-0" :text="`${label}. ${moneyForSpeech(minor, currency, minorUnitFor(currency), locale)}`" />
    </div>
    <p class="mt-2 flex items-baseline justify-between gap-2 text-lg font-semibold text-slate-900 tabular-nums break-words">
      <span class="min-w-0" :class="minor < 0 ? 'text-red-700' : ''">{{ signed ? formatSignedMoney(BigInt(minor), currency, locale) : formatMoney(BigInt(minor), currency, locale) }}</span>
      <span v-if="opens" aria-hidden="true" class="text-slate-400 font-normal">›</span>
    </p>
  </article>
</template>
