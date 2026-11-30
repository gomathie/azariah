<script setup lang="ts">
/**
 * One choice from a short list, shown as big buttons that are easy to tap with a thumb.
 * Underneath they are ordinary radio buttons, so screen readers and the keyboard work as usual.
 */
defineProps<{
  modelValue: string
  legend: string
  name: string
  options: { value: string; label: string; hint?: string }[]
}>()
defineEmits<{ 'update:modelValue': [value: string] }>()
</script>

<template>
  <fieldset class="space-y-2">
    <legend class="text-sm font-medium text-slate-700 mb-2">{{ legend }}</legend>
    <div class="flex flex-wrap gap-2">
      <label
        v-for="option in options"
        :key="option.value"
        class="relative cursor-pointer rounded-xl border px-4 py-2 min-h-12 flex flex-col justify-center has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-2 has-[:focus-visible]:outline-brand-600"
        :class="
          modelValue === option.value
            ? 'border-brand-700 bg-brand-700 text-white'
            : 'border-slate-300 bg-white text-slate-900 hover:border-slate-400'
        "
      >
        <input
          type="radio"
          class="absolute inset-0 opacity-0 cursor-pointer"
          :name="name"
          :value="option.value"
          :checked="modelValue === option.value"
          @change="$emit('update:modelValue', option.value)"
        />
        <span class="font-semibold">{{ option.label }}</span>
        <span v-if="option.hint" class="text-xs" :class="modelValue === option.value ? 'text-brand-100' : 'text-slate-600'">
          {{ option.hint }}
        </span>
      </label>
    </div>
  </fieldset>
</template>
