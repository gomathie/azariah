<script setup lang="ts">
/**
 * Home in easy mode (Azaria Plus): today's figure and three large picture buttons.
 * Everything else is one tap away behind "More".
 */
import { computed } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import { formatMoney } from '@/utils/money'
import BalanceAmount from '@/features/dashboard/BalanceAmount.vue'
import { moneyForSpeech } from '@/utils/moneySpeech'

const props = defineProps<{
  soldMinor: number
  availableMinor: bigint
  owedMinor: number
  currency: string
  minorUnit: number
  /** A viewer only reads, so the buttons that record things are left out. */
  canRecord: boolean
}>()
defineEmits<{ more: [] }>()

const { t, locale } = useI18n()
const words = (minor: number | bigint) => moneyForSpeech(minor, props.currency, props.minorUnit, locale.value)

const actions = computed<{ to: { name: string }; label: string; icon: IconName; tone: string; hint?: string; say: string }[]>(() => [
  ...(props.canRecord
    ? [
        { to: { name: 'add-sale' }, label: t('easy.sold'), icon: 'sale' as const, tone: 'bg-brand-700 text-white', say: t('easy.sold') },
        { to: { name: 'add-expense' }, label: t('easy.spent'), icon: 'expense' as const, tone: 'bg-white text-slate-900 border-2 border-slate-300', say: t('easy.spent') },
      ]
    : []),
  {
    to: { name: 'customers' },
    label: t('easy.owesMe'),
    icon: 'people' as const,
    tone: 'bg-white text-slate-900 border-2 border-slate-300',
    hint: formatMoney(props.owedMinor, props.currency, locale.value),
    say: `${t('easy.owesMe')}. ${words(props.owedMinor)}`,
  },
])
</script>

<template>
  <div class="space-y-4" data-testid="simple-home">
    <article class="rounded-2xl bg-brand-700 text-white p-4 space-y-3">
      <div class="flex items-start justify-between gap-2">
        <div class="min-w-0">
          <h2 class="text-base font-medium text-brand-100">{{ t('easy.soldToday') }}</h2>
          <p class="text-4xl font-semibold tabular-nums break-words" data-testid="simple-sold">{{ formatMoney(soldMinor, currency, locale) }}</p>
        </div>
        <ListenButton light :text="`${t('easy.soldToday')}. ${words(soldMinor)}`" />
      </div>
      <div class="flex items-center justify-between gap-2 rounded-xl bg-brand-800 px-3 py-2">
        <p>
          <span class="block text-sm text-brand-100">{{ t('dashboard.moneyAvailable') }}</span>
          <BalanceAmount class="text-xl font-semibold tabular-nums break-words" :minor="availableMinor" :currency="currency" />
        </p>
        <ListenButton light :text="`${t('dashboard.moneyAvailable')}. ${words(availableMinor)}`" />
      </div>
    </article>

    <ul class="space-y-3">
      <li v-for="action in actions" :key="action.label" class="flex items-center gap-2">
        <RouterLink :to="action.to" class="flex-1 min-w-0 rounded-2xl px-4 min-h-24 flex items-center gap-4" :class="action.tone">
          <AppIcon :name="action.icon" class="size-12 shrink-0" />
          <span class="min-w-0">
            <span class="block text-xl font-semibold break-words">{{ action.label }}</span>
            <span v-if="action.hint" class="block text-base tabular-nums">{{ action.hint }}</span>
          </span>
        </RouterLink>
        <ListenButton :text="action.say" />
      </li>
    </ul>

    <button type="button" class="btn btn-secondary btn-lg w-full" data-testid="simple-more" @click="$emit('more')">
      {{ t('easy.more') }}
    </button>
  </div>
</template>
