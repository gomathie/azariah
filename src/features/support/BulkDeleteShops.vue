<script setup lang="ts">
/**
 * Delete several shops at once, for a superadmin. Instead of typing every name, the admin types how many shops
 * they chose and says why; the database deletes each one the same way as a single delete and audits each.
 * One open form keeps one operation id, so a second tap or a retry deletes nothing twice.
 */
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { deleteShops } from '@/features/support/api'
import { errorKey } from '@/utils/errorMessage'

const props = defineProps<{ ids: string[] }>()
const emit = defineEmits<{ deleted: [ids: string[]]; cancel: [] }>()
const { t } = useI18n()

const typed = ref('')
const reason = ref('')
const busy = ref(false)
const error = ref<string | null>(null)
// One id for this open form: the same batch sent twice deletes once.
const operationId = crypto.randomUUID()
const n = computed(() => props.ids.length)
const matches = computed(() => typed.value.trim() === String(n.value))

async function submit() {
  if (busy.value) return
  if (!matches.value || reason.value.trim().length < 3) {
    error.value = t('support.bulk.fillBoth')
    return
  }
  busy.value = true
  error.value = null
  try {
    await deleteShops(props.ids, n.value, reason.value.trim(), operationId)
    emit('deleted', [...props.ids])
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <form class="rounded-xl border border-red-200 bg-red-50 p-3 space-y-3" data-testid="bulk-delete-form" @submit.prevent="submit">
    <p class="text-sm text-slate-900">{{ t('support.bulk.warning', { n }, n) }}</p>
    <AppInput v-model="typed" :label="t('support.bulk.typeCount', { n })" inputmode="numeric" autocomplete="off" :maxlength="3" required />
    <AppInput v-model="reason" :label="t('support.deleteShop.reason')" :maxlength="240" required />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <div class="flex flex-wrap gap-2">
      <AppButton type="submit" variant="danger" :loading="busy" :disabled="!matches || busy">{{ t('support.bulk.confirm', { n }, n) }}</AppButton>
      <AppButton type="button" variant="ghost" :disabled="busy" @click="emit('cancel')">{{ t('app.cancel') }}</AppButton>
    </div>
  </form>
</template>
