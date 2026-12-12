<script setup lang="ts">
import { computed, onMounted } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import { EARLY_FEATURES, type EarlyFeature } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { useBusinessStore } from '@/stores/business'

/** The shop's Plus tools: only those the Azaria team has switched on for this shop, and only those this person may use. */
const { t } = useI18n()
const business = useBusinessStore()
const features = useFeatures()
onMounted(() => void features.ensure())

const ROUTES: Record<EarlyFeature, string> = {
  collect: 'tool-collect',
  branding: 'tool-branding',
  oversight: 'tool-day',
  weekly_summary: 'tool-week',
  stock: 'tool-stock',
  loan_record: 'tool-statement',
  branches: 'tool-shops',
  tax: 'tool-tax',
  paper: 'tool-paper',
  pharmacy: 'tool-pharmacy',
}
/** Who may open each tool. The database checks again. */
const ROLES: Record<EarlyFeature, readonly string[]> = {
  collect: ['owner', 'manager', 'staff'],
  branding: ['owner', 'manager'],
  oversight: ['owner', 'manager', 'staff'],
  weekly_summary: ['owner', 'manager', 'staff', 'viewer'],
  stock: ['owner', 'manager', 'staff', 'viewer'],
  loan_record: ['owner'],
  branches: ['owner', 'manager'],
  tax: ['owner', 'manager'],
  paper: ['owner', 'manager', 'staff'],
  pharmacy: ['owner', 'manager', 'staff', 'viewer'],
}

const tools = computed(() =>
  EARLY_FEATURES.filter((f) => f !== 'branding' && features.has(f) && ROLES[f].includes(business.current?.role ?? 'viewer')).map((f) => ({
    feature: f,
    route: ROUTES[f],
  })),
)
</script>

<template>
  <PageHeader :title="t('tools.title')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <p class="text-slate-600">{{ t('tools.intro') }}</p>
    <p v-if="tools.length === 0" class="rounded-xl border border-slate-200 bg-white p-4 text-slate-600" data-testid="tools-empty">
      {{ t('tools.none') }}
    </p>
    <ul v-else class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="tool in tools" :key="tool.feature">
        <RouterLink :to="{ name: tool.route }" class="px-4 py-3 min-h-16 flex items-center gap-3" :data-testid="`tool-${tool.feature}`">
          <span class="min-w-0 flex-1">
            <span class="block font-semibold text-slate-900">{{ t(`tools.names.${tool.feature}`) }}</span>
            <span class="block text-sm text-slate-600">{{ t(`tools.about.${tool.feature}`) }}</span>
          </span>
          <span aria-hidden="true" class="text-slate-400 text-xl leading-none">›</span>
        </RouterLink>
      </li>
    </ul>
  </section>
</template>
