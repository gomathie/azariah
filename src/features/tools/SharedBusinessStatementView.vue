<script setup lang="ts">
/**
 * What a bank or lender sees through an owner's link (/s/:token): the business statement as Azaria kept it on
 * the day the link was made. Read-only, no sign-in. This page never shows a stand-in.
 */
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import { getSharedBusinessStatement } from '@/features/tools/api'
import StatementTable from '@/features/tools/StatementTable.vue'
import { dayName } from '@/features/tools/useToolData'
import { useSharedLink } from '@/features/tools/useSharedLink'

const { t, locale } = useI18n()
const { data, loading, problem } = useSharedLink(getSharedBusinessStatement)
</script>

<template>
  <main class="min-h-dvh bg-slate-100 px-4 py-6">
    <div class="max-w-2xl mx-auto space-y-4">
      <p v-if="loading" class="text-center text-slate-600 py-16" role="status">{{ t('app.loading') }}</p>

      <div v-else-if="problem" class="rounded-2xl bg-white border border-slate-200 px-6 py-10 text-center space-y-2" role="alert">
        <p class="text-lg font-semibold text-slate-900">{{ problem === 'network' ? t('documents.sharedOffline') : t('tools.shared.missing') }}</p>
        <p class="text-sm text-slate-600">{{ problem === 'network' ? t('documents.sharedOfflineHint') : t('tools.shared.missingHint') }}</p>
      </div>

      <template v-else-if="data">
        <header class="space-y-1">
          <h1 class="text-2xl font-bold text-slate-900">{{ t('tools.statement.publicTitle') }}</h1>
          <p class="text-slate-600" data-testid="lender-made">{{ t('tools.statement.publicMade', { date: dayName(data.made_at, locale) }) }}</p>
        </header>
        <StatementTable :statement="data" />
        <p class="text-sm text-slate-600">{{ t('tools.statement.publicNote') }}</p>
      </template>

      <footer class="flex items-center justify-center gap-2 pt-2 text-xs text-slate-600">
        <BrandMark class="size-5" />
        <span>{{ t('tools.statement.publicFooter') }}</span>
      </footer>
    </div>
  </main>
</template>
