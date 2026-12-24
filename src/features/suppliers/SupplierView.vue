<script setup lang="ts">
/** One supplier: what is owed, paying it, and the history. */
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { localInput } from '@/features/daybook/changeEntry'
import { getSupplier, paySupplier, type SupplierLine } from '@/features/suppliers/api'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { errorKey } from '@/utils/errorMessage'
import { friendlyDate } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const catalog = useCatalogStore()
const name = ref('')
const owed = ref(0)
const ahead = ref(0)
const lines = ref<SupplierLine[]>([])
const amount = ref<bigint | null>(null)
const accountId = ref('')
const note = ref('')
const when = ref(localInput(new Date()))
const saving = ref(false)
const saved = ref(false)
const error = ref<string | null>(null)
const supplierId = computed(() => String(route.params.supplierId ?? ''))
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const canWrite = computed(() => business.current?.role !== 'viewer')
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
const day = (iso: string) =>
  friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)

async function load(id: string) {
  const found = await getSupplier(id, supplierId.value)
  name.value = found.name
  owed.value = found.owed_minor
  ahead.value = found.ahead_minor ?? 0
  lines.value = found.lines
}

watch(
  [() => business.current?.id, supplierId],
  async ([id]) => {
    if (!id || !supplierId.value) return
    error.value = null
    try {
      await Promise.all([load(id), catalog.load(id)])
      accountId.value ||= catalog.accounts[0]?.id ?? ''
    } catch (e) {
      error.value = t(errorKey(e))
    }
  },
  { immediate: true },
)

async function pay() {
  const id = business.current?.id
  if (!id || saving.value) return
  saved.value = false
  error.value = null
  if (amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  saving.value = true
  try {
    await paySupplier({
      businessId: id,
      supplierId: supplierId.value,
      occurredAt: new Date(when.value).toISOString(),
      amountMinor: amount.value,
      accountId: accountId.value,
      note: note.value.trim() || null,
    })
    amount.value = null
    note.value = ''
    saved.value = true
    await load(id)
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <PageHeader :title="name || t('suppliers.title')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <AppAlert v-if="saved" kind="success">{{ t('suppliers.paid') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <div class="rounded-2xl bg-brand-900 text-white p-5" data-testid="supplier-owed">
      <p class="text-sm text-brand-100">{{ t('suppliers.youOwe') }}</p>
      <p class="text-3xl font-bold tabular-nums">{{ money(owed) }}</p>
      <p v-if="ahead > 0" class="text-brand-100" data-testid="supplier-ahead">{{ t('suppliers.ahead', { amount: money(ahead) }) }}</p>
    </div>
    <p v-if="canWrite" class="text-sm text-slate-600">{{ t('suppliers.aheadHint') }}</p>
    <form v-if="canWrite" class="space-y-3" novalidate @submit.prevent="pay">
      <MoneyInput v-model="amount" :label="t('suppliers.amount')" :currency="currency" :minor-unit="minorUnit" />
      <AppSelect v-model="accountId" :label="t('suppliers.paidFrom')" :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))" />
      <EntryDate v-model="when" />
      <AppInput v-model="note" :label="t('sale.note')" />
      <AppButton type="submit" block :loading="saving" data-testid="supplier-pay">{{ t('suppliers.pay') }}</AppButton>
    </form>
    <h2 class="font-semibold text-slate-900">{{ t('suppliers.history') }}</h2>
    <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="line in lines" :key="line.transaction_id">
        <RouterLink :to="{ name: 'transaction', params: { transactionId: line.transaction_id } }" class="block px-4 py-3 text-sm hover:bg-slate-50">
          <span class="block text-slate-500">{{ day(line.date) }}</span>
          <span class="block text-slate-900 break-words">{{ line.description || t(`daybook.kinds.${line.kind}`) }}</span>
          <span v-if="line.added_minor > 0" class="block">{{ t('suppliers.added') }}: {{ money(line.added_minor) }}</span>
          <span v-if="line.paid_minor > 0" class="block">{{ t('suppliers.paidLine') }}: {{ money(line.paid_minor) }}</span>
          <span v-if="line.balance_minor >= 0" class="block">{{ t('suppliers.youOwe') }}: {{ money(line.balance_minor) }}</span>
          <span v-else class="block">{{ t('suppliers.ahead', { amount: money(-line.balance_minor) }) }}</span>
        </RouterLink>
      </li>
    </ul>
  </section>
</template>
