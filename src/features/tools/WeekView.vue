<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { weekSummary } from '@/features/tools/api'
import { dayName, useToolData, weekdayName } from '@/features/tools/useToolData'
import { moneyForSpeech } from '@/utils/moneySpeech'

/**
 * The last seven days in plain sentences, with a speaker that reads them aloud. Every sentence is one figure
 * from the books; nothing is taken away from anything else, so no "profit" is ever said.
 */
const { t, locale } = useI18n()
const { data, error, loading, currency, minorUnit, money } = useToolData(weekSummary)

type Say = (minor: number) => string

function sentences(say: Say): string[] {
  const d = data.value
  if (!d) return []
  const out: string[] = []
  out.push(
    d.sales_count === 0
      ? t('tools.week.noSales')
      : t('tools.week.sales', { amount: say(d.sales_minor), n: d.sales_count }, d.sales_count),
  )
  if (d.sales_before_minor > 0 && d.sales_count > 0) {
    if (d.sales_minor > d.sales_before_minor) out.push(t('tools.week.more', { amount: say(d.sales_minor - d.sales_before_minor) }))
    else if (d.sales_minor < d.sales_before_minor) out.push(t('tools.week.less', { amount: say(d.sales_before_minor - d.sales_minor) }))
    else out.push(t('tools.week.same'))
  }
  if (d.best_day && d.best_day_minor) {
    out.push(t('tools.week.best', { day: weekdayName(d.best_day, locale.value), amount: say(d.best_day_minor) }))
  }
  if (d.received_minor > 0) out.push(t('tools.week.received', { amount: say(d.received_minor) }))
  out.push(d.spent_minor > 0 ? t('tools.week.spent', { amount: say(d.spent_minor) }) : t('tools.week.noSpent'))
  out.push(
    d.owing_count > 0
      ? t('tools.week.owing', { n: d.owing_count, amount: say(d.owing_minor) }, d.owing_count)
      : t('tools.week.noOwing'),
  )
  return out
}

const shown = computed(() => sentences((minor) => money(minor)))
const spoken = computed(() => sentences((minor) => moneyForSpeech(minor, currency.value, minorUnit.value, locale.value)).join(' '))
useFeatureUsage('weekly_summary')
</script>

<template>
  <PageHeader :title="t('tools.names.weekly_summary')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <div class="rounded-2xl bg-brand-900 text-white p-5 space-y-3">
        <div class="flex items-center justify-between gap-3">
          <p class="text-sm text-brand-50">{{ t('tools.week.range', { from: dayName(data.from, locale), to: dayName(data.to, locale) }) }}</p>
          <ListenButton :text="spoken" free light />
        </div>
        <ul class="space-y-2 text-lg leading-snug" data-testid="week-sentences">
          <li v-for="(line, i) in shown" :key="i">{{ line }}</li>
        </ul>
      </div>
      <p class="text-sm text-slate-600">{{ t('tools.week.note') }}</p>
    </template>
  </section>
</template>
