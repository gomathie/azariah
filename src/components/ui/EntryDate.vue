<script setup lang="ts">
/**
 * The day an entry happened: Today, Yesterday or another day, always in view so nothing is filed under today by
 * habit. The model is the form's usual "YYYY-MM-DDTHH:mm" (the phone's own time); picking a day keeps the time.
 */
import { computed, ref, useId } from 'vue'
import { useI18n } from 'vue-i18n'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import { addDays, localDate } from '@/utils/dates'

const model = defineModel<string>({ required: true })
defineProps<{ legend?: string }>()
const { t } = useI18n()
const id = useId()

const today = () => localDate()
const day = computed(() => model.value.slice(0, 10))
const askedForOther = ref(false)
const choice = computed(() => {
  if (askedForOther.value) return 'other'
  if (day.value === today()) return 'today'
  return day.value === addDays(today(), -1) ? 'yesterday' : 'other'
})

function setDay(next: string) {
  // An emptied date field keeps the last day: an entry always has one.
  if (next) model.value = `${next}T${model.value.slice(11) || '12:00'}`
}

function choose(value: string) {
  askedForOther.value = value === 'other'
  if (value === 'today') setDay(today())
  if (value === 'yesterday') setDay(addDays(today(), -1))
}
</script>

<template>
  <div class="space-y-2" data-testid="entry-date">
    <ChoiceButtons
      :model-value="choice"
      :legend="legend ?? t('entryDate.legend')"
      :name="`entry-date-${id}`"
      :options="[
        { value: 'today', label: t('app.today') },
        { value: 'yesterday', label: t('app.yesterday') },
        { value: 'other', label: t('entryDate.other') },
      ]"
      @update:model-value="choose"
    />
    <label v-if="choice === 'other'" class="block text-sm font-medium text-slate-700">
      {{ t('entryDate.pick') }}
      <input
        type="date"
        :value="day"
        :max="today()"
        class="mt-1 block w-full min-h-12 rounded-xl border border-slate-300 bg-white px-4 text-base"
        data-testid="entry-date-pick"
        @change="setDay(($event.target as HTMLInputElement).value)"
      />
    </label>
  </div>
</template>
