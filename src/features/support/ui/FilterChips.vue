<script setup lang="ts" generic="T extends string">
/** A row of choices where one, or none, is on. Pressing the one that is on turns it off. */
defineProps<{ label: string; options: { value: T; label: string }[] }>()
const model = defineModel<T | null>({ required: true })
</script>

<template>
  <div class="flex flex-wrap items-center gap-2" role="group" :aria-label="label">
    <span class="text-sm text-slate-600">{{ label }}</span>
    <button
      v-for="option in options"
      :key="option.value"
      type="button"
      :aria-pressed="model === option.value"
      class="min-h-10 px-3 rounded-full border text-sm font-medium"
      :class="model === option.value ? 'bg-brand-700 text-white border-brand-700' : 'bg-white text-slate-700 border-slate-300 hover:bg-slate-50'"
      @click="model = model === option.value ? null : option.value"
    >
      {{ option.label }}
    </button>
  </div>
</template>
