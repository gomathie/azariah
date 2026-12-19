<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import AddTiles from '@/features/daybook/AddTiles.vue'
import { useAddChoices } from '@/features/daybook/addChoices'

const { t } = useI18n()
const { other } = useAddChoices()
</script>

<template>
  <PageHeader :title="t('nav.add')" />
  <section class="p-4 md:p-6 space-y-6 max-w-4xl mx-auto">
    <AddTiles />
    <div class="space-y-2">
      <h2 class="text-sm font-semibold text-slate-600 px-1">{{ t('add.other') }}</h2>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="item in other" :key="item.label">
          <RouterLink :to="item.to" class="flex items-center gap-3 px-4 py-3 min-h-14 hover:bg-slate-50">
            <AppIcon :name="item.icon" class="size-5 shrink-0 text-slate-600" />
            <span class="min-w-0">
              <span class="block font-semibold text-slate-900">{{ item.label }}</span>
              <span class="block text-sm text-slate-600">{{ item.hint }}</span>
            </span>
          </RouterLink>
        </li>
      </ul>
    </div>
  </section>
</template>
