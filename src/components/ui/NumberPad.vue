<script setup lang="ts">
/**
 * A number pad drawn on the screen, so an amount can be entered without the phone's keyboard
 * covering half the page. It edits a string of digits with at most one decimal point.
 */
import { useI18n } from 'vue-i18n'
import AppIcon from '@/components/ui/AppIcon.vue'
import { padPress } from '@/components/ui/numberPad'

const props = defineProps<{ modelValue: string; minorUnit: number }>()
const emit = defineEmits<{ 'update:modelValue': [value: string] }>()
const { t } = useI18n()

const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'back'] as const
const press = (key: string) => emit('update:modelValue', padPress(props.modelValue, key, props.minorUnit))
</script>

<template>
  <div class="grid grid-cols-3 gap-2" role="group" :aria-label="t('easy.pad')">
    <button
      v-for="key in keys"
      :key="key"
      type="button"
      class="min-h-14 rounded-2xl border border-slate-300 bg-white text-2xl font-semibold text-slate-900 active:bg-slate-100 disabled:opacity-40 flex items-center justify-center"
      :disabled="key === '.' && minorUnit === 0"
      :aria-label="key === 'back' ? t('easy.padBack') : key === '.' ? t('easy.padPoint') : key"
      @click="press(key)"
    >
      <AppIcon v-if="key === 'back'" name="backspace" class="size-7" />
      <template v-else>{{ key }}</template>
    </button>
  </div>
</template>
