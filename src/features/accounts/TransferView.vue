<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import ChargeField from '@/features/daybook/ChargeField.vue'
import { getCharge, recordWithCharge } from '@/features/daybook/charges'
import AppButton from '@/components/ui/AppButton.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { transferBetweenAccounts } from '@/features/accounts/api'
import { useChangeEntry } from '@/features/daybook/useChangeEntry'
import { localInput } from '@/features/daybook/changeEntry'
import { minorForRpc } from '@/utils/money'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'

const { t } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const amount = ref<bigint | null>(null)
const fromId = ref('')
const toId = ref('')
/** The day this happened; today unless another is picked. */
const when = ref(localInput(new Date()))
/** A fee paid on top; saved as spending with the same step. */
const charge = ref<bigint | null>(null)
const error = ref<string | null>(null)
const loading = ref(false)
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
/** `?change=<entry id>`: fix a saved move in one step. */
const { changeId, ready: changeReady, blocked: changeBlocked, save: saveChange } = useChangeEntry(['transfer'], (entry) => {
  amount.value = BigInt(entry.amount_minor)
  if (entry.from_account_id) fromId.value = entry.from_account_id
  if (entry.to_account_id) toId.value = entry.to_account_id
  when.value = localInput(new Date(entry.occurred_at))
  if (business.current && changeId) void getCharge(business.current.id, changeId).then((found) => (charge.value = found))
})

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
    if (!fromId.value && accounts[0]) fromId.value = accounts[0].id
    if (!toId.value && accounts[1]) toId.value = accounts[1].id
  },
  { immediate: true },
)

async function submit() {
  error.value = null
  const current = business.current
  if (loading.value) return
  if (!current || amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  // A person on a slow phone can tap Save before the shop's accounts have arrived. Save waits for them instead
  // of answering with an error that marks no field.
  loading.value = true
  if (!fromId.value || !toId.value) {
    await accountsReady
    await nextTick()
  }
  if (catalog.accounts.length === 0) {
    loading.value = false
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  if (!fromId.value || !toId.value || fromId.value === toId.value) {
    loading.value = false
    error.value = t('errors.AZ_SAME_ACCOUNT')
    return
  }
  try {
    if (changeId) {
      const fixed = await saveChange(current.id, {
        amount_minor: minorForRpc(amount.value),
        from_account_id: fromId.value,
        to_account_id: toId.value,
        occurred_at: new Date(when.value).toISOString(),
        charge_minor: minorForRpc(charge.value ?? 0n),
      })
      await router.push({ name: 'transaction', params: { transactionId: fixed.transaction_id } })
      return
    }
    if (charge.value !== null && charge.value > 0n) {
      await recordWithCharge(
        current.id,
        'transfer',
        {
          occurred_at: new Date(when.value).toISOString(),
          amount_minor: minorForRpc(amount.value),
          from_account_id: fromId.value,
          to_account_id: toId.value,
        },
        charge.value,
      )
      await router.push({ name: 'accounts' })
      return
    }
    await transferBetweenAccounts({
      businessId: current.id,
      occurredAt: new Date(when.value).toISOString(),
      fromAccountId: fromId.value,
      toAccountId: toId.value,
      amountMinor: amount.value,
      note: null,
    })
    await router.push({ name: 'accounts' })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <PageHeader :title="changeId ? t('change.title') : t('transfer.title')" back />
  <section v-if="changeId && (!changeReady || changeBlocked)" class="p-4 max-w-lg" data-testid="change-wait">
    <AppAlert v-if="changeBlocked" kind="warning">{{ changeBlocked }}</AppAlert>
    <p v-else class="text-slate-600">{{ t('app.loading') }}</p>
  </section>
  <form v-else class="p-4 space-y-4 max-w-lg" @submit.prevent="submit">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppSelect
      v-model="fromId"
      :label="t('transfer.from')"
      :options="catalog.accounts.map((account) => ({ value: account.id, label: account.name }))"
    />
    <AppSelect
      v-model="toId"
      :label="t('transfer.to')"
      :options="catalog.accounts.map((account) => ({ value: account.id, label: account.name }))"
    />
    <MoneyInput v-model="amount" :label="t('transfer.amount')" :currency="currency" :minor-unit="minorUnit" />
    <ChargeField v-model="charge" :currency="currency" :minor-unit="minorUnit" />
    <EntryDate v-model="when" />
    <AppButton type="submit" block :loading="loading" data-testid="transfer-save">{{ changeId ? t('change.save') : t('app.save') }}</AppButton>
  </form>
</template>
