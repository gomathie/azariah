<script setup lang="ts">
import { computed } from 'vue'

const props = withDefaults(
  defineProps<{
    variant?: 'primary' | 'secondary' | 'ghost' | 'danger'
    type?: 'button' | 'submit'
    loading?: boolean
    disabled?: boolean
    block?: boolean
    size?: 'md' | 'lg'
  }>(),
  { variant: 'primary', type: 'button', loading: false, disabled: false, block: false, size: 'md' },
)

const classes = computed(() =>
  ['btn', `btn-${props.variant}`, props.size === 'lg' ? 'btn-lg' : '', props.block ? 'w-full' : ''].filter(Boolean).join(' '),
)
</script>

<template>
  <button :type="type" :class="classes" :disabled="disabled || loading" :aria-busy="loading || undefined">
    <span
      v-if="loading"
      class="inline-block size-4 animate-spin rounded-full border-2 border-current border-t-transparent"
      aria-hidden="true"
    />
    <slot />
  </button>
</template>
