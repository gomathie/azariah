<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { getCustomerMoney, getCustomerStatement, payFromDeposit, type StatementRow } from '@/features/customers/api'
import { errorKey } from '@/utils/errorMessage'
import { getSupabase } from '@/lib/supabase/client'
import { buildCustomerHistory } from '@/features/reports/build'
import { downloadTableExcel, downloadTablePdf } from '@/features/reports/download'
import { dateLocale, localDate } from '@/utils/dates'
import { useBusinessStore } from '@/stores/business'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const name = ref('')
const phone = ref<string | null>(null)
const rows = ref<StatementRow[]>([])
const error = ref<string | null>(null)

const contactId = computed(() => String(route.params.contactId))
const currency = computed(() => business.current?.currency_code ?? 'GHS')
/** What the customer owes and what they have paid ahead, from the books. Both are above zero only after an entry was undone. */
const outstanding = ref(0n)
const deposit = ref(0n)
const using = ref(false)
const usedNote = ref(false)
const canWrite = computed(() => business.current?.role !== 'viewer')
const money = (minor: bigint | number) => formatMoney(BigInt(minor), currency.value, locale.value)
/** Statement lines name a deposit 'deposit'; the daybook's word for it is reused. */
const kindLabel = (kind: string) => t(`daybook.kinds.${kind === 'deposit' ? 'deposit_received' : kind}`)

async function load(businessId: string) {
  const [statement, sums] = await Promise.all([
    getCustomerStatement(businessId, contactId.value),
    getCustomerMoney(businessId, contactId.value),
  ])
  rows.value = statement
  outstanding.value = sums.owedMinor
  deposit.value = sums.depositMinor
}

async function useDeposit() {
  const businessId = business.current?.id
  if (!businessId) return
  error.value = null
  using.value = true
  try {
    await payFromDeposit(businessId, contactId.value)
    await load(businessId)
    usedNote.value = true
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    using.value = false
  }
}
/** A date with its year, for a file read long after today. */
function plainDay(iso: string) {
  const [y, m, d] = iso.split('-').map(Number)
  if (!y || !m || !d) return iso
  return new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short', year: 'numeric' }).format(new Date(y, m - 1, d))
}

const exporting = ref<'pdf' | 'excel' | null>(null)
async function download(kind: 'pdf' | 'excel') {
  exporting.value = kind
  error.value = null
  const minorUnit = business.current?.minor_unit ?? 2
  const today = localDate(new Date(), business.current?.timezone)
  try {
    await (kind === 'pdf' ? downloadTablePdf : downloadTableExcel)({
      fileName: `azaria-customer-history-${today}`,
      businessName: business.current?.name ?? '',
      title: `${t('customers.statement')}: ${name.value}`,
      period: plainDay(today),
      amountsNote: t('reports.amountsIn', { currency: currency.value }),
      decimals: minorUnit,
      table: buildCustomerHistory(rows.value, {
        t,
        money,
        major: (minor) => minor / 10 ** minorUnit,
        day: plainDay,
        contactName: () => '',
      }),
      emptyText: t('reports.empty'),
    })
  } catch {
    error.value = t(navigator.onLine ? 'errors.generic' : 'errors.network')
  } finally {
    exporting.value = null
  }
}

const reminder = computed(() =>
  t('customers.reminderText', {
    name: name.value,
    amount: money(outstanding.value),
    business: business.current?.name ?? '',
  }),
)
const whatsAppHref = computed(() => {
  const digits = (phone.value ?? '').replace(/\D/g, '')
  // Only digits reach the link, and only a plausible phone length, so a stored value cannot become a different URL.
  if (digits.length < 7 || digits.length > 15) return ''
  return `https://wa.me/${digits}?text=${encodeURIComponent(reminder.value)}`
})

watch(
  [() => business.current?.id, contactId],
  async ([businessId]) => {
    if (!businessId) return
    error.value = null
    try {
      const { data, error: contactError } = await getSupabase()
        .from('contacts')
        .select('name, phone')
        .eq('id', contactId.value)
        .eq('business_id', businessId)
        .maybeSingle()
      if (contactError) throw contactError
      name.value = data?.name ?? ''
      phone.value = data?.phone ?? null
      await load(businessId)
    } catch {
      error.value = t('errors.generic')
    }
  },
  { immediate: true },
)
</script>

<template>
  <PageHeader :title="name || t('customers.title')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <AppAlert v-if="route.query.saved === 'payment'" kind="success">{{ t('collection.saved') }}</AppAlert>
    <AppAlert v-if="route.query.saved === 'deposit'" kind="success">{{ t('customers.depositSaved') }}</AppAlert>
    <AppAlert v-if="usedNote" kind="success">{{ t('customers.depositUsed') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <!-- The same summary card as Loans and Get your money back: the label small, the amount large. -->
    <div v-if="outstanding > 0n || deposit === 0n" class="rounded-2xl bg-brand-900 text-white p-5" data-testid="still-owes">
      <p class="text-sm text-brand-100">{{ t('customers.stillOwes') }}</p>
      <p class="text-3xl font-bold tabular-nums">{{ money(outstanding) }}</p>
    </div>
    <p v-if="deposit > 0n" class="text-slate-700" data-testid="paid-ahead">
      {{ t('customers.paidAhead') }}: {{ money(deposit) }}
      <span class="block text-sm text-slate-600">{{ t('customers.paidAheadHint') }}</span>
    </p>
    <AppButton v-if="canWrite && deposit > 0n && outstanding > 0n" block variant="secondary" :loading="using" data-testid="use-deposit" @click="useDeposit">
      {{ t('customers.useDeposit') }}
    </AppButton>
    <RouterLink
      :to="{ name: 'record-payment', params: { contactId } }"
      class="btn btn-primary w-full md:w-auto"
      >{{ t('collection.record') }}</RouterLink
    >
    <h2 class="text-base font-semibold text-slate-900">{{ t('customers.statement') }}</h2>
    <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="(row, index) in rows" :key="index">
        <component
          :is="row.transaction_id ? RouterLink : 'div'"
          v-bind="row.transaction_id ? { to: { name: 'transaction', params: { transactionId: row.transaction_id } } } : {}"
          class="block px-4 py-3 text-sm"
          :class="row.transaction_id ? 'hover:bg-slate-50' : ''"
        >
          <span class="block text-slate-500">{{ row.date }}</span>
          <span class="block text-slate-900">{{ row.description || kindLabel(row.kind) }}</span>
          <span v-if="row.debit_minor > 0" class="block">{{ t('customers.added') }}: {{ money(row.debit_minor) }}</span>
          <span v-if="row.credit_minor > 0" class="block">{{ t('customers.paid') }}: {{ money(row.credit_minor) }}</span>
          <span v-if="row.balance_minor < 0" class="block">{{ t('customers.paidAhead') }}: {{ money(-row.balance_minor) }}</span>
          <span v-else class="block">{{ t('customers.stillOwes') }}: {{ money(row.balance_minor) }}</span>
        </component>
      </li>
    </ul>
    <div v-if="rows.length" class="grid grid-cols-2 gap-3">
      <AppButton type="button" variant="secondary" :loading="exporting === 'pdf'" @click="download('pdf')">{{ t('reports.pdf') }}</AppButton>
      <AppButton type="button" variant="secondary" :loading="exporting === 'excel'" @click="download('excel')">{{ t('reports.excel') }}</AppButton>
    </div>
    <p v-if="outstanding > 0n" class="text-sm text-slate-600">{{ reminder }}</p>
    <a v-if="whatsAppHref && outstanding > 0n" :href="whatsAppHref" class="inline-block py-3 text-brand-800 underline" target="_blank" rel="noopener">{{
      t('customers.remind')
    }}</a>
  </section>
</template>
