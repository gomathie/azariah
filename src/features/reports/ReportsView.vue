<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
/** Reports, and beside it the shop's invoices and receipts. The open tab is in the address, so Back returns to it. */
import { computed } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import DocumentList from '@/features/documents/DocumentList.vue'
import ReportPanel from '@/features/reports/ReportPanel.vue'
import { useBusinessStore } from '@/stores/business'

const { t } = useI18n()
const route = useRoute()
const business = useBusinessStore()

// A viewer may read reports but the database does not open documents for them.
const canSeeDocuments = computed(() => !!business.current && business.current.role !== 'viewer')
const tab = computed(() => {
  const asked = route.query.tab
  return canSeeDocuments.value && (asked === 'invoices' || asked === 'receipts') ? asked : 'reports'
})
const tabs = computed(() => [
  { id: 'reports', label: t('reports.title'), to: { name: 'reports' } },
  { id: 'invoices', label: t('documents.invoices'), to: { name: 'reports', query: { tab: 'invoices' } } },
  { id: 'receipts', label: t('documents.receipts'), to: { name: 'reports', query: { tab: 'receipts' } } },
])
useFeatureUsage('reports')
</script>

<template>
  <PageHeader :title="t('reports.title')" wide />
  <section class="mx-auto max-w-6xl space-y-5 px-4 py-5 md:max-w-[70rem] md:px-6 md:py-7">
    <nav v-if="canSeeDocuments" class="no-print grid grid-cols-3 gap-1 rounded-2xl bg-slate-100 p-1 md:max-w-lg" :aria-label="t('reports.title')">
      <RouterLink
        v-for="item in tabs"
        :key="item.id"
        :to="item.to"
        replace
        :aria-current="tab === item.id ? 'page' : undefined"
        class="flex min-h-11 min-w-0 items-center justify-center rounded-xl px-1 text-center text-xs font-semibold leading-tight transition-colors sm:text-sm"
        :class="tab === item.id ? 'bg-white text-brand-800 shadow-sm' : 'text-slate-700 hover:bg-white/60 hover:text-slate-900'"
        :data-testid="`tab-${item.id}`"
        >{{ item.label }}</RouterLink
      >
    </nav>
    <ReportPanel v-if="tab === 'reports'" />
    <DocumentList v-else :key="tab" :kind="tab === 'invoices' ? 'invoice' : 'receipt'" />
  </section>
</template>
