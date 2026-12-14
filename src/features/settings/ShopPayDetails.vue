<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { getPayDetails, setPayDetails, type PayDetails } from '@/features/settings/api'
import { EMPTY_PAY_DETAILS, payDetailsProblem, tidyPayDetails } from '@/features/settings/payDetails'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'

// How customers pay you: bank and Mobile Money, printed on invoices. Shown to the owner and manager only.
const { t } = useI18n()
const business = useBusinessStore()

const form = reactive<Record<keyof PayDetails, string>>({
  bank_name: '',
  account_name: '',
  account_number: '',
  bank_branch: '',
  momo_number: '',
  momo_name: '',
})
const savedDetails = ref<PayDetails>({ ...EMPTY_PAY_DETAILS })
const loaded = ref(false)
const saving = ref(false)
const saved = ref(false)
const error = ref<string | null>(null)

function fill(d: PayDetails) {
  savedDetails.value = d
  for (const key of Object.keys(form) as (keyof PayDetails)[]) form[key] = d[key] ?? ''
}

const changed = computed(() => JSON.stringify(tidyPayDetails(form)) !== JSON.stringify(savedDetails.value))

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    loaded.value = false
    error.value = null
    saved.value = false
    try {
      fill(await getPayDetails(id))
      loaded.value = true
    } catch {
      // The rest of Shop details still works; this section just stays hidden.
    }
  },
  { immediate: true },
)

async function save() {
  const id = business.current?.id
  if (!id || saving.value) return
  error.value = null
  saved.value = false
  const details = tidyPayDetails(form)
  const problem = payDetailsProblem(details)
  if (problem) {
    error.value = t(problem)
    return
  }
  saving.value = true
  try {
    fill(await setPayDetails(id, details))
    saved.value = true
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <form v-if="loaded" class="space-y-4 md:max-w-[40rem]" novalidate data-testid="pay-details" @submit.prevent="save">
    <div class="space-y-1">
      <h2 class="text-lg font-semibold text-slate-900">{{ t('payDetails.title') }}</h2>
      <p class="text-sm text-slate-600">{{ t('payDetails.intro') }}</p>
    </div>

    <fieldset class="space-y-3">
      <legend class="font-medium text-slate-900 mb-2">{{ t('payDetails.bank') }}</legend>
      <AppInput v-model="form.bank_name" :label="t('payDetails.bankName')" :maxlength="60" data-testid="pay-bank-name" />
      <AppInput v-model="form.account_name" :label="t('payDetails.accountName')" :maxlength="80" data-testid="pay-account-name" />
      <AppInput
        v-model="form.account_number"
        :label="t('payDetails.accountNumber')"
        :maxlength="34"
        autocomplete="off"
        data-testid="pay-account-number"
      />
      <AppInput v-model="form.bank_branch" :label="t('payDetails.branch')" :maxlength="60" data-testid="pay-branch" />
    </fieldset>

    <fieldset class="space-y-3">
      <legend class="font-medium text-slate-900 mb-2">{{ t('payDetails.momo') }}</legend>
      <AppInput
        v-model="form.momo_number"
        :label="t('payDetails.momoNumber')"
        type="tel"
        inputmode="tel"
        :maxlength="32"
        data-testid="pay-momo-number"
      />
      <AppInput v-model="form.momo_name" :label="t('payDetails.momoName')" :maxlength="80" data-testid="pay-momo-name" />
    </fieldset>

    <AppAlert v-if="saved" kind="success">{{ t('payDetails.saved') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppButton type="submit" :loading="saving" :disabled="!changed" data-testid="pay-save">{{ t('payDetails.save') }}</AppButton>
  </form>
</template>
