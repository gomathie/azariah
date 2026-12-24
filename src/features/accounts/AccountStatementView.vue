<script setup lang="ts">
/** One money account as a book: what happened, money in, money out and the balance after each line. */
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import DateRangePicker from '@/features/reports/DateRangePicker.vue'
import { getAccountStatement, listAccountBalances, type AccountStatement } from '@/features/accounts/api'
import { buildReport, entryLabel } from '@/features/reports/build'
import { downloadTableExcel, downloadTablePdf } from '@/features/reports/download'
import { useBusinessStore } from '@/stores/business'
import { formatMoney } from '@/utils/money'
import { dateLocale, friendlyDate, localDate, startOfMonth } from '@/utils/dates'

const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
// Dates as the shop counts them (its own time zone), the same way the books file entries.
const from = ref(startOfMonth(new Date(), business.current?.timezone))
const to = ref(localDate(new Date(), business.current?.timezone))
const statement = ref<AccountStatement | null>(null)
const accountName = ref('')
const error = ref<string | null>(null)
const exporting = ref<'pdf' | 'excel' | null>(null)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)

watch(
  [() => business.current?.id, () => route.params.accountId, from, to],
  async ([id, accountId]) => {
    if (!id || typeof accountId !== 'string') return
    error.value = null
    try {
      const [book, accounts] = await Promise.all([
        getAccountStatement(id, accountId, from.value, to.value),
        listAccountBalances(id),
      ])
      statement.value = book
      accountName.value = accounts.find((account) => account.id === accountId)?.name ?? ''
    } catch {
      error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    }
  },
  { immediate: true },
)

const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
const day = (iso: string) =>
  friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)
/** A date with its year, for a file read long after today. */
function plainDay(iso: string) {
  const [y, m, d] = iso.split('-').map(Number)
  if (!y || !m || !d) return iso
  return new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short', year: 'numeric' }).format(new Date(y, m - 1, d))
}

/** Newest first on screen, as in the daybook. */
const lines = computed(() => [...(statement.value?.lines ?? [])].reverse())

async function download(kind: 'pdf' | 'excel') {
  if (!statement.value) return
  exporting.value = kind
  error.value = null
  try {
    const table = buildReport('account_statement', statement.value, {
      t,
      money,
      major: (minor) => minor / 10 ** minorUnit.value,
      day: plainDay,
      contactName: () => '',
    })
    await (kind === 'pdf' ? downloadTablePdf : downloadTableExcel)({
      fileName: `azaria-account-${from.value}-to-${to.value}`,
      businessName: business.current?.name ?? '',
      title: `${t('accounts.statement')}: ${accountName.value}`,
      period: t('reports.period', { from: plainDay(from.value), to: plainDay(to.value) }),
      amountsNote: t('reports.amountsIn', { currency: currency.value }),
      decimals: minorUnit.value,
      table,
      emptyText: t('reports.empty'),
    })
  } catch {
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
  } finally {
    exporting.value = null
  }
}
</script>

<template>
  <PageHeader :title="accountName || t('accounts.statement')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <DateRangePicker v-model:from="from" v-model:to="to" />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <template v-if="statement">
      <div class="rounded-2xl bg-brand-900 text-white p-5" data-testid="book-closing">
        <p class="text-sm text-brand-100">{{ t('reports.closing') }}</p>
        <p class="text-3xl font-bold tabular-nums">{{ money(statement.closing_minor) }}</p>
      </div>
      <p v-if="statement.more" class="text-sm text-slate-600">{{ t('reports.newestOnly') }}</p>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200" data-testid="book-lines">
        <li v-for="(line, index) in lines" :key="`${line.transaction_id}-${index}`">
          <RouterLink
            :to="{ name: 'transaction', params: { transactionId: line.transaction_id } }"
            class="flex justify-between gap-3 px-4 py-3 min-h-14 hover:bg-slate-50"
          >
            <span class="min-w-0">
              <span class="block font-medium text-slate-900 break-words">{{ entryLabel(line, t) }}</span>
              <span class="block text-sm text-slate-600">{{ day(line.date) }}</span>
            </span>
            <span class="shrink-0 text-right tabular-nums">
              <span class="block font-semibold" :class="line.amount_minor > 0 ? 'text-emerald-800' : 'text-slate-900'">
                <span class="sr-only">{{ line.amount_minor > 0 ? t('reports.col.moneyIn') : t('reports.col.moneyOut') }}</span>
                {{ line.amount_minor > 0 ? '+' : '−' }}{{ money(Math.abs(line.amount_minor)) }}
              </span>
              <span class="block text-sm text-slate-600">{{ t('reports.col.balance') }} {{ money(line.balance_minor) }}</span>
            </span>
          </RouterLink>
        </li>
        <li class="px-4 py-3 flex justify-between text-slate-700">
          <span>{{ t('reports.opening') }}</span>
          <span class="tabular-nums">{{ money(statement.opening_minor) }}</span>
        </li>
      </ul>
      <div class="grid grid-cols-2 gap-3">
        <AppButton type="button" variant="secondary" :loading="exporting === 'pdf'" @click="download('pdf')">{{ t('reports.pdf') }}</AppButton>
        <AppButton type="button" variant="secondary" :loading="exporting === 'excel'" @click="download('excel')">{{ t('reports.excel') }}</AppButton>
      </div>
    </template>
  </section>
</template>
