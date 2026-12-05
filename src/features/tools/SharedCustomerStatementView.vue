<script setup lang="ts">
/**
 * What a customer sees through a reminder link (/c/:token): what they still owe this shop, as the books
 * stand now, and where to pay. Read-only, no sign-in. This page never shows a stand-in.
 */
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import { getSharedCustomerStatement } from '@/features/tools/api'
import { safeColour, safeLogo } from '@/features/tools/logo'
import { dayName } from '@/features/tools/useToolData'
import { useSharedLink } from '@/features/tools/useSharedLink'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const { data, loading, problem } = useSharedLink(getSharedCustomerStatement)
const money = (minor: number) => formatMoney(BigInt(minor), data.value?.currency_code ?? 'GHS', locale.value)
const logo = computed(() => safeLogo(data.value?.branding?.logo))
const colour = computed(() => safeColour(data.value?.branding?.colour) ?? '#0f766e')
</script>

<template>
  <main class="min-h-dvh bg-slate-100 px-4 py-6">
    <div class="max-w-lg mx-auto space-y-4">
      <p v-if="loading" class="text-center text-slate-600 py-16" role="status">{{ t('app.loading') }}</p>

      <div v-else-if="problem" class="rounded-2xl bg-white border border-slate-200 px-6 py-10 text-center space-y-2" role="alert">
        <p class="text-lg font-semibold text-slate-900">{{ problem === 'network' ? t('documents.sharedOffline') : t('tools.shared.missing') }}</p>
        <p class="text-sm text-slate-600">{{ problem === 'network' ? t('documents.sharedOfflineHint') : t('tools.shared.missingHint') }}</p>
      </div>

      <article v-else-if="data" class="bg-white rounded-2xl overflow-hidden border border-slate-200">
        <div class="h-2" :style="{ backgroundColor: colour }" aria-hidden="true" />
        <div class="px-6 py-6 space-y-5">
          <header class="flex items-center gap-3">
            <img v-if="logo" :src="logo" alt="" class="size-12 rounded-xl object-contain border border-slate-200" />
            <div class="min-w-0">
              <h1 class="font-bold text-slate-900 text-lg leading-tight break-words">{{ data.business_name }}</h1>
              <p v-if="data.business_phone" class="text-sm text-slate-600">{{ data.business_phone }}</p>
            </div>
          </header>

          <p class="text-slate-900">{{ t('tools.shared.hello', { name: data.customer_name }) }}</p>

          <div class="rounded-xl text-white px-5 py-4" :style="{ backgroundColor: colour }">
            <p class="text-xs font-semibold uppercase tracking-wide opacity-90">{{ t('tools.shared.youOwe') }}</p>
            <p class="mt-0.5 text-3xl font-extrabold tracking-tight break-words" data-testid="shared-owed">{{ money(data.outstanding_minor) }}</p>
            <p class="text-sm opacity-90">{{ t('tools.shared.asOf', { date: dayName(data.as_of, locale) }) }}</p>
          </div>

          <p v-if="data.outstanding_minor <= 0" class="font-semibold text-emerald-800">{{ t('tools.shared.nothing') }}</p>

          <ul v-if="data.lines.length" class="divide-y divide-slate-200 border-y border-slate-200">
            <li v-for="(line, i) in data.lines" :key="i" class="py-2.5 flex justify-between gap-3 text-sm">
              <span class="min-w-0">
                <span class="block font-medium text-slate-900 break-words">{{ line.description || t('tools.shared.item') }}</span>
                <span class="block text-slate-600">{{ dayName(line.date, locale) }}</span>
              </span>
              <span class="shrink-0 font-semibold tabular-nums text-slate-900">{{ money(line.left_minor) }}</span>
            </li>
          </ul>

          <div v-if="data.momo_number && data.outstanding_minor > 0" class="rounded-xl bg-slate-50 border border-slate-200 px-4 py-3.5 space-y-1" data-testid="shared-pay">
            <p class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('tools.shared.payTo') }}</p>
            <p class="text-xl font-bold text-slate-900 tracking-wide">{{ data.momo_number }}</p>
            <p v-if="data.momo_name" class="text-sm text-slate-600">{{ data.momo_name }}</p>
            <p class="text-sm text-slate-600">{{ t('tools.shared.payHint') }}</p>
          </div>
        </div>
      </article>

      <footer v-if="!data?.branding?.hide_footer" class="flex items-center justify-center gap-2 pt-2 text-xs text-slate-600">
        <BrandMark class="size-5" />
        <span>{{ t('documents.sharedFooter') }}</span>
      </footer>
    </div>
  </main>
</template>
