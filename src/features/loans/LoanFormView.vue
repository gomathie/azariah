<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { recordLoan } from '@/features/loans/api'
import { RpcError } from '@/lib/supabase/rpc'
import { localInput } from '@/features/daybook/changeEntry'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'

/** Record money the shop borrowed. It goes into an account, or was received before Azaria. */
const EARLIER = 'earlier'
const { t } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const lender = ref('')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const note = ref('')
/** The day this happened; today unless another is picked. */
const when = ref(localInput(new Date()))
const error = ref<string | null>(null)
const lenderError = ref<string | null>(null)
const loading = ref(false)
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const accountOptions = computed(() => [
  ...catalog.accounts.map((a) => ({ value: a.id, label: a.name })),
  { value: EARLIER, label: t('loans.receivedEarlier') },
])

/** Settles when the shop's accounts have arrived, or could not be fetched. */
let accountsReady: Promise<void> = Promise.resolve()

watch(
  () => business.current?.id,
  (id) => {
    if (id) accountsReady = catalog.load(id).catch(() => undefined)
  },
  { immediate: true },
)
watch(
  () => catalog.accounts,
  (accounts) => {
    if (!accountId.value && accounts[0]) accountId.value = accounts[0].id
  },
  { immediate: true },
)

async function submit() {
  error.value = null
  lenderError.value = null
  const current = business.current
  if (!current || loading.value) return
  if (!lender.value.trim()) {
    lenderError.value = t('errors.required')
    return
  }
  if (amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  // A person on a slow phone can tap Save before the shop's accounts have arrived. Save waits for them instead
  // of answering "This field is required" with no field marked.
  loading.value = true
  if (!accountId.value) await accountsReady
  if (!accountId.value && catalog.accounts[0]) accountId.value = catalog.accounts[0].id
  if (!accountId.value) {
    loading.value = false
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  try {
    await recordLoan({
      businessId: current.id,
      amountMinor: amount.value,
      accountId: accountId.value === EARLIER ? null : accountId.value,
      lenderName: lender.value.trim(),
      note: note.value.trim() || null,
      occurredAt: new Date(when.value).toISOString(),
    })
    await router.replace({ name: 'loans', query: { saved: 'loan' } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <PageHeader :title="t('loans.add')" back />
  <form class="p-4 md:p-6 space-y-4 max-w-lg mx-auto" novalidate @submit.prevent="submit">
    <AppAlert kind="info">{{ t('loans.hint') }}</AppAlert>
    <AppInput v-model="lender" :label="t('loans.lender')" :hint="t('loans.lenderHint')" :error="lenderError" required :maxlength="120" />
    <MoneyInput v-model="amount" :label="t('loans.amount')" :currency="currency" :minor-unit="minorUnit" />
    <AppSelect
      v-model="accountId"
      :label="t('loans.account')"
      :options="accountOptions"
      :hint="accountId === EARLIER ? t('loans.receivedEarlierHint') : ''"
    />
    <AppInput v-model="note" :label="t('loans.note')" :maxlength="240" />
    <EntryDate v-model="when" />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppButton type="submit" block :loading="loading">{{ t('app.save') }}</AppButton>
  </form>
</template>
