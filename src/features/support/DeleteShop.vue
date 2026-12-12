<script setup lang="ts">
/**
 * Delete one shop, for a superadmin. The admin types the shop name again and says why; the database
 * checks both, deletes the books, and audits the deletion. The people keep their accounts.
 * One open form keeps one operation id, so a second tap or a retry saves once.
 */
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { deleteShop, type DirectoryShopRow } from '@/features/support/api'
import { errorKey } from '@/utils/errorMessage'

const props = defineProps<{ shop: DirectoryShopRow }>()
const emit = defineEmits<{ deleted: [id: string] }>()
const { t } = useI18n()

const open = ref(false)
const typed = ref('')
const reason = ref('')
const busy = ref(false)
const error = ref<string | null>(null)
const operationId = ref(crypto.randomUUID())
const matches = computed(() => typed.value.trim() === props.shop.name.trim())

function start() {
  open.value = true
  operationId.value = crypto.randomUUID()
}

function close() {
  if (busy.value) return
  open.value = false
  typed.value = ''
  reason.value = ''
  error.value = null
}

async function submit() {
  if (busy.value) return
  if (!matches.value || reason.value.trim().length < 3) {
    error.value = t('support.deleteShop.fillBoth')
    return
  }
  busy.value = true
  error.value = null
  try {
    await deleteShop(props.shop.id, typed.value.trim(), reason.value.trim(), operationId.value)
    emit('deleted', props.shop.id)
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="border-t border-slate-200 pt-4">
    <button v-if="!open" type="button" class="text-sm underline text-red-800 min-h-11" data-testid="shop-delete" @click="start">
      {{ t('support.deleteShop.action') }}
    </button>
    <form v-else class="rounded-xl border border-red-200 bg-red-50 p-3 space-y-3 text-left" data-testid="shop-delete-form" @submit.prevent="submit">
      <p class="text-sm text-slate-900">{{ t('support.deleteShop.warning') }}</p>
      <AppInput v-model="typed" :label="t('support.deleteShop.typeName', { name: shop.name })" autocomplete="off" :maxlength="120" required />
      <AppInput v-model="reason" :label="t('support.deleteShop.reason')" :maxlength="240" required />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <div class="flex flex-wrap gap-2">
        <AppButton type="submit" variant="danger" :loading="busy" :disabled="!matches || busy">{{ t('support.deleteShop.confirm') }}</AppButton>
        <AppButton type="button" variant="ghost" :disabled="busy" @click="close">{{ t('app.cancel') }}</AppButton>
      </div>
    </form>
  </div>
</template>
