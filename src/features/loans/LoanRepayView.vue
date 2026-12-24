<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { getLoan, recordLoanRepayment, type LoanDetail } from '@/features/loans/api'
import { splitPayment } from '@/features/loans/loanMath'
import { RpcError } from '@/lib/supabase/rpc'
import { localInput } from '@/features/daybook/changeEntry'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { formatMoney } from '@/utils/money'

/** Record money paid back on a loan. The interest part is saved as spending; the rest comes off the loan. */
const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const loan = ref<LoanDetail | null>(null)
const amount = ref<bigint | null>(null)
const interest = ref<bigint | null>(null)
const accountId = ref('')
const note = ref('')
/** The day this happened; today unless another is picked. */
const when = ref(localInput(new Date()))
const error = ref<string | null>(null)
const loading = ref(false)

const loanId = computed(() => String(route.params.loanId ?? ''))
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const accountOptions = computed(() => catalog.accounts.map((a) => ({ value: a.id, label: a.name })))
const money = (minor: bigint | number) => formatMoney(BigInt(minor), currency.value, locale.value)
const outstanding = computed(() => BigInt(loan.value?.outstanding_minor ?? 0))
const split = computed(() => splitPayment(amount.value, interest.value, outstanding.value))
const splitError = computed(() =>
  split.value.error === 'interest'
    ? t('loans.interestTooMuch')
    : split.value.error === 'tooMuch'
      ? t('loans.tooMuch', { amount: money(outstanding.value) })
      : null,
)

/** Settles when the shop's accounts have arrived, or could not be fetched. */
let accountsReady: Promise<void> = Promise.resolve()

watch(
  [() => business.current?.id, loanId],
  async ([id]) => {
    if (!id || !loanId.value) return
    accountsReady = catalog.load(id).catch(() => undefined)
    try {
      loan.value = await getLoan(id, loanId.value)
    } catch (e) {
      error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
    }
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
  const current = business.current
  if (!current || !loan.value || loading.value) return
  if (amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  if (splitError.value) {
    error.value = splitError.value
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
    await recordLoanRepayment({
      businessId: current.id,
      loanId: loan.value.id,
      amountMinor: amount.value,
      interestMinor: split.value.interest,
      accountId: accountId.value,
      note: note.value.trim() || null,
      occurredAt: new Date(when.value).toISOString(),
    })
    await router.replace({ name: 'loan', params: { loanId: loan.value.id }, query: { saved: 'payment' } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <PageHeader :title="t('loans.payBack')" back />
  <form class="p-4 md:p-6 space-y-4 max-w-lg mx-auto" novalidate @submit.prevent="submit">
    <p v-if="loan" class="rounded-xl bg-white border border-slate-200 px-4 py-3">
      <span class="block text-sm text-slate-600">{{ t('loans.owedTo', { name: loan.lender_name }) }}</span>
      <span class="block text-xl font-semibold tabular-nums text-slate-900">{{ money(outstanding) }}</span>
    </p>
    <MoneyInput v-model="amount" :label="t('loans.paidAmount')" :currency="currency" :minor-unit="minorUnit" />
    <MoneyInput
      v-model="interest"
      :label="t('loans.interest')"
      :hint="t('loans.interestHint')"
      :currency="currency"
      :minor-unit="minorUnit"
    />
    <AppSelect v-model="accountId" :label="t('loans.paidFrom')" :options="accountOptions" />
    <AppInput v-model="note" :label="t('loans.note')" :maxlength="240" />
    <EntryDate v-model="when" />

    <div v-if="amount !== null && amount > 0n && !splitError" class="rounded-xl bg-slate-100 px-4 py-3 text-slate-800 space-y-1" data-testid="loan-split">
      <p>{{ t('loans.splitLoan', { amount: money(split.reduces) }) }}</p>
      <p v-if="split.interest > 0n">{{ t('loans.splitInterest', { amount: money(split.interest) }) }}</p>
    </div>
    <AppAlert v-if="splitError && !error" kind="warning">{{ splitError }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppButton type="submit" block :loading="loading" :disabled="!loan">{{ t('app.save') }}</AppButton>
  </form>
</template>
