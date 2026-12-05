<script setup lang="ts">
/** A small line of figures over time. Drawn here in SVG so the console loads no chart library. */
import { computed } from 'vue'

const props = defineProps<{ values: number[]; label: string }>()

const W = 120
const H = 32
const PAD = 2

const points = computed(() => {
  const v = props.values
  if (v.length === 0) return ''
  const max = Math.max(...v)
  const step = v.length > 1 ? (W - PAD * 2) / (v.length - 1) : 0
  return v
    .map((value, i) => {
      // Every value zero: a flat line along the bottom, not a line through the middle.
      const y = max > 0 ? H - PAD - (value / max) * (H - PAD * 2) : H - PAD
      return `${(PAD + i * step).toFixed(1)},${y.toFixed(1)}`
    })
    .join(' ')
})
</script>

<template>
  <svg :viewBox="`0 0 ${W} ${H}`" role="img" :aria-label="label" preserveAspectRatio="none" class="w-full h-8 text-brand-600">
    <polyline :points="points" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke" />
  </svg>
</template>
