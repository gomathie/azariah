<script setup lang="ts">
/** "Charges" on a payment, a move or spending. Optional; saved as its own spending entry. */
import { useI18n } from 'vue-i18n'
import MoneyInput from '@/components/ui/MoneyInput.vue'

const model = defineModel<bigint | null>({ required: true })
defineProps<{ currency: string; minorUnit: number }>()
const { t } = useI18n()
</script>

<template>
  <div data-testid="charge-field">
    <MoneyInput v-model="model" :label="t('charges.label')" :hint="t('charges.hint')" :currency="currency" :minor-unit="minorUnit" />
  </div>
</template>
