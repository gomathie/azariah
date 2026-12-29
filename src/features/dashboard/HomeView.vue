<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'
import BalanceAmount from '@/features/dashboard/BalanceAmount.vue'
import SummaryCard from '@/features/dashboard/SummaryCard.vue'
import SimpleHome from '@/features/dashboard/SimpleHome.vue'
import { useEasyMode } from '@/features/easy/easyMode'
import EntryRow from '@/features/daybook/EntryRow.vue'
import PlusPromptCard from '@/features/billing/PlusPromptCard.vue'
import { getDaybook, type DaybookRow } from '@/features/daybook/api'
import { getDashboard, type DashboardSummary } from '@/features/dashboard/api'
import { useBusinessStore } from '@/stores/business'
import { useFeatures } from '@/features/tools/features'
import { usePlusTools } from '@/features/tools/plusTools'
import { dateLocale, localDate, startOfMonth, startOfWeek } from '@/utils/dates'

const { t, locale } = useI18n()
const business = useBusinessStore()
const period = ref<'today' | 'week' | 'month'>('today')
const summary = ref<DashboardSummary | null>(null)
const error = ref<string | null>(null)
const recent = ref<DaybookRow[]>([])

const role = computed(() => business.current?.role ?? 'viewer')

// Plus tools the team switched on for this shop. Nothing is shown to a shop that has none.
const features = useFeatures()
const plusTools = usePlusTools()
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
/** Today as the shop counts it, in words: "Sunday 6 December". */
const todayLabel = computed(() =>
  new Intl.DateTimeFormat(dateLocale(locale.value), { weekday: 'long', day: 'numeric', month: 'long', timeZone: business.current?.timezone }).format(new Date()),
)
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
useFeatureUsage('home')
</script>

<template>
  <PageHeader :title="t('nav.home')" />
  <section class="p-4 md:p-6 space-y-4 max-w-4xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <aside v-if="offerTour" class="rounded-2xl border border-brand-200 bg-brand-50 p-4 space-y-3" data-testid="tour-offer">
      <p class="font-semibold text-slate-900">{{ t('tour.offer') }}</p>
      <div class="flex flex-wrap gap-2">
        <RouterLink :to="{ name: 'tour' }" class="btn btn-primary">{{ t('tour.show') }}</RouterLink>
        <button type="button" class="btn btn-secondary" @click="easy.finishTour()">{{ t('plus.prompt.notNow') }}</button>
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
      <button v-if="easy.active.value" type="button" class="btn btn-secondary w-full" data-testid="simple-back" @click="showSimple">
        {{ t('easy.simpleHome') }}
      </button>
      <p class="text-sm text-slate-600 truncate" data-testid="home-today">
        <span class="font-semibold text-slate-900">{{ business.current?.name }}</span> · {{ todayLabel }}
      </p>
      <!-- The first thing a trader asks: how much money is there right now, and where. -->
      <article class="relative overflow-hidden rounded-3xl bg-gradient-to-br from-brand-700 to-brand-900 text-white p-5 space-y-4 shadow-lg shadow-brand-900/20">
        <span aria-hidden="true" class="pointer-events-none absolute -top-16 -right-10 size-48 rounded-full bg-white/5"></span>
        <span aria-hidden="true" class="pointer-events-none absolute -bottom-20 -left-10 size-40 rounded-full bg-white/5"></span>
        <div class="relative">
          <div class="min-w-0">
            <h2 class="text-sm font-medium text-brand-100">{{ t('dashboard.moneyAvailable') }}</h2>
            <p class="mt-1 text-4xl font-semibold tracking-tight tabular-nums break-words"><BalanceAmount :minor="available" :currency="currency" /></p>
          </div>
        </div>
        <ul class="relative grid grid-cols-2 gap-2">
          <li v-for="account in summary.accounts" :key="account.id" class="min-w-0">
            <RouterLink
              :to="{ name: 'account-statement', params: { accountId: account.id } }"
              class="flex h-full flex-col justify-center rounded-2xl bg-brand-900/60 hover:bg-brand-900 px-3 py-2 min-h-14"
            >
              <span class="text-sm text-brand-100 truncate">{{ account.name }}</span>
              <BalanceAmount class="self-start font-semibold tabular-nums break-words" :minor="BigInt(account.balance_minor)" :currency="currency" />
            </RouterLink>
          </li>
        </ul>
      </article>

      <nav v-if="quick.length" class="grid grid-cols-4 gap-1 rounded-2xl border border-slate-200 bg-white p-2 shadow-sm" :aria-label="t('home.quickLabel')">
        <RouterLink
          v-for="item in quick"
          :key="item.label"
          :to="item.to"
          class="flex flex-col items-center gap-1.5 rounded-xl py-2 text-xs font-medium text-slate-700 hover:bg-slate-50 text-center"
        >
          <span class="size-12 rounded-2xl bg-brand-50 text-brand-700 flex items-center justify-center">
            <AppIcon :name="item.icon" class="size-6" />
          </span>
          {{ item.label }}
        </RouterLink>
      </nav>

      <!-- At most one quiet mention of Plus, and only for an owner whose shop is in real use. -->
      <PlusPromptCard v-if="role === 'owner'" :entry-count="recent.length" />

      <!-- One control, three choices: the figures below are for this stretch of time. -->
      <div class="flex gap-1 rounded-full bg-slate-200 p-1" role="group" :aria-label="t('dashboard.periodLabel')">
        <button
          v-for="key in ['today', 'week', 'month'] as const"
          :key="key"
          type="button"
          class="min-h-11 px-2 rounded-full flex-1 text-sm motion-safe:transition-colors"
          :class="period === key ? 'bg-white text-brand-800 font-semibold shadow-sm' : 'text-slate-700 hover:text-slate-900'"
          :aria-pressed="period === key"
          @click="period = key"
        >
          {{ t(`dashboard.period.${key}`) }}
        </button>
      </div>

      <div class="grid grid-cols-2 md:grid-cols-3 gap-3">
        <SummaryCard :label="t('dashboard.sales')" :minor="summary.sales_minor" :currency="currency" :locale="locale" icon="sale" tone="in" />
        <SummaryCard :label="t('dashboard.moneyReceived')" :minor="summary.money_received_minor" :currency="currency" :locale="locale" icon="payment" tone="in" />
        <SummaryCard :label="t('dashboard.operatingExpenses')" :minor="summary.operating_expenses_minor" :currency="currency" :locale="locale" icon="expense" tone="out" />
        <SummaryCard :label="t('dashboard.stockPurchases')" :minor="summary.stock_purchases_minor" :currency="currency" :locale="locale" icon="stock" tone="out" />
        <SummaryCard :label="t('dashboard.netCash')" :minor="summary.net_cash_movement_minor" :currency="currency" :locale="locale" signed icon="transfer" />
        <RouterLink :to="{ name: 'customers' }" class="block rounded-2xl">
          <SummaryCard :label="t('dashboard.customerDebts')" :minor="summary.customer_debts_minor" :currency="currency" :locale="locale" icon="people" tone="owed" opens />
        </RouterLink>
        <!-- Shown only when a customer has paid ahead. The shop holds this money but has not earned it yet. -->
        <RouterLink v-if="(summary.customer_deposits_minor ?? 0) > 0" :to="{ name: 'customers' }" class="block rounded-2xl" data-testid="home-deposits">
          <SummaryCard :label="t('dashboard.customerDeposits')" :minor="summary.customer_deposits_minor ?? 0" :currency="currency" :locale="locale" icon="cash" tone="owed" opens />
        </RouterLink>
        <!-- Spending bought on credit and not yet paid for. -->
        <RouterLink v-if="(summary.suppliers_owed_minor ?? 0) > 0" :to="{ name: 'suppliers' }" class="block rounded-2xl" data-testid="home-suppliers">
          <SummaryCard :label="t('dashboard.suppliersOwed')" :minor="summary.suppliers_owed_minor ?? 0" :currency="currency" :locale="locale" icon="stock" tone="owed" opens />
        </RouterLink>
        <!-- Shown only when the shop owes something, so shops without loans see nothing new. -->
        <RouterLink v-if="(summary.loans_owed_minor ?? 0) > 0" :to="{ name: 'loans' }" class="block rounded-2xl" data-testid="home-loans">
          <SummaryCard :label="t('dashboard.loansOwed')" :minor="summary.loans_owed_minor ?? 0" :currency="currency" :locale="locale" icon="clock" tone="out" opens />
        </RouterLink>
      </div>
      <p class="rounded-xl bg-slate-100 px-3 py-2 text-sm text-slate-700">{{ t('dashboard.profitNote') }}</p>

      <!-- Plus tools, each one tap from Home. One quiet row that swipes sideways, so Home stays clean. -->
      <section v-if="plusTools.tools.value.length > 0" class="space-y-2" data-testid="home-tools">
        <div class="flex items-center justify-between">
          <h2 class="text-base font-semibold text-slate-900">{{ t('tools.title') }}</h2>
          <RouterLink :to="{ name: 'tools' }" class="text-sm font-medium text-brand-800 underline min-h-10 flex items-center">
            {{ t('home.seeAll') }}
          </RouterLink>
        </div>
        <div class="no-scrollbar -mx-4 px-4 md:mx-0 md:px-0 flex gap-2 overflow-x-auto md:flex-wrap">
          <RouterLink
            v-for="tool in plusTools.tools.value"
            :key="tool.feature"
            :to="{ name: tool.route }"
            class="shrink-0 inline-flex items-center min-h-11 px-4 rounded-full border border-slate-200 bg-white text-sm font-medium text-slate-800 shadow-sm hover:border-brand-300 hover:bg-brand-50"
            :data-testid="`home-tool-${tool.feature}`"
          >
            {{ t(`tools.names.${tool.feature}`) }}
          </RouterLink>
        </div>
      </section>

      <div class="space-y-2">
        <div class="flex items-center justify-between">
          <h2 class="text-base font-semibold text-slate-900">{{ t('dashboard.recent') }}</h2>
          <RouterLink :to="{ name: 'daybook' }" class="text-sm font-medium text-brand-800 underline min-h-10 flex items-center">
            {{ t('home.seeAll') }}
          </RouterLink>
        </div>
        <p v-if="recent.length === 0" class="text-slate-600">{{ t('dashboard.noEntries') }}</p>
        <ul v-else class="divide-y divide-slate-200 bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
          <li v-for="row in recent" :key="row.id">
            <EntryRow :row="row" :currency="currency" />
          </li>
        </ul>
      </div>
    </template>
    <p v-else-if="!error" class="text-slate-600">{{ t('app.loading') }}</p>
  </section>
</template>
