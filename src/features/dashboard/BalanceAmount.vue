<script setup lang="ts">
/**
 * A balance on the green card on Home. Below zero it is red on a white label with a warning mark (owner, 2026-12-19):
 * red straight on the green cannot be read, and colour alone does not reach everyone.
 */
import { useI18n } from 'vue-i18n'
import { formatMoney } from '@/utils/money'

defineProps<{ minor: bigint; currency: string }>()
const { t, locale } = useI18n()
</script>

<template>
  <span v-if="minor >= 0n">{{ formatMoney(minor, currency, locale) }}</span>
  <span v-else class="inline-flex max-w-full items-center gap-1.5 rounded-lg bg-white px-2 text-red-700" data-testid="balance-below-zero">
    <svg viewBox="0 0 20 20" class="size-[0.8em] shrink-0" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
      <path d="M10 3 18 17H2Z M10 8v4 M10 14.5v.01" />
    </svg>
    <span class="sr-only">{{ t('dashboard.belowZero') }}</span>
    <span class="min-w-0 break-words">{{ formatMoney(minor, currency, locale) }}</span>
  </span>
</template>
