<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import CustomerPicker from '@/features/customers/CustomerPicker.vue'
import { createSale } from '@/features/sales/api'
import { isSavedOnDevice } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()

const amount = ref<bigint | null>(null)
const received = ref<bigint | null>(null)
/** How the customer paid: one of the shop's money accounts, or 'later' when nothing was paid yet. */
const payWith = ref('')
/** Paid into an account, but only part of the amount (the rest is owed). */
const partPaid = ref(false)
const mode = computed<'all' | 'part' | 'none'>(() =>
  payWith.value === 'later' ? 'none' : partPaid.value ? 'part' : 'all',
)
const accountId = computed(() => (payWith.value === 'later' ? '' : payWith.value))
const payOptions = computed(() => [
  ...catalog.accounts.map((a) => ({ value: a.id, label: a.name })),
  { value: 'later', label: t('sale.receivedNone'), hint: t('sale.onCredit') },
])
const contactId = ref<string | null>(null)
const categoryId = ref('')
const description = ref('')
const note = ref('')
const when = ref(nowLocalInput())
const showMore = ref(false)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const receivedMinor = computed(() => {
  if (amount.value === null) return null
  if (mode.value === 'all') return amount.value
  if (mode.value === 'none') return 0n
  return received.value
})
const credit = computed(() => {
  if (amount.value === null || receivedMinor.value === null) return null
  return amount.value - receivedMinor.value
})
const saleCategories = computed(() => catalog.categories.filter((c) => c.kind === 'sale'))

watch(
  () => business.current?.id,
  (id) => {
    if (id) void catalog.load(id)
  },
  { immediate: true },
)

watch(
  () => catalog.accounts,
  (accounts) => {
    if (!payWith.value && accounts[0]) payWith.value = accounts[0].id
  },
  { immediate: true },
)

async function submit() {
  error.value = null
  const current = business.current
  if (!current || amount.value === null || receivedMinor.value === null) {
    error.value = t('errors.invalid_amount')
    return
  }
  if (receivedMinor.value > amount.value) {
    error.value = t('errors.AZ_INVALID_AMOUNT')
    return
  }
  if (credit.value !== null && credit.value > 0n && !contactId.value) {
    error.value = t('sale.customerRequired')
    return
  }
  if (receivedMinor.value > 0n && !accountId.value) {
    if (current.id) {
      try {
        await catalog.load(current.id)
      } catch {
        // A failed refresh must not block a sale when the accounts are already loaded.
      }
    }
    if (!accountId.value && catalog.accounts[0]) payWith.value = catalog.accounts[0].id
  }
  if (receivedMinor.value > 0n && !accountId.value) {
    error.value = t('errors.required')
    return
  }
  loading.value = true
  try {
    const result = await createSale({
      clientOperationId: crypto.randomUUID(),
      businessId: current.id,
      occurredAt: new Date(when.value).toISOString(),
      amountMinor: amount.value,
      receivedMinor: receivedMinor.value,
      moneyAccountId: receivedMinor.value > 0n ? accountId.value : null,
      contactId: contactId.value,
      categoryId: categoryId.value || null,
      description: description.value.trim() || null,
      note: note.value.trim() || null,
    })
    const offline = isSavedOnDevice(result)
    if (offline) notice.value = t('sync.savedOnDevice')
    try {
      await router.push({ name: 'daybook', query: { saved: offline ? 'offline' : 'sale' } })
    } catch {
      // Offline, the next screen may not be downloaded yet. The note stays on this page.
      if (!offline) error.value = t('errors.generic')
    }
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}

function nowLocalInput(): string {
  const date = new Date()
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}
</script>

<template>
  <PageHeader :title="t('sale.add')" back />
  <form class="p-4 space-y-5 max-w-lg" @submit.prevent="submit">
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <MoneyInput v-model="amount" :label="t('sale.amount')" :currency="currency" :minor-unit="minorUnit" />
    <ChoiceButtons v-model="payWith" :legend="t('sale.paidHow')" name="pay-with" :options="payOptions" />
    <label v-if="payWith !== 'later'" class="flex items-center gap-3 min-h-12">
      <input v-model="partPaid" type="checkbox" class="size-5" />
      <span>{{ t('sale.partPaid') }}</span>
    </label>
    <MoneyInput
      v-if="mode === 'part'"
      v-model="received"
      :label="t('sale.received')"
      :currency="currency"
      :minor-unit="minorUnit"
    />
    <p v-if="credit !== null && credit > 0n" class="text-sm text-slate-700">
      {{ t('sale.onCredit') }}: {{ formatMoney(credit, currency, locale) }}
    </p>
    <CustomerPicker v-if="mode !== 'all'" v-model="contactId" />
    <button
      type="button"
      class="text-sm text-brand-800 underline min-h-10"
      :aria-expanded="showMore"
      @click="showMore = !showMore"
    >
      {{ t('sale.more') }}
    </button>
    <template v-if="showMore">
      <AppInput v-model="description" :label="t('sale.description')" />
      <AppInput v-model="when" :label="t('sale.when')" type="datetime-local" />
      <AppSelect
        v-model="categoryId"
        :label="t('sale.category')"
        :options="saleCategories.map((c) => ({ value: c.id, label: c.name }))"
        :placeholder="t('app.optional')"
      />
      <AppInput v-model="note" :label="t('sale.note')" />
    </template>
    <!-- Save stays in reach of the thumb, just above the bottom bar, however long the form gets. -->
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
    </div>
  </form>
</template>
