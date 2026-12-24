<script setup lang="ts">
/** The Reports tab: one report over a period, with PDF and Excel. */
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import DateRangePicker from '@/features/reports/DateRangePicker.vue'
import ReportTable from '@/features/reports/ReportTable.vue'
import { runReport, type ReportName } from '@/features/reports/api'
import { buildReport } from '@/features/reports/build'
import { downloadTableExcel, downloadTablePdf } from '@/features/reports/download'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { dateLocale, friendlyDate, localDate, startOfMonth } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const business = useBusinessStore()
const catalog = useCatalogStore()
const options: { id: ReportName; label: string }[] = [
  { id: 'sales', label: 'reports.sales' },
  { id: 'money_received', label: 'reports.moneyReceived' },
  { id: 'expenses', label: 'reports.expenses' },
  { id: 'stock', label: 'reports.stock' },
  { id: 'account_statement', label: 'reports.accountStatement' },
  { id: 'cash_movement', label: 'reports.cashMovement' },
  { id: 'customer_debts', label: 'reports.customerDebts' },
]
const name = ref<ReportName>('sales')
const reportOptions = computed(() => options.map((option) => ({ value: option.id, label: t(option.label) })))
const accountOptions = computed(() => catalog.accounts.map((account) => ({ value: account.id, label: account.name })))
// Dates as the shop counts them (its own time zone), the same way the books file entries.
const from = ref(startOfMonth(new Date(), business.current?.timezone))
const to = ref(localDate(new Date(), business.current?.timezone))
const accountId = ref('')
/** The raw answer from the database. The table is derived from it so a language change redraws the labels. */
const payload = ref<unknown>(null)
const loaded = ref(false)
const error = ref<string | null>(null)
const loading = ref(false)
const exporting = ref<'pdf' | 'excel' | null>(null)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)

const day = (iso: string) => friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)
/** A date with its year, for file contents that are read long after today. */
const plainDay = (iso: string) => {
  const [y, m, d] = iso.split('-').map(Number)
  if (!y || !m || !d) return iso
  return new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short', year: 'numeric' }).format(
    new Date(y, m - 1, d),
  )
}

function tableFor(dayLabel: (iso: string) => string) {
  return buildReport(name.value, payload.value, {
    t,
    money: (minor) => formatMoney(BigInt(Math.round(minor)), currency.value, locale.value),
    major: (minor) => minor / 10 ** minorUnit.value,
    day: dayLabel,
    contactName: (id) => catalog.contacts.find((c) => c.id === id)?.name ?? t('customers.title'),
  })
}

const table = computed(() => tableFor(day))
const truncated = computed(() => name.value === 'account_statement' && !!(payload.value as { more?: boolean } | null)?.more)
const title = computed(() => t(options.find((o) => o.id === name.value)?.label ?? 'reports.title'))
const accountName = computed(() => catalog.accounts.find((a) => a.id === accountId.value)?.name ?? '')
const fullTitle = computed(() =>
  name.value === 'account_statement' && accountName.value ? `${title.value}: ${accountName.value}` : title.value,
)
const period = computed(() => t('reports.period', { from: plainDay(from.value), to: plainDay(to.value) }))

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
    if (!accountId.value && accounts[0]) accountId.value = accounts[0].id
  },
  { immediate: true },
)

async function load() {
  const id = business.current?.id
  if (!id) return
  if (name.value === 'account_statement' && !accountId.value) return
  error.value = null
  loading.value = true
  try {
    const filters: Record<string, string> = name.value === 'account_statement' ? { money_account_id: accountId.value } : {}
    payload.value = await runReport(name.value, id, from.value, to.value, filters)
    loaded.value = true
  } catch {
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    loaded.value = false
  } finally {
    loading.value = false
  }
}

function downloadInput() {
  return {
    fileName: `azaria-${name.value.replaceAll('_', '-')}-${from.value}-to-${to.value}`,
    businessName: business.current?.name ?? '',
    title: fullTitle.value,
    period: period.value,
    amountsNote: t('reports.amountsIn', { currency: currency.value }),
    decimals: minorUnit.value,
    table: tableFor(plainDay),
    emptyText: t('reports.empty'),
  }
}

async function download(kind: 'pdf' | 'excel') {
  exporting.value = kind
  error.value = null
  try {
    await (kind === 'pdf' ? downloadTablePdf : downloadTableExcel)(downloadInput())
  } catch {
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
  } finally {
    exporting.value = null
  }
}

watch([() => business.current?.id, name, from, to, accountId], () => void load(), { immediate: true })
</script>

<template>
  <div class="space-y-4">
    <AppSelect v-model="name" :label="t('reports.choose')" :options="reportOptions" />
    <AppSelect
      v-if="name === 'account_statement'"
      v-model="accountId"
      :label="t('reports.col.account')"
      :options="accountOptions"
    />
    <DateRangePicker v-if="name !== 'customer_debts'" v-model:from="from" v-model:to="to" />
    <AppAlert v-if="error" kind="error">
      {{ error }}
      <button type="button" class="underline font-semibold ml-2 min-h-10" @click="load">{{ t('app.retry') }}</button>
    </AppAlert>
    <p v-if="loading && !loaded" class="text-slate-600">{{ t('app.loading') }}</p>
    <template v-if="loaded">
      <p v-if="truncated" class="text-sm text-slate-600">{{ t('reports.newestOnly') }}</p>
      <ReportTable :table="table" :empty-text="t('reports.empty')" :aria-busy="loading || undefined" />
      <div class="no-print grid grid-cols-2 gap-3">
        <AppButton type="button" variant="secondary" :loading="exporting === 'pdf'" @click="download('pdf')">
          {{ t('reports.pdf') }}
        </AppButton>
        <AppButton type="button" variant="secondary" :loading="exporting === 'excel'" @click="download('excel')">
          {{ t('reports.excel') }}
        </AppButton>
      </div>
    </template>
  </div>
</template>
