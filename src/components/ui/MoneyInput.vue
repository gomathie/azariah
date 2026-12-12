<script setup lang="ts">
import { getCurrentInstance, ref, useId, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { parseMoney } from '@/utils/money'

const props = withDefaults(
  defineProps<{
    label: string
    currency: string
    minorUnit: number
    hint?: string
  }>(),
  { hint: '' },
)

const model = defineModel<bigint | null>({ default: null })
const instance = getCurrentInstance()
const { t } = useI18n()
const id = useId()
const text = ref('')
const invalid = ref(false)

function displayFromMinor(value: bigint | null): string {
  if (value === null) return ''
  const unit = props.minorUnit
  const negative = value < 0n
  const abs = negative ? -value : value
  const padded = abs.toString().padStart(unit + 1, '0')
  const whole = unit > 0 ? padded.slice(0, padded.length - unit) || '0' : padded
  const frac = unit > 0 ? padded.slice(padded.length - unit) : ''
  const body = unit > 0 ? `${whole}.${frac}` : whole
  return negative ? `-${body}` : body
}

function onInput(event: Event) {
  text.value = (event.target as HTMLInputElement).value
  if (text.value.trim() === '') {
    invalid.value = false
    model.value = null
    return
  }
  const parsed = parseMoney(text.value, props.minorUnit)
  invalid.value = parsed === null
  // defineModel does not emit when the value stays null. An invalid amount
  // must still publish null so the form does not keep a previous number.
  const unchanged = model.value === parsed
  model.value = parsed
  if (unchanged) instance?.emit('update:modelValue', parsed)
}

// Scan a paper sets the amount after reading. The field must show that figure
// unless the person is already typing (rewriting mid-type would eat "12.").
watch(
  model,
  (value) => {
    const focused = typeof document !== 'undefined' && document.activeElement?.id === id
    if (focused) return
    if (parseMoney(text.value, props.minorUnit) === value) return
    text.value = displayFromMinor(value)
    invalid.value = false
  },
  { immediate: true },
)
</script>

<template>
  <div class="space-y-1">
    <label :for="id" class="block text-sm font-medium text-slate-700">{{ label }}</label>
    <input
      :id="id"
      :value="text"
      type="text"
      inputmode="decimal"
      autocomplete="off"
      :aria-invalid="invalid || undefined"
      :aria-describedby="invalid ? `${id}-error` : hint ? `${id}-hint` : undefined"
      class="block w-full min-h-12 rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 focus:border-brand-600 focus:ring-2 focus:ring-brand-200"
      :class="invalid ? 'border-red-500' : ''"
      @input="onInput"
    />
    <p v-if="invalid" :id="`${id}-error`" class="text-sm text-red-700" role="alert">{{ t('errors.invalid_amount') }}</p>
    <p v-else-if="hint" :id="`${id}-hint`" class="text-sm text-slate-500">{{ hint }}</p>
    <span class="sr-only">{{ currency }}</span>
  </div>
</template>
