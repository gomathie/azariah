<script setup lang="ts">
import { onMounted } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import { usePlusTools } from '@/features/tools/plusTools'

/** The shop's Plus tools, all of them while the shop has Azaria Plus, and only those this person may use. */
const { t } = useI18n()
const { tools, ensure } = usePlusTools()
onMounted(() => void ensure())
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
