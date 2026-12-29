<script setup lang="ts">
import { useI18n } from 'vue-i18n'

const from = defineModel<string>('from', { required: true })
const to = defineModel<string>('to', { required: true })
const { t } = useI18n()
</script>

<template>
  <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
    <label class="block text-sm font-medium text-slate-700">
      {{ t('reports.from') }}
      <input v-model="from" type="date" class="mt-1 min-h-12 w-full rounded-xl border border-slate-300 bg-white px-3 text-base text-slate-900 focus:border-brand-600 focus:outline-none focus:ring-2 focus:ring-brand-200" />
    </label>
    <label class="block text-sm font-medium text-slate-700">
      {{ t('reports.to') }}
      <input v-model="to" type="date" class="mt-1 min-h-12 w-full rounded-xl border border-slate-300 bg-white px-3 text-base text-slate-900 focus:border-brand-600 focus:outline-none focus:ring-2 focus:ring-brand-200" />
    </label>
  </div>
</template>
