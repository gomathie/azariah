<script setup lang="ts">
import { useI18n } from 'vue-i18n'
import AppIcon from '@/components/ui/AppIcon.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import { PLUS_BENEFITS } from './benefits'

const { t } = useI18n()
</script>

<template>
  <section class="space-y-2">
    <h2 class="text-base font-semibold text-slate-900">{{ t('plus.benefitsTitle') }}</h2>
    <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="benefit in PLUS_BENEFITS" :key="benefit.key" class="px-4 py-3 flex gap-3">
        <AppIcon :name="benefit.icon" class="size-6 shrink-0 text-brand-700 mt-0.5" />
        <span>
          <span class="block font-medium text-slate-900">{{ t(`plus.benefits.${benefit.key}.title`) }}</span>
          <span class="block text-sm text-slate-600">{{ t(`plus.benefits.${benefit.key}.body`) }}</span>
        </span>
        <!-- On this screen the speaker works for everyone, so a person can hear what Plus is before paying. -->
        <ListenButton free class="ml-auto" :text="`${t(`plus.benefits.${benefit.key}.title`)}. ${t(`plus.benefits.${benefit.key}.body`)}`" />
      </li>
    </ul>
    <p class="text-sm text-slate-600">{{ t('plus.alwaysFree') }}</p>
  </section>
</template>
