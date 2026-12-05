<script setup lang="ts">
/**
 * What a person sees the moment a sale is saved: a large tick, the amount, and one Undo button.
 * With Azaria Plus the amount is also said aloud. The tick and Undo are for everyone.
 */
import { computed, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import { usePlus } from '@/features/easy/plus'
import { undoSaved, type UndoTarget } from '@/features/sales/undo'
import { errorKey } from '@/utils/errorMessage'
import { formatMoney } from '@/utils/money'
import { moneyForSpeech } from '@/utils/moneySpeech'
import { speak, speechState } from '@/utils/speak'

const props = defineProps<{
  businessId: string
  amountMinor: bigint
  currency: string
  minorUnit: number
  /** Saved on this phone, waiting for a connection. */
  offline: boolean
  target: UndoTarget
  /** Owner or manager: the people who may take an entry back. */
  mayUndo: boolean
}>()
defineEmits<{ again: []; done: [] }>()

const { t, locale } = useI18n()
const { hasPlus } = usePlus()
const undone = ref(false)
const undoing = ref(false)
const error = ref<string | null>(null)

const spoken = computed(() =>
  t(undone.value ? 'easy.undoneSpoken' : 'easy.savedSpoken', {
    amount: moneyForSpeech(props.amountMinor, props.currency, props.minorUnit, locale.value),
  }),
)

function say() {
  if (hasPlus.value && speechState(locale.value) === 'ready') speak(spoken.value, locale.value)
}

async function undo() {
  if (undoing.value) return
  undoing.value = true
  error.value = null
  try {
    await undoSaved(props.businessId, props.target, t('easy.undoReason'))
    undone.value = true
    say()
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    undoing.value = false
  }
}

// The tap on Save is the gesture a browser asks for before it will speak.
onMounted(say)
</script>

<template>
  <section
    class="fixed inset-0 z-30 bg-white flex flex-col items-center justify-center gap-5 p-6 text-center"
    role="dialog"
    aria-modal="true"
    aria-labelledby="saved-title"
    data-testid="saved-sheet"
  >
    <span
      class="size-28 rounded-full flex items-center justify-center"
      :class="undone ? 'bg-slate-200 text-slate-700' : 'bg-emerald-100 text-emerald-800'"
    >
      <AppIcon :name="undone ? 'undo' : 'check'" class="size-16" />
    </span>
    <div class="space-y-1">
      <h1 id="saved-title" class="text-2xl font-semibold text-slate-900">
        {{ undone ? t('easy.undone') : offline ? t('easy.savedOnPhone') : t('sale.saved') }}
      </h1>
      <p class="flex items-center justify-center gap-1">
        <span class="text-4xl font-semibold tabular-nums break-all" :class="undone ? 'text-slate-500 line-through' : 'text-slate-900'" data-testid="saved-amount">
          {{ formatMoney(amountMinor, currency, locale) }}
        </span>
        <ListenButton :text="spoken" />
      </p>
      <p v-if="undone" class="text-slate-700">{{ t('easy.undoneNote') }}</p>
      <p v-else-if="offline" class="text-slate-700">{{ t('sync.savedOnDevice') }}</p>
    </div>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <div class="w-full max-w-sm space-y-3">
      <AppButton type="button" block size="lg" @click="$emit('again')">{{ t('easy.another') }}</AppButton>
      <AppButton type="button" block size="lg" variant="secondary" @click="$emit('done')">{{ t('easy.done') }}</AppButton>
      <button
        v-if="mayUndo && !undone"
        type="button"
        class="w-full min-h-14 rounded-xl border-2 border-red-700 text-red-800 font-semibold inline-flex items-center justify-center gap-2 disabled:opacity-60"
        :disabled="undoing"
        data-testid="undo"
        @click="undo"
      >
        <AppIcon name="undo" class="size-6" />
        {{ t('easy.undo') }}
      </button>
    </div>
  </section>
</template>
