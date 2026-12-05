<script setup lang="ts">
/** The business statement itself, as the owner sees it and as a lender sees it through the link, so they never differ. */
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import type { BusinessStatement } from '@/features/tools/api'
import { dayName, monthName } from '@/features/tools/useToolData'
import { formatMoney } from '@/utils/money'

const props = defineProps<{ statement: BusinessStatement }>()
const { t, locale } = useI18n()
const money = (minor: number) => formatMoney(BigInt(minor), props.statement.currency_code, locale.value)
/** Months from before the shop began with Azaria would be rows of zeros, so they are left out. */
const months = computed(() => {
  const all = props.statement.months
  const began = (props.statement.using_since ?? '').slice(0, 7)
  const kept = all.filter((m) => m.month >= began)
  return kept.length ? kept : all.slice(-1)
})
</script>

<template>
  <div class="space-y-4">
    <div class="rounded-xl border border-slate-200 bg-white p-4 space-y-1">
      <p class="text-xl font-bold text-slate-900 break-words">{{ statement.business_name }}</p>
      <p v-if="statement.business_phone" class="text-slate-600">{{ statement.business_phone }}</p>
      <p class="text-sm text-slate-600">{{ t('tools.statement.since', { date: dayName(statement.using_since, locale) }) }}</p>
      <p class="text-sm text-slate-600">{{ t('tools.statement.asOf', { date: dayName(statement.as_of, locale) }) }}</p>
    </div>

    <!-- On a phone each month is its own card, so nothing runs off the side. -->
    <ul class="space-y-3 sm:hidden">
      <li v-for="m in months" :key="m.month" class="rounded-xl border border-slate-200 bg-white p-4" data-testid="statement-month-card">
        <p class="font-semibold text-slate-900">{{ monthName(m.month, locale) }}</p>
        <dl class="mt-2 space-y-1 text-sm">
          <div class="flex justify-between gap-3">
            <dt class="text-slate-600">{{ t('tools.statement.sales') }}</dt>
            <dd class="tabular-nums text-slate-900">{{ money(m.sales_minor) }}</dd>
          </div>
          <div class="flex justify-between gap-3">
            <dt class="text-slate-600">{{ t('tools.statement.received') }}</dt>
            <dd class="tabular-nums text-slate-900">{{ money(m.received_minor) }}</dd>
          </div>
          <div class="flex justify-between gap-3">
            <dt class="text-slate-600">{{ t('tools.statement.spent') }}</dt>
            <dd class="tabular-nums text-slate-900">{{ money(m.spent_minor) }}</dd>
          </div>
          <div class="flex justify-between gap-3">
            <dt class="text-slate-600">{{ t('tools.statement.days') }}</dt>
            <dd class="tabular-nums text-slate-900">{{ m.days_with_entries }}</dd>
          </div>
        </dl>
      </li>
    </ul>

    <div class="hidden sm:block rounded-xl border border-slate-200 bg-white overflow-x-auto focus-visible:ring-2 focus-visible:ring-brand-600" tabindex="0" role="region" :aria-label="t('tools.statement.byMonth')">
      <table class="w-full text-sm">
        <caption class="sr-only">{{ t('tools.statement.byMonth') }}</caption>
        <thead>
          <tr class="text-left text-slate-600 border-b border-slate-200">
            <th scope="col" class="px-3 py-2 font-medium">{{ t('tools.statement.month') }}</th>
            <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.statement.sales') }}</th>
            <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.statement.received') }}</th>
            <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.statement.spent') }}</th>
            <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.statement.days') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="m in months" :key="m.month" class="border-b border-slate-100 last:border-0" data-testid="statement-month">
            <th scope="row" class="px-3 py-2 font-medium text-slate-900 text-left whitespace-nowrap">{{ monthName(m.month, locale) }}</th>
            <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap">{{ money(m.sales_minor) }}</td>
            <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap">{{ money(m.received_minor) }}</td>
            <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap">{{ money(m.spent_minor) }}</td>
            <td class="px-3 py-2 text-right tabular-nums text-slate-900">{{ m.days_with_entries }}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="text-sm text-slate-600">{{ t('tools.statement.columns') }}</p>

    <dl class="rounded-xl border border-slate-200 bg-white divide-y divide-slate-200">
      <div class="px-4 py-3 flex justify-between gap-3">
        <dt class="text-slate-600">{{ t('tools.statement.moneyAvailable') }}</dt>
        <dd class="font-semibold tabular-nums text-slate-900">{{ money(statement.money_available_minor) }}</dd>
      </div>
      <div class="px-4 py-3 flex justify-between gap-3">
        <dt class="text-slate-600">{{ t('tools.statement.customersOwe') }}</dt>
        <dd class="font-semibold tabular-nums text-slate-900">{{ money(statement.customers_owe_minor) }}</dd>
      </div>
      <div class="px-4 py-3 flex justify-between gap-3">
        <dt class="text-slate-600">{{ t('tools.statement.loansToPay') }}</dt>
        <dd class="font-semibold tabular-nums text-slate-900">{{ money(statement.loans_to_pay_minor) }}</dd>
      </div>
    </dl>
  </div>
</template>
