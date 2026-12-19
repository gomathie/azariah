<script setup lang="ts">
defineProps<{ tone: 'good' | 'warn' | 'bad' | 'quiet' }>()
</script>

<template>
  <span
    class="inline-block text-xs font-medium rounded-full px-2 py-1 whitespace-nowrap"
    :class="{
      'bg-emerald-50 text-emerald-800': tone === 'good',
      'bg-amber-50 text-amber-900': tone === 'warn',
      'bg-red-50 text-red-800': tone === 'bad',
      'bg-slate-100 text-slate-700': tone === 'quiet',
    }"
    ><slot
  /></span>
</template>
