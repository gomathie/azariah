<script setup lang="ts">
/**
 * "What did you sell?", right after the amount and before Add items (owner, 2026-12-19; ADR-018 amended). Optional.
 * Up to eight words to tap: what this shop sold recently, then its stock. A tap fills the words only; the item
 * lines below are where a price and a count are given. Used on the full form and in easy mode.
 */
import { ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppInput from '@/components/ui/AppInput.vue'
import { saleSuggestions } from '@/features/sales/api'

const props = defineProps<{ businessId: string | null | undefined }>()
const words = defineModel<string>({ default: '' })
const { t } = useI18n()
const suggestions = ref<string[]>([])

watch(
  () => props.businessId,
  async (id) => {
    suggestions.value = []
    if (!id) return
    try {
      const found = await saleSuggestions(id)
      if (props.businessId === id) suggestions.value = found
    } catch {
      // Offline, or the database does not have it yet: the box still works without suggestions.
    }
  },
  { immediate: true },
)
</script>

<template>
  <div class="space-y-2" data-testid="sold-what">
    <AppInput v-model="words" :label="t('sale.description')" :hint="t('app.optional')" />
    <div v-if="suggestions.length > 0" class="flex flex-wrap gap-2" role="group" :aria-label="t('sale.suggestions')">
      <button
        v-for="item in suggestions"
        :key="item"
        type="button"
        class="min-h-11 max-w-full rounded-full border px-4 text-sm break-words"
        :class="words === item ? 'border-brand-700 bg-brand-50 text-brand-900' : 'border-slate-300 bg-white text-slate-900'"
        :aria-pressed="words === item"
        data-testid="sale-suggestion"
        @click="words = words === item ? '' : item"
      >
        {{ item }}
      </button>
    </div>
  </div>
</template>
