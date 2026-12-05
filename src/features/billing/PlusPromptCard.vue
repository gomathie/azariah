<script setup lang="ts">
/** The one quiet mention of Azaria Plus on Home. Shown only when plusPrompt() says so. */
import { computed, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { useBillingStore } from '@/stores/billing'
import { useBusinessStore } from '@/stores/business'
import { dismiss, plusPrompt, readDismissed } from './plusPrompt'

const props = defineProps<{ entryCount: number }>()
const { t } = useI18n()
const billing = useBillingStore()
const business = useBusinessStore()
const dismissedAt = ref<number | null>(null)

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    dismissedAt.value = readDismissed(id)
    // An extra on Home: if the Plus state cannot be read, nothing is shown.
    if (billing.businessId !== id) await billing.load(id).catch(() => billing.reset())
  },
  { immediate: true },
)

const kind = computed(() =>
  plusPrompt({
    status: billing.businessId === business.current?.id ? billing.status : null,
    entryCount: props.entryCount,
    dismissedAt: dismissedAt.value,
    now: Date.now(),
  }),
)

function notNow() {
  const id = business.current?.id
  if (!id) return
  dismiss(id)
  dismissedAt.value = Date.now()
}
</script>

<template>
  <aside v-if="kind !== 'none'" data-testid="plus-prompt" class="rounded-2xl border border-amber-300 bg-amber-50 p-4 space-y-3">
    <div>
      <h2 class="font-semibold text-slate-900">{{ t(`plus.prompt.${kind}.title`) }}</h2>
      <p class="text-sm text-slate-700">{{ t(`plus.prompt.${kind}.body`) }}</p>
    </div>
    <div class="flex flex-wrap gap-2">
      <RouterLink :to="{ name: 'plus' }" class="min-h-12 px-4 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold inline-flex items-center">
        {{ t(`plus.prompt.${kind}.action`) }}
      </RouterLink>
      <button type="button" class="min-h-12 px-4 rounded-xl font-medium text-slate-700 hover:bg-amber-100" @click="notNow">
        {{ t('plus.prompt.notNow') }}
      </button>
    </div>
  </aside>
</template>
