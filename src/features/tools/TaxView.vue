<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { saveTaxRate, taxSummary } from '@/features/tools/api'
import { monthName, useToolData } from '@/features/tools/useToolData'

/**
 * Sales month by month, laid out for a tax form, with an estimate at a rate the owner types. Azaria holds no
 * tax rate of its own and files nothing: which tax applies to a shop is for the tax office or an accountant.
 */
const { t, locale } = useI18n()
const year = ref<number | null>(null)
const { data, error, loading, load, run, money } = useToolData((id) => taxSummary(id, year.value))

const rate = ref('')
const saving = ref(false)
watch(data, (d) => {
  if (d && rate.value === '' && d.rate_percent !== null) rate.value = String(d.rate_percent)
})

async function saveRate() {
  const clean = rate.value.trim().replace(',', '.')
  if (!/^\d{1,2}(\.\d{1,2})?$/.test(clean) || Number(clean) > 50) {
    error.value = t('tools.tax.rateProblem')
    return
  }
  saving.value = true
  const ok = await run((id) => saveTaxRate(id, Number(clean)))
  saving.value = false
  if (ok) await load()
}

async function go(change: number) {
  if (!data.value) return
  year.value = data.value.year + change
  await load()
}
const thisYear = new Date().getFullYear()
useFeatureUsage('tax')
</script>

<template>
  <PageHeader :title="t('tools.names.tax')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert kind="warning">{{ t('tools.tax.warning') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <form class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" @submit.prevent="saveRate">
        <AppInput v-model="rate" :label="t('tools.tax.rate')" inputmode="decimal" :maxlength="5" :hint="t('tools.tax.rateHint')" />
        <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
      </form>

      <div class="flex items-center justify-between gap-2">
        <AppButton variant="secondary" @click="go(-1)">‹ {{ data.year - 1 }}</AppButton>
        <p class="font-semibold text-slate-900" data-testid="tax-year">{{ data.year }}</p>
        <AppButton variant="secondary" :disabled="data.year >= thisYear" @click="go(1)">{{ data.year + 1 }} ›</AppButton>
      </div>

      <div class="rounded-xl border border-slate-200 bg-white overflow-x-auto focus-visible:ring-2 focus-visible:ring-brand-600" tabindex="0" role="region" :aria-label="t('tools.tax.caption', { year: data.year })">
        <table class="w-full text-sm">
          <caption class="sr-only">{{ t('tools.tax.caption', { year: data.year }) }}</caption>
          <thead>
            <tr class="text-left text-slate-600 border-b border-slate-200">
              <th scope="col" class="px-3 py-2 font-medium">{{ t('tools.statement.month') }}</th>
              <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.tax.sales') }}</th>
              <th scope="col" class="px-3 py-2 font-medium text-right">{{ t('tools.tax.estimate') }}</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="m in data.months" :key="m.month" class="border-b border-slate-100">
              <th scope="row" class="px-3 py-2 font-medium text-slate-900 text-left whitespace-nowrap">{{ monthName(m.month, locale) }}</th>
              <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap">{{ money(m.sales_minor) }}</td>
              <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap">{{ m.estimate_minor === null ? '—' : money(m.estimate_minor) }}</td>
            </tr>
          </tbody>
          <tfoot>
            <tr class="font-semibold">
              <th scope="row" class="px-3 py-2 text-left text-slate-900">{{ t('tools.tax.total') }}</th>
              <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap" data-testid="tax-sales">{{ money(data.sales_minor) }}</td>
              <td class="px-3 py-2 text-right tabular-nums text-slate-900 whitespace-nowrap" data-testid="tax-estimate">{{ data.estimate_minor === null ? '—' : money(data.estimate_minor) }}</td>
            </tr>
          </tfoot>
        </table>
      </div>
      <p class="text-sm text-slate-600">{{ data.rate_percent === null ? t('tools.tax.noRate') : t('tools.tax.how', { rate: data.rate_percent }) }}</p>
    </template>
  </section>
</template>
