<script setup lang="ts">
/**
 * One choice from a short list, as large tiles with a picture above the words, for a person
 * who goes by the picture first. Underneath they are ordinary radio buttons.
 */
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'

defineProps<{
  modelValue: string
  legend: string
  name: string
  options: { value: string; label: string; icon: IconName }[]
}>()
defineEmits<{ 'update:modelValue': [value: string] }>()
</script>

<template>
  <fieldset>
    <legend class="text-base font-semibold text-slate-900 mb-2">{{ legend }}</legend>
    <div class="grid grid-cols-3 gap-2">
      <label
        v-for="option in options"
        :key="option.value"
        class="relative cursor-pointer rounded-2xl border-2 px-2 py-3 min-h-24 flex flex-col items-center justify-center gap-1 text-center has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-2 has-[:focus-visible]:outline-brand-600"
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
        <AppIcon :name="option.icon" class="size-9" />
        <span class="font-semibold leading-tight break-words">{{ option.label }}</span>
      </label>
    </div>
  </fieldset>
</template>
