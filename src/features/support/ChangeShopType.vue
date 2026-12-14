<script setup lang="ts">
/**
 * Correct a shop's kind, for an admin with the right to change shops. The lists and entries already
 * saved stay as they are. One open form keeps one operation id, so a second tap saves once.
 */
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import { setShopType, type DirectoryShopRow } from '@/features/support/api'
import { errorKey } from '@/utils/errorMessage'

const KINDS = ['retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other'] as const

const props = defineProps<{ shop: DirectoryShopRow }>()
const emit = defineEmits<{ changed: [shop: DirectoryShopRow] }>()
const { t } = useI18n()

const open = ref(false)
const kind = ref(props.shop.business_type)
const reason = ref('')
const busy = ref(false)
const error = ref<string | null>(null)
const operationId = ref(crypto.randomUUID())
const options = computed(() => KINDS.map((value) => ({ value, label: t(`onboarding.types.${value}`) })))
const changed = computed(() => kind.value !== props.shop.business_type)

function start() {
  kind.value = props.shop.business_type
  reason.value = ''
  error.value = null
  operationId.value = crypto.randomUUID()
  open.value = true
}

function close() {
  if (busy.value) return
  open.value = false
  error.value = null
}

async function submit() {
  if (busy.value) return
  if (!changed.value || reason.value.trim().length < 3) {
    error.value = t('support.changeKind.fillBoth')
    return
  }
  busy.value = true
  error.value = null
  try {
    const next = await setShopType(props.shop.id, kind.value, reason.value.trim(), operationId.value)
    emit('changed', { ...props.shop, business_type: next.business_type })
    open.value = false
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="border-t border-slate-200 pt-4" data-testid="shop-kind">
    <button v-if="!open" type="button" class="text-sm text-brand-800 underline min-h-11" data-testid="shop-kind-change" @click="start">
      {{ t('support.changeKind.action') }}
    </button>
    <form v-else class="space-y-3" data-testid="shop-kind-form" @submit.prevent="submit">
      <AppSelect v-model="kind" :label="t('support.changeKind.kind')" :options="options" required />
      <p class="text-sm text-slate-600">{{ t('support.changeKind.hint') }}</p>
      <AppInput v-model="reason" :label="t('support.reason')" :maxlength="240" required />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <div class="flex flex-wrap gap-2">
        <AppButton type="submit" :loading="busy" :disabled="!changed || busy">{{ t('support.changeKind.save') }}</AppButton>
        <AppButton type="button" variant="ghost" :disabled="busy" @click="close">{{ t('app.cancel') }}</AppButton>
      </div>
    </form>
  </div>
</template>
