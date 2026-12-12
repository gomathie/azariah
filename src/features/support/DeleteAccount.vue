<script setup lang="ts">
/**
 * Delete one account, for a superadmin. The admin types the account's email again and says why; the database
 * checks both, refuses an account that owns a shop or has anything in a shop's books, and audits the deletion.
 */
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { deleteAccount, type Account } from '@/features/support/api'
import { errorKey } from '@/utils/errorMessage'

const props = defineProps<{ account: Account }>()
const emit = defineEmits<{ deleted: [id: string] }>()
const { t } = useI18n()

const open = ref(false)
const typed = ref('')
const reason = ref('')
const busy = ref(false)
const error = ref<string | null>(null)
const operationId = ref(crypto.randomUUID())
const matches = computed(() => !!props.account.email && typed.value.trim().toLowerCase() === props.account.email.toLowerCase())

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
    error.value = t('support.deleteAccount.fillBoth')
    return
  }
  busy.value = true
  error.value = null
  try {
    await deleteAccount(props.account.id, typed.value.trim(), reason.value.trim(), operationId.value)
    emit('deleted', props.account.id)
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div v-if="account.email">
    <button v-if="!open" type="button" class="text-sm underline text-red-800 min-h-11" data-testid="account-delete" @click="start">
      {{ t('support.deleteAccount.action') }}
    </button>
    <form v-else class="mt-2 rounded-xl border border-red-200 bg-red-50 p-3 space-y-3 text-left" data-testid="account-delete-form" @submit.prevent="submit">
      <p class="text-sm text-slate-900">{{ t('support.deleteAccount.warning') }}</p>
      <AppInput v-model="typed" :label="t('support.deleteAccount.typeEmail', { email: account.email })" autocomplete="off" inputmode="email" :maxlength="320" required />
      <AppInput v-model="reason" :label="t('support.deleteAccount.reason')" :maxlength="240" required />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <div class="flex flex-wrap gap-2">
        <AppButton type="submit" variant="danger" :loading="busy" :disabled="!matches || busy">{{ t('support.deleteAccount.confirm') }}</AppButton>
        <AppButton type="button" variant="ghost" :disabled="busy" @click="close">{{ t('app.cancel') }}</AppButton>
      </div>
    </form>
  </div>
</template>
