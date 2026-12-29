<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import { getDaybook, getDaybookDays, type DaybookCursor, type DaybookDay, type DaybookRow } from '@/features/daybook/api'
import { formatMoney } from '@/utils/money'
import { useBusinessStore } from '@/stores/business'
import { useSyncStore } from '@/stores/sync'
import { friendlyDate } from '@/utils/dates'
import EntryRow from '@/features/daybook/EntryRow.vue'
import { canUndo, undoSaved, type UndoTarget } from '@/features/sales/undo'
import { errorKey } from '@/utils/errorMessage'

const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const sync = useSyncStore()
const rows = ref<DaybookRow[]>([])
const cursor = ref<DaybookCursor | null>(null)
const days = ref<Record<string, DaybookDay>>({})
const error = ref<string | null>(null)
const banner = ref('')
const currency = computed(() => business.current?.currency_code ?? 'GHS')

const savedMessage = computed(() => {
  if (banner.value) return banner.value
  if (route.query.saved === 'sale') return t('sale.saved')
  if (route.query.saved === 'expense') return t('expense.saved')
  if (route.query.saved === 'offline') return t('sync.savedOnDevice')
  return ''
})

// Straight after a sale is saved, the note offers Undo to the people who may reverse an entry.
const undoTarget = computed<UndoTarget | null>(() => {
  const { tx, op } = route.query
  if (typeof tx === 'string' && /^[0-9a-f-]{36}$/i.test(tx)) return { transactionId: tx }
  if (typeof op === 'string' && /^[0-9a-f-]{36}$/i.test(op)) return { clientOperationId: op }
  return null
})
const undoing = ref(false)
const undone = ref(false)
const showUndo = computed(() => !!undoTarget.value && !undone.value && !banner.value && canUndo(business.current?.role))

async function undo() {
  const id = business.current?.id
  if (!id || !undoTarget.value || undoing.value) return
  undoing.value = true
  error.value = null
  try {
    await undoSaved(id, undoTarget.value, t('easy.undoReason'))
    undone.value = true
    banner.value = t('easy.undone')
    await loadFirst()
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    undoing.value = false
  }
}

/** Rows arrive newest first; consecutive rows of one business date share a heading. */
const groups = computed(() => {
  const out: { date: string; rows: DaybookRow[] }[] = []
  for (const row of rows.value) {
    const last = out.at(-1)
    if (last && last.date === row.business_date) last.rows.push(row)
    else out.push({ date: row.business_date, rows: [row] })
  }
  return out
})

/** The totals for the days these rows fall on. They arrive after the list, so the list never waits for them. */
async function loadDays(businessId: string, list: DaybookRow[]) {
  const newest = list[0]?.business_date
  const oldest = list.at(-1)?.business_date
  if (!newest || !oldest) return
  const found = await getDaybookDays(businessId, oldest, newest)
  if (business.current?.id === businessId) days.value = { ...days.value, ...found }
}

const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)

async function loadFirst() {
  const id = business.current?.id
  if (!id) return
  error.value = null
  try {
    const page = await getDaybook({ businessId: id })
    rows.value = page.rows
    cursor.value = page.nextCursor
    void loadDays(id, page.rows)
  } catch {
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
  }
}

async function loadMore() {
  const id = business.current?.id
  if (!id || !cursor.value) return
  try {
    const page = await getDaybook({ businessId: id, cursor: cursor.value })
    rows.value = [...rows.value, ...page.rows]
    cursor.value = page.nextCursor
    void loadDays(id, page.rows)
  } catch {
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
  }
}

watch(() => business.current?.id, () => void loadFirst(), { immediate: true })

// Entries saved on this phone are also sent by the app itself (see SyncReminder); show them when they land.
watch(
  () => sync.syncing,
  (now, before) => {
    if (before && !now) void loadFirst()
  },
)

async function syncNow() {
  const report = await sync.syncNow()
  banner.value = report.needsAttention > 0 ? t('sync.needsAttention') : t('sync.synced')
  await loadFirst()
}

const dayLabel = (iso: string) =>
  friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)
useFeatureUsage('daybook')
</script>

<template>
  <PageHeader :title="t('daybook.title')">
    <template #actions>
      <AppButton type="button" variant="secondary" :loading="sync.syncing" @click="syncNow">{{ t('nav.sync') }}</AppButton>
    </template>
  </PageHeader>
  <section class="p-4 md:p-6 space-y-3 max-w-4xl mx-auto">
    <!-- On a phone Customers has no tab of its own; it is reached from here (computers keep it in the side menu). -->
    <RouterLink
      :to="{ name: 'customers' }"
      class="md:hidden flex items-center gap-3 rounded-2xl border border-slate-200 bg-white px-4 py-3 min-h-14 hover:bg-slate-50"
      data-testid="daybook-customers"
    >
      <AppIcon name="people" class="size-6 shrink-0 text-brand-700" />
      <span class="flex-1 min-w-0">
        <span class="block font-semibold text-slate-900">{{ t('nav.customers') }}</span>
        <span class="block text-sm text-slate-600">{{ t('nav.customersHint') }}</span>
      </span>
      <svg viewBox="0 0 24 24" class="size-4 shrink-0 text-slate-400" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
        <path d="M9 5l7 7-7 7" />
      </svg>
    </RouterLink>
    <AppAlert v-if="savedMessage" kind="success">
      <span class="flex flex-wrap items-center justify-between gap-2">
        <span>{{ savedMessage }}</span>
        <button
          v-if="showUndo"
          type="button"
          class="min-h-11 px-3 rounded-lg border border-emerald-800 font-semibold disabled:opacity-60"
          :disabled="undoing"
          data-testid="undo"
          @click="undo"
        >
          {{ t('easy.undo') }}
        </button>
      </span>
    </AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="!error && rows.length === 0" class="text-slate-600">{{ t('daybook.empty') }}</p>
    <div v-for="group in groups" :key="group.date" class="space-y-2">
      <h2 class="text-sm font-semibold text-slate-600 px-1 pt-1">{{ dayLabel(group.date) }}</h2>
      <dl v-if="days[group.date]" class="grid grid-cols-3 gap-2 rounded-xl bg-slate-100 px-3 py-2 text-xs" data-testid="day-totals">
        <div>
          <dt class="text-slate-600">{{ t('daybook.moneyIn') }}</dt>
          <dd class="text-sm font-semibold tabular-nums text-emerald-800 break-words">{{ money(days[group.date]!.in_minor) }}</dd>
        </div>
        <div>
          <dt class="text-slate-600">{{ t('daybook.moneyOut') }}</dt>
          <dd class="text-sm font-semibold tabular-nums text-slate-900 break-words">{{ money(days[group.date]!.out_minor) }}</dd>
        </div>
        <div class="text-right">
          <dt class="text-slate-600">{{ t('daybook.cashAtClose') }}</dt>
          <dd class="text-sm font-semibold tabular-nums text-slate-900 break-words">{{ money(days[group.date]!.close_minor) }}</dd>
        </div>
      </dl>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="row in group.rows" :key="row.id">
          <EntryRow :row="row" :currency="currency" />
        </li>
      </ul>
    </div>
    <AppButton v-if="cursor" type="button" variant="secondary" block @click="loadMore">{{ t('daybook.more') }}</AppButton>
  </section>
</template>
