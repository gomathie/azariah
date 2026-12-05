<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'
import SummaryCard from '@/features/dashboard/SummaryCard.vue'
import SimpleHome from '@/features/dashboard/SimpleHome.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import { useEasyMode } from '@/features/easy/easyMode'
import { moneyForSpeech } from '@/utils/moneySpeech'
import EntryRow from '@/features/daybook/EntryRow.vue'
import PlusPromptCard from '@/features/billing/PlusPromptCard.vue'
import { getDaybook, type DaybookRow } from '@/features/daybook/api'
import { getDashboard, type DashboardSummary } from '@/features/dashboard/api'
import { useBusinessStore } from '@/stores/business'
import { useFeatures } from '@/features/tools/features'
import { formatMoney } from '@/utils/money'
import { localDate, startOfMonth, startOfWeek } from '@/utils/dates'

const { t, locale } = useI18n()
const business = useBusinessStore()
const period = ref<'today' | 'week' | 'month'>('today')
const summary = ref<DashboardSummary | null>(null)
const error = ref<string | null>(null)
const recent = ref<DaybookRow[]>([])

const role = computed(() => business.current?.role ?? 'viewer')

// Plus tools the team switched on for this shop. Nothing is shown to a shop that has none.
const features = useFeatures()
watch(() => business.current?.id, () => void features.ensure(), { immediate: true })

// Easy mode shows the simple Home; "More" opens the full one until the person leaves the page.
const easy = useEasyMode()
const full = ref(false)
const simple = computed(() => easy.active.value && !full.value)
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
/** The tour is offered once, to a person who can record things, while the shop is still empty. */
const recentLoaded = ref(false)
const offerTour = computed(() => !easy.tourDone.value && recentLoaded.value && recent.value.length === 0 && role.value !== 'viewer')
function showSimple() {
  period.value = 'today'
  full.value = false
}
// A viewer can only read, so the shortcuts to record things are not offered.
const quick = computed<{ to: { name: string; query?: Record<string, string> }; label: string; icon: IconName }[]>(() =>
  role.value === 'viewer'
    ? []
    : [
        { to: { name: 'add-sale' }, label: t('home.quickSale'), icon: 'sale' },
        { to: { name: 'add-expense' }, label: t('home.quickExpense'), icon: 'expense' },
        { to: { name: 'customers', query: { pay: '1' } }, label: t('home.quickPayment'), icon: 'payment' },
        { to: { name: 'transfer' }, label: t('home.quickTransfer'), icon: 'transfer' },
      ],
)

const currency = computed(() => business.current?.currency_code ?? 'GHS')
const range = computed(() => {
  // "Today" as the shop counts it (its own time zone), the same way the books file entries.
  const tz = business.current?.timezone
  const today = localDate(new Date(), tz)
  if (period.value === 'today') return { from: today, to: today }
  if (period.value === 'week') return { from: startOfWeek(new Date(), tz), to: today }
  return { from: startOfMonth(new Date(), tz), to: today }
})
// Adding the account balances the database returned; shown as one "money available" figure.
const available = computed(() =>
  (summary.value?.accounts ?? []).reduce((sum, account) => sum + BigInt(account.balance_minor), 0n),
)

watch(
  [() => business.current?.id, range],
  async ([id]) => {
    if (!id) return
    error.value = null
    try {
      summary.value = await getDashboard(id, range.value.from, range.value.to)
    } catch {
      error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    }
  },
  { immediate: true },
)

// The latest entries are a convenience. If they cannot be read, Home still shows the money picture.
watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    try {
      recent.value = (await getDaybook({ businessId: id, limit: 5 })).rows
      recentLoaded.value = true
    } catch {
      recent.value = []
    }
  },
  { immediate: true },
)
</script>

<template>
  <PageHeader :title="t('nav.home')" />
  <section class="p-4 md:p-6 space-y-4 max-w-4xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <aside v-if="offerTour" class="rounded-2xl border border-brand-200 bg-brand-50 p-4 space-y-3" data-testid="tour-offer">
      <p class="font-semibold text-slate-900">{{ t('tour.offer') }}</p>
      <div class="flex flex-wrap gap-2">
        <RouterLink :to="{ name: 'tour' }" class="inline-flex items-center rounded-xl bg-brand-700 text-white font-semibold px-4 min-h-12">{{ t('tour.show') }}</RouterLink>
        <button type="button" class="rounded-xl border border-slate-300 bg-white font-semibold px-4 min-h-12" @click="easy.finishTour()">{{ t('plus.prompt.notNow') }}</button>
      </div>
    </aside>
    <SimpleHome
      v-if="summary && simple"
      :sold-minor="summary.sales_minor"
      :available-minor="available"
      :owed-minor="summary.customer_debts_minor"
      :currency="currency"
      :minor-unit="minorUnit"
      :can-record="role !== 'viewer'"
      @more="full = true"
    />
    <template v-else-if="summary">
      <button v-if="easy.active.value" type="button" class="w-full min-h-12 rounded-xl border border-slate-300 bg-white font-semibold text-slate-900" data-testid="simple-back" @click="showSimple">
        {{ t('easy.simpleHome') }}
      </button>
      <!-- The first thing a trader asks: how much money is there right now, and where. -->
      <article class="rounded-2xl bg-brand-700 text-white p-4 space-y-3">
        <div class="flex items-start justify-between gap-2">
          <div class="min-w-0">
            <h2 class="text-sm font-medium text-brand-100">{{ t('dashboard.moneyAvailable') }}</h2>
            <p class="text-3xl font-semibold tabular-nums break-words">{{ formatMoney(available, currency, locale) }}</p>
          </div>
          <ListenButton light :text="`${t('dashboard.moneyAvailable')}. ${moneyForSpeech(available, currency, minorUnit, locale)}`" />
        </div>
        <ul class="space-y-1">
          <li v-for="account in summary.accounts" :key="account.id">
            <RouterLink
              :to="{ name: 'account-statement', params: { accountId: account.id } }"
              class="flex items-center justify-between gap-3 rounded-xl bg-brand-800 hover:bg-brand-900 px-3 min-h-12"
            >
              <span>{{ account.name }}</span>
              <span class="font-medium tabular-nums">{{ formatMoney(BigInt(account.balance_minor), currency, locale) }}</span>
            </RouterLink>
          </li>
        </ul>
      </article>

      <nav v-if="quick.length" class="grid grid-cols-4 gap-2" :aria-label="t('home.quickLabel')">
        <RouterLink
          v-for="item in quick"
          :key="item.label"
          :to="item.to"
          class="flex flex-col items-center gap-1 rounded-xl py-2 text-xs font-medium text-slate-700 hover:bg-slate-100 text-center"
        >
          <span class="size-12 rounded-full bg-white border border-slate-200 text-brand-700 flex items-center justify-center">
            <AppIcon :name="item.icon" class="size-6" />
          </span>
          {{ item.label }}
        </RouterLink>
      </nav>

      <!-- At most one quiet mention of Plus, and only for an owner whose shop is in real use. -->
      <PlusPromptCard v-if="role === 'owner'" :entry-count="recent.length" />

      <div class="flex gap-2" role="group" :aria-label="t('dashboard.periodLabel')">
        <button
          v-for="key in ['today', 'week', 'month'] as const"
          :key="key"
          type="button"
          class="min-h-12 px-3 rounded-xl border flex-1"
          :class="period === key ? 'bg-brand-700 text-white border-brand-700' : 'bg-white border-slate-200'"
          :aria-pressed="period === key"
          @click="period = key"
        >
          {{ t(`dashboard.period.${key}`) }}
        </button>
      </div>

      <div class="grid grid-cols-2 gap-3">
        <SummaryCard :label="t('dashboard.sales')" :minor="summary.sales_minor" :currency="currency" :locale="locale" />
        <SummaryCard :label="t('dashboard.moneyReceived')" :minor="summary.money_received_minor" :currency="currency" :locale="locale" />
        <SummaryCard :label="t('dashboard.operatingExpenses')" :minor="summary.operating_expenses_minor" :currency="currency" :locale="locale" />
        <SummaryCard :label="t('dashboard.stockPurchases')" :minor="summary.stock_purchases_minor" :currency="currency" :locale="locale" />
        <SummaryCard :label="t('dashboard.netCash')" :minor="summary.net_cash_movement_minor" :currency="currency" :locale="locale" signed />
        <RouterLink :to="{ name: 'customers' }" class="block rounded-xl">
          <SummaryCard :label="t('dashboard.customerDebts')" :minor="summary.customer_debts_minor" :currency="currency" :locale="locale" />
        </RouterLink>
        <!-- Shown only when a customer has paid ahead. The shop holds this money but has not earned it yet. -->
        <RouterLink v-if="(summary.customer_deposits_minor ?? 0) > 0" :to="{ name: 'customers' }" class="block rounded-xl" data-testid="home-deposits">
          <SummaryCard :label="t('dashboard.customerDeposits')" :minor="summary.customer_deposits_minor ?? 0" :currency="currency" :locale="locale" />
        </RouterLink>
        <!-- Shown only when the shop owes something, so shops without loans see nothing new. -->
        <RouterLink v-if="(summary.loans_owed_minor ?? 0) > 0" :to="{ name: 'loans' }" class="block rounded-xl" data-testid="home-loans">
          <SummaryCard :label="t('dashboard.loansOwed')" :minor="summary.loans_owed_minor ?? 0" :currency="currency" :locale="locale" />
        </RouterLink>
      </div>
      <p class="text-sm text-slate-600">{{ t('dashboard.profitNote') }}</p>

      <RouterLink
        v-if="features.features.value.length > 0"
        :to="{ name: 'tools' }"
        class="flex items-center justify-between gap-3 rounded-xl border border-brand-200 bg-brand-50 px-4 min-h-14"
        data-testid="home-tools"
      >
        <span class="font-semibold text-brand-900">{{ t('tools.title') }}</span>
        <span aria-hidden="true" class="text-brand-800 text-xl leading-none">›</span>
      </RouterLink>

      <div class="space-y-2">
        <div class="flex items-center justify-between">
          <h2 class="text-base font-semibold text-slate-900">{{ t('dashboard.recent') }}</h2>
          <RouterLink :to="{ name: 'daybook' }" class="text-sm font-medium text-brand-800 underline min-h-10 flex items-center">
            {{ t('home.seeAll') }}
          </RouterLink>
        </div>
        <p v-if="recent.length === 0" class="text-slate-600">{{ t('dashboard.noEntries') }}</p>
        <ul v-else class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
          <li v-for="row in recent" :key="row.id">
            <EntryRow :row="row" :currency="currency" />
          </li>
        </ul>
      </div>
    </template>
    <p v-else-if="!error" class="text-slate-600">{{ t('app.loading') }}</p>
  </section>
</template>
