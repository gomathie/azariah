<script setup lang="ts">
/** One row of a settings list: icon, title, a hint under it, an optional value on the right. */
import { RouterLink, type RouteLocationRaw } from 'vue-router'
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'

defineProps<{
  title: string
  hint?: string
  value?: string
  icon?: IconName
  /** Where the row goes. Without it the row is a button and emits `press`. */
  to?: RouteLocationRaw
  tone?: 'danger'
  busy?: boolean
}>()
defineEmits<{ press: [] }>()
</script>

<template>
  <component
    :is="to ? RouterLink : 'button'"
    :to="to"
    :type="to ? undefined : 'button'"
    :disabled="to ? undefined : busy"
    class="w-full text-left px-4 py-3 min-h-14 flex items-center gap-3 hover:bg-slate-50 disabled:opacity-60"
    @click="to ? undefined : $emit('press')"
  >
    <AppIcon v-if="icon" :name="icon" class="size-5 shrink-0" :class="tone === 'danger' ? 'text-red-700' : 'text-slate-500'" />
    <span class="flex-1 min-w-0">
      <span class="block font-medium" :class="tone === 'danger' ? 'text-red-700' : 'text-slate-900'">{{ title }}</span>
      <span v-if="hint" class="block text-sm text-slate-600">{{ hint }}</span>
    </span>
    <span v-if="value" class="text-sm text-slate-600 text-right max-w-[45%] truncate">{{ value }}</span>
    <svg v-if="to" viewBox="0 0 24 24" class="size-4 shrink-0 text-slate-400" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
      <path d="M9 5l7 7-7 7" />
    </svg>
  </component>
</template>
