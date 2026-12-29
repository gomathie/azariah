<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { listAccountBalances, type AccountBalance } from '@/features/accounts/api'
import { adjustCount, closeDay, daySummary, type DaySummary } from '@/features/tools/api'
import { dayName, useToolData } from '@/features/tools/useToolData'
import { useBusinessStore } from '@/stores/business'
import { addDays } from '@/utils/dates'

/**
 * The shop's day. Anyone who works in the shop counts the money at closing; the owner or manager reads what
 * was entered, by whom, what was undone and whether the count matched. Staff are not shown what the books
 * expect, so the count is a real count.
 */
const { t, locale } = useI18n()
const date = ref<string | null>(null)
const store = useBusinessStore()
const isManager = () => store.current?.role === 'owner' || store.current?.role === 'manager'
const { data, error, loading, load, run, business, currency, minorUnit, money, manages } = useToolData<DaySummary | null>(
  async (id) => (isManager() ? daySummary(id, date.value) : null),
)

const accounts = ref<AccountBalance[]>([])
const accountId = ref('')
const counted = ref<bigint | null>(null)
const note = ref('')
const saving = ref(false)
const result = ref<{ difference_minor: number } | null>(null)

/** Settles when the shop's accounts have arrived, or could not be fetched. */
let accountsReady: Promise<void> = Promise.resolve()

onMounted(() => {
  const id = business.current?.id
  if (!id) return
  accountsReady = (async () => {
    try {
      accounts.value = await listAccountBalances(id)
      accountId.value = (accounts.value.find((a) => a.type === 'cash') ?? accounts.value[0])?.id ?? ''
    } catch {
      accounts.value = []
    }
  })()
})

const accountOptions = computed(() => accounts.value.map((a) => ({ value: a.id, label: a.name })))
const entryKind = (kind: string) => t(`daybook.kinds.${kind}`)
const time = (iso: string) => new Intl.DateTimeFormat(locale.value, { hour: 'numeric', minute: '2-digit' }).format(new Date(iso))

async function go(days: number) {
  if (!data.value) return
  date.value = addDays(data.value.date, days)
  await load()
}

async function saveCount() {
  if (counted.value === null || saving.value) return
  // Save tapped before the accounts arrived used to do nothing. It waits for them now.
  saving.value = true
  result.value = null
  if (!accountId.value) await accountsReady
  if (!accountId.value) {
    saving.value = false
    error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  const amount = counted.value
  let answer: { difference_minor: number } | null = null
  const ok = await run(async (id) => {
    answer = await closeDay(id, accountId.value, amount, note.value.trim() || null)
  })
  saving.value = false
  if (!ok) return
  result.value = answer
  counted.value = null
  note.value = ''
  if (manages.value) await load()
}

const adjusting = ref(false)
async function writeDown(countId: string) {
  const reason = window.prompt(t('tools.day.reason'))?.trim()
  if (!reason || adjusting.value) return
  adjusting.value = true
  const ok = await run((id) => adjustCount(id, countId, reason.slice(0, 200)))
  adjusting.value = false
  if (ok) await load()
}

/** A short message the person closing can send to the owner. */
const shareText = computed(() => {
  const d = data.value
  if (!d) return ''
  return [
    t('tools.day.shareTitle', { shop: business.current?.name ?? '', date: dayName(d.date, locale.value) }),
    t('tools.day.shareSales', { amount: money(d.sales_minor), n: d.sales_count }),
    t('tools.day.shareReceived', { amount: money(d.received_minor) }),
    t('tools.day.shareSpent', { amount: money(d.spent_minor) }),
    ...d.counts.map((c) => t('tools.day.shareCount', { account: c.account, counted: money(c.counted_minor), expected: money(c.expected_minor) })),
  ].join('\n')
})
const shareHref = computed(() => `https://wa.me/?text=${encodeURIComponent(shareText.value)}`)
useFeatureUsage('oversight')
</script>

<template>
  <PageHeader :title="t('tools.names.oversight')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <template v-if="manages && data">
      <div class="flex items-center justify-between gap-2">
        <AppButton variant="secondary" data-testid="day-before" @click="go(-1)">‹ {{ t('tools.day.before') }}</AppButton>
        <p class="font-semibold text-slate-900 text-center" data-testid="day-date">{{ data.is_today ? t('app.today') : dayName(data.date, locale) }}</p>
        <AppButton variant="secondary" :disabled="data.is_today" @click="go(1)">{{ t('tools.day.after') }} ›</AppButton>
      </div>

      <dl class="grid grid-cols-1 sm:grid-cols-3 gap-3">
        <div class="rounded-xl border border-slate-200 bg-white p-4">
          <dt class="text-sm text-slate-600">{{ t('tools.day.sales', { n: data.sales_count }, data.sales_count) }}</dt>
          <dd class="text-xl font-semibold tabular-nums text-slate-900" data-testid="day-sales">{{ money(data.sales_minor) }}</dd>
        </div>
        <div class="rounded-xl border border-slate-200 bg-white p-4">
          <dt class="text-sm text-slate-600">{{ t('tools.day.received') }}</dt>
          <dd class="text-xl font-semibold tabular-nums text-slate-900">{{ money(data.received_minor) }}</dd>
        </div>
        <div class="rounded-xl border border-slate-200 bg-white p-4">
          <dt class="text-sm text-slate-600">{{ t('tools.day.spent', { n: data.spent_count }, data.spent_count) }}</dt>
          <dd class="text-xl font-semibold tabular-nums text-slate-900">{{ money(data.spent_minor) }}</dd>
        </div>
      </dl>
    </template>

    <!-- Count the money: everyone who works in the shop. The count is of the money now, so it shows on today only. -->
    <form v-if="!manages || !data || data.is_today" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="day-count" @submit.prevent="saveCount">
      <p class="font-semibold text-slate-900">{{ t('tools.day.countTitle') }}</p>
      <p class="text-sm text-slate-600">{{ t('tools.day.countHint') }}</p>
      <AppSelect v-if="accountOptions.length > 1" v-model="accountId" :label="t('tools.day.account')" :options="accountOptions" />
      <MoneyInput v-model="counted" :label="t('tools.day.counted')" :currency="currency" :minor-unit="minorUnit" />
      <AppInput v-model="note" :label="t('tools.day.note')" :maxlength="200" />
      <AppButton type="submit" block :loading="saving" :disabled="counted === null">{{ t('tools.day.saveCount') }}</AppButton>
      <template v-if="result">
        <AppAlert v-if="!manages" kind="success">{{ t('tools.day.countSaved') }}</AppAlert>
        <AppAlert v-else-if="result.difference_minor === 0" kind="success">{{ t('tools.day.matches') }}</AppAlert>
        <AppAlert v-else-if="result.difference_minor < 0" kind="warning">{{ t('tools.day.short', { amount: money(-result.difference_minor) }) }}</AppAlert>
        <AppAlert v-else kind="warning">{{ t('tools.day.over', { amount: money(result.difference_minor) }) }}</AppAlert>
      </template>
    </form>

    <p v-if="!manages" class="text-sm text-slate-600">{{ t('tools.day.ownerOnly') }}</p>
    <p v-if="manages && loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="manages && data">
      <div class="rounded-xl border border-slate-200 bg-white p-4 space-y-2">
        <h2 class="font-semibold text-slate-900">{{ t('tools.day.counts') }}</h2>
        <p v-if="data.counts.length === 0" class="text-slate-600">{{ t('tools.day.noCounts') }}</p>
        <ul v-else class="space-y-2">
          <li v-for="(c, i) in data.counts" :key="i" class="text-sm" data-testid="day-count-line">
            <p class="font-medium text-slate-900">{{ c.account }} · {{ c.by ?? t('tools.someone') }} · {{ time(c.at) }}</p>
            <p class="text-slate-600">{{ t('tools.day.countLine', { counted: money(c.counted_minor), expected: money(c.expected_minor) }) }}</p>
            <p v-if="c.difference_minor < 0" class="font-semibold text-rose-800">{{ t('tools.day.short', { amount: money(-c.difference_minor) }) }}</p>
            <p v-else-if="c.difference_minor > 0" class="font-semibold text-amber-900">{{ t('tools.day.over', { amount: money(c.difference_minor) }) }}</p>
            <p v-else class="font-semibold text-emerald-800">{{ t('tools.day.matches') }}</p>
            <p v-if="c.note" class="text-slate-600 break-words">{{ c.note }}</p>
            <p v-if="c.adjusted" class="text-slate-600">{{ t('tools.day.writtenDown') }}</p>
            <AppButton v-else-if="c.id && c.difference_minor !== 0" type="button" variant="secondary" :disabled="adjusting" data-testid="write-down" @click="writeDown(c.id)">
              {{ t('tools.day.writeDown') }}
            </AppButton>
          </li>
        </ul>
      </div>

      <div class="rounded-xl border bg-white p-4 space-y-2" :class="data.undone.length ? 'border-amber-300' : 'border-slate-200'">
        <h2 class="font-semibold text-slate-900">{{ t('tools.day.undone') }}</h2>
        <p v-if="data.undone.length === 0" class="text-slate-600">{{ t('tools.day.noUndone') }}</p>
        <ul v-else class="space-y-1">
          <li v-for="(u, i) in data.undone" :key="i" class="text-sm text-slate-900" data-testid="day-undone-line">
            {{ t('tools.day.undoneLine', { who: u.by ?? t('tools.someone'), kind: entryKind(u.kind), amount: money(u.amount_minor), time: time(u.at) }) }}
          </li>
        </ul>
      </div>

      <div class="rounded-xl border border-slate-200 bg-white p-4 space-y-2">
        <h2 class="font-semibold text-slate-900">{{ t('tools.day.people') }}</h2>
        <p v-if="data.people.length === 0" class="text-slate-600">{{ t('tools.day.noEntries') }}</p>
        <ul v-else class="space-y-1">
          <li v-for="(p, i) in data.people" :key="i" class="flex justify-between gap-3 text-sm text-slate-900">
            <span class="truncate">{{ p.name ?? t('tools.someone') }}</span>
            <span class="tabular-nums">{{ t('tools.day.entries', { n: p.entries }, p.entries) }}</span>
          </li>
        </ul>
      </div>

      <a :href="shareHref" target="_blank" rel="noopener" class="btn btn-secondary w-full">
        {{ t('tools.day.share') }}
      </a>
    </template>
  </section>
</template>
