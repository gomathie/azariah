<script setup lang="ts">
import type { ReportTableData } from '@/features/reports/build'

defineProps<{ table: ReportTableData; emptyText: string; label: string }>()
</script>

<template>
  <div role="region" :aria-label="label" tabindex="0" class="overflow-x-auto overscroll-x-contain rounded-2xl border border-slate-200 bg-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-700">
    <table class="text-sm" :class="table.columns.length > 3 ? 'min-w-[38rem]' : 'w-full min-w-full'">
      <thead class="bg-slate-50">
        <tr>
          <th
            v-for="column in table.columns"
            :key="column.key"
            scope="col"
            class="whitespace-nowrap border-b border-slate-200 px-3 py-3 font-semibold text-slate-700"
            :class="column.numeric ? 'text-right' : 'text-left'"
          >
            {{ column.label }}
          </th>
        </tr>
      </thead>
      <tbody>
        <tr v-if="table.rows.length === 0">
          <td :colspan="table.columns.length" class="px-4 py-8 text-center text-slate-600">{{ emptyText }}</td>
        </tr>
        <tr v-for="(row, index) in table.rows" :key="index">
          <td
            v-for="column in table.columns"
            :key="column.key"
            class="border-b border-slate-100 px-3 py-3 text-slate-800 even:bg-slate-50/60"
            :class="column.numeric ? 'text-right tabular-nums whitespace-nowrap' : 'text-left'"
          >
            {{ row[column.key]?.text }}
          </td>
        </tr>
      </tbody>
      <tfoot v-if="table.footer">
        <tr class="bg-slate-100 font-semibold text-slate-900">
          <td
            v-for="column in table.columns"
            :key="column.key"
            class="border-t border-slate-300 px-3 py-3"
            :class="column.numeric ? 'text-right tabular-nums whitespace-nowrap' : 'text-left'"
          >
            {{ table.footer[column.key]?.text }}
          </td>
        </tr>
        <tr v-for="(row, index) in table.after ?? []" :key="`after-${index}`" class="bg-slate-50 text-slate-700" data-testid="report-after">
          <td
            v-for="column in table.columns"
            :key="column.key"
            class="px-3 py-3"
            :class="column.numeric ? 'text-right tabular-nums whitespace-nowrap' : 'text-left'"
          >
            {{ row[column.key]?.text }}
          </td>
        </tr>
      </tfoot>
    </table>
  </div>
</template>
