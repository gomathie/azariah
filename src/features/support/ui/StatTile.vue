<script setup lang="ts">
/** One headline figure: the number, what it counts, and how it moved against the week before. */
import { computed } from 'vue'
import { RouterLink, type RouteLocationRaw } from 'vue-router'

const props = defineProps<{
  label: string
  value: string
  /** This week minus the week before. Zero or missing shows no line. */
  delta?: number
  deltaText?: string
  hint?: string
  tone?: 'good' | 'warn'
  to?: RouteLocationRaw
}>()

const moved = computed(() => (props.delta ? (props.delta > 0 ? 'up' : 'down') : null))
</script>

<template>
  <component
    :is="to ? RouterLink : 'div'"
    :to="to"
    class="block h-full rounded-2xl border border-slate-200 bg-white p-4 space-y-1"
    :class="to ? 'hover:border-brand-500 hover:shadow-sm transition' : ''"
  >
    <span class="block text-sm text-slate-600">{{ label }}</span>
    <span
      class="block text-3xl font-semibold tabular-nums break-words"
      :class="tone === 'good' ? 'text-emerald-800' : tone === 'warn' ? 'text-red-800' : 'text-slate-900'"
      >{{ value }}</span
    >
    <span v-if="moved && deltaText" class="block text-sm font-medium" :class="moved === 'up' ? 'text-emerald-800' : 'text-red-800'">
      <span aria-hidden="true">{{ moved === 'up' ? '▲' : '▼' }}</span> {{ deltaText }}
    </span>
    <span v-if="hint" class="block text-sm text-slate-600">{{ hint }}</span>
    <slot />
  </component>
</template>
