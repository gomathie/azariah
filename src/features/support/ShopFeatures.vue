<script setup lang="ts">
/**
 * Early features for one shop (ADR-015): one switch each, saved on a tap and audited. Shown to an admin who
 * holds the Plus right. A feature that is off is invisible to the shop.
 */
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import { EARLY_FEATURES, type EarlyFeature } from '@/features/tools/api'
import { callRpc } from '@/lib/supabase/rpc'
import { errorKey } from '@/utils/errorMessage'

const props = defineProps<{ businessId: string }>()
const { t } = useI18n()
const on = ref<string[] | null>(null)
const busy = ref<EarlyFeature | null>(null)
const error = ref<string | null>(null)

onMounted(async () => {
  try {
    on.value = (await callRpc<{ on: string[] }>('rpc_admin_business_features', { p_business_id: props.businessId })).on ?? []
  } catch (e) {
    error.value = t(errorKey(e))
  }
})

async function toggle(feature: EarlyFeature, next: boolean) {
  if (busy.value) return
  busy.value = feature
  error.value = null
  try {
    await callRpc('rpc_admin_set_business_feature', { p_business_id: props.businessId, p_feature: feature, p_on: next })
    on.value = next ? [...(on.value ?? []), feature] : (on.value ?? []).filter((f) => f !== feature)
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    busy.value = null
  }
}
</script>

<template>
  <div class="rounded-xl bg-slate-50 px-3 py-3 space-y-2" data-testid="shop-features">
    <h3 class="font-semibold text-slate-900">{{ t('support.features.title') }}</h3>
    <p class="text-sm text-slate-600">{{ t('support.features.hint') }}</p>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <ul v-if="on" class="divide-y divide-slate-200">
      <li v-for="feature in EARLY_FEATURES.filter((f) => f !== 'branding')" :key="feature" class="py-2 flex items-center justify-between gap-3">
        <span class="min-w-0 text-slate-900">{{ t(`tools.names.${feature}`) }}</span>
        <AppSwitch
          :model-value="on.includes(feature)"
          :label="t(`tools.names.${feature}`)"
          :state-text="on.includes(feature) ? t('payMethods.on') : t('payMethods.off')"
          :disabled="busy === feature"
          :data-testid="`feature-${feature}`"
          @toggle="toggle(feature, $event)"
        />
      </li>
    </ul>
  </div>
</template>
