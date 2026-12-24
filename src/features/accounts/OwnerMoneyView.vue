<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { recordOwnerMovement } from '@/features/accounts/api'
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
const direction = ref<'contribution' | 'withdrawal'>('contribution')
const accountId = ref('')
const amount = ref<bigint | null>(null)
const note = ref('')
/** The day this happened; today unless another is picked. */
const when = ref(localInput(new Date()))
const error = ref<string | null>(null)
const loading = ref(false)
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const accountOptions = computed(() => catalog.accounts.map((a) => ({ value: a.id, label: a.name })))
/** `?change=<entry id>`: fix a saved owner's money entry in one step. */
const { changeId, ready: changeReady, blocked: changeBlocked, save: saveChange } = useChangeEntry(
  ['owner_contribution', 'owner_withdrawal'],
  (entry) => {
    direction.value = entry.kind === 'owner_withdrawal' ? 'withdrawal' : 'contribution'
    amount.value = BigInt(entry.amount_minor)
    if (entry.money_account_id) accountId.value = entry.money_account_id
    note.value = entry.note ?? ''
    when.value = localInput(new Date(entry.occurred_at))
  },
)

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
  const current = business.current
  if (loading.value) return
  if (!current || amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  // A person on a slow phone can tap Save before the shop's accounts have arrived. Save waits for them instead
  // of answering with an error that marks no field.
  loading.value = true
  if (!accountId.value) {
    await accountsReady
    await nextTick()
  }
  if (!accountId.value) {
    loading.value = false
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  try {
    if (changeId) {
      const fixed = await saveChange(current.id, {
        direction: direction.value,
        amount_minor: minorForRpc(amount.value),
        money_account_id: accountId.value,
        note: note.value.trim() || null,
        occurred_at: new Date(when.value).toISOString(),
      })
      await router.push({ name: 'transaction', params: { transactionId: fixed.transaction_id } })
      return
    }
    await recordOwnerMovement({
      businessId: current.id,
      accountId: accountId.value,
      amountMinor: amount.value,
      direction: direction.value,
      note: note.value.trim() || null,
      occurredAt: new Date(when.value).toISOString(),
    })
    await router.push({ name: 'accounts', query: { saved: 'owner' } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <PageHeader :title="changeId ? t('change.title') : t('owner.title')" back />
  <section v-if="changeId && (!changeReady || changeBlocked)" class="p-4 max-w-lg" data-testid="change-wait">
    <AppAlert v-if="changeBlocked" kind="warning">{{ changeBlocked }}</AppAlert>
    <p v-else class="text-slate-600">{{ t('app.loading') }}</p>
  </section>
  <form v-else class="p-4 space-y-4 max-w-lg" novalidate @submit.prevent="submit">
    <AppAlert kind="info">{{ t('owner.hint') }}</AppAlert>
    <fieldset class="space-y-2">
      <legend class="text-sm font-medium text-slate-700">{{ t('owner.what') }}</legend>
      <label
        v-for="option in ['contribution', 'withdrawal'] as const"
        :key="option"
        class="flex items-center gap-3 rounded-xl border bg-white px-4 min-h-14"
        :class="direction === option ? 'border-brand-600 ring-2 ring-brand-200' : 'border-slate-200'"
      >
        <input v-model="direction" type="radio" name="direction" :value="option" class="size-5 accent-brand-700" />
        <span>{{ option === 'contribution' ? t('owner.in') : t('owner.out') }}</span>
      </label>
    </fieldset>
    <AppSelect v-model="accountId" :label="t('owner.account')" :options="accountOptions" />
    <MoneyInput v-model="amount" :label="t('owner.amount')" :currency="currency" :minor-unit="minorUnit" />
    <AppInput v-model="note" :label="t('owner.note')" />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <EntryDate v-model="when" />
    <AppButton type="submit" block :loading="loading" data-testid="owner-save">{{ changeId ? t('change.save') : t('app.save') }}</AppButton>
  </form>
</template>
