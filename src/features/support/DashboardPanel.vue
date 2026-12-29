<script setup lang="ts">
/**
 * The first screen of the admin console: what needs a person, four headline figures with their
 * direction, the last 30 days, and the newest shops. Counts, dates and names only (ADR-011).
 */
import { computed, onMounted, ref } from 'vue'
import { RouterLink, type RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import { getDashboard, getUsageSummary, type AdminDashboard, type UsageSummary } from '@/features/support/api'
import Sparkline from '@/features/support/ui/SparkLine.vue'
import StatTile from '@/features/support/ui/StatTile.vue'
import StatusPill from '@/components/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'
import { dateLocale } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const data = ref<AdminDashboard | null>(null)
const error = ref<string | null>(null)
const usage = ref<UsageSummary | null>(null)

const number = (n: number) => new Intl.NumberFormat(locale.value).format(n)
const day = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short' }).format(new Date(iso))
const to = (query: Record<string, string>): RouteLocationRaw => ({ name: 'support-console', query })
const sum = (values: number[]) => values.reduce((a, b) => a + b, 0)

/** "+3 on last week" or "2 fewer than last week"; nothing when the two weeks were the same. */
function against(now: number, before: number): { delta: number; text?: string } {
  const delta = now - before
  if (delta === 0) return { delta }
  return { delta, text: t(delta > 0 ? 'support.dash.moreThanLastWeek' : 'support.dash.fewerThanLastWeek', { n: number(Math.abs(delta)) }) }
}

interface Attention {
  key: string
  text: string
  to: RouteLocationRaw
}
const attention = computed<Attention[]>(() => {
  const d = data.value
  if (!d) return []
  const list: Attention[] = []
  if (d.attention.not_started_count > 0)
    list.push({ key: 'notStarted', text: t('support.dash.notStarted', { n: number(d.attention.not_started_count) }, d.attention.not_started_count), to: to({ section: 'shops', activity: 'never' }) })
  if (d.attention.no_shop_count > 0)
    list.push({ key: 'noShop', text: t('support.dash.noShop', { n: number(d.attention.no_shop_count) }, d.attention.no_shop_count), to: to({ section: 'accounts', filter: 'no_shop' }) })
  if (d.money && d.money.pending_over_1d > 0)
    list.push({ key: 'pending', text: t('support.dash.pending', { n: number(d.money.pending_over_1d) }, d.money.pending_over_1d), to: to({ section: 'payments' }) })
  if (d.money && d.money.plus_ending_7d > 0)
    list.push({ key: 'ending', text: t('support.dash.ending', { n: number(d.money.plus_ending_7d) }, d.money.plus_ending_7d), to: to({ section: 'shops', plan: 'plus' }) })
  return list
})

const collected = computed(() => {
  const rows = data.value?.money?.collected_30d ?? []
  if (rows.length === 0) return formatMoney(0n, 'GHS', locale.value)
  return rows.map((row) => formatMoney(BigInt(row.amount_minor), row.currency_code, locale.value)).join(' + ')
})

onMounted(async () => {
  void getUsageSummary(30).then((summary) => { usage.value = summary }).catch(() => {})
  try {
    data.value = await getDashboard()
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
  }
})
</script>

<template>
  <section class="space-y-6" aria-labelledby="overview-title">
    <h2 id="overview-title" class="sr-only">{{ t('support.overview') }}</h2>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="!data && !error" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <section v-if="attention.length" data-testid="needs-attention" class="rounded-2xl border border-amber-300 bg-amber-50 p-4 space-y-2">
        <h3 class="font-semibold text-slate-900">{{ t('support.dash.attention') }}</h3>
        <ul class="space-y-1">
          <li v-for="item in attention" :key="item.key">
            <RouterLink :to="item.to" class="min-h-11 flex items-center justify-between gap-3 rounded-lg px-2 -mx-2 hover:bg-amber-100 text-slate-900">
              <span>{{ item.text }}</span>
              <span class="text-sm font-semibold text-brand-800 underline whitespace-nowrap">{{ t('support.dash.see') }}</span>
            </RouterLink>
          </li>
        </ul>
      </section>

      <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <StatTile
          :label="t('support.dash.shops')"
          :value="number(data.shops.total)"
          :delta="against(data.shops.new_7d, data.shops.new_prev_7d).delta"
          :delta-text="against(data.shops.new_7d, data.shops.new_prev_7d).text"
          :hint="t('support.dash.newThisWeek', { n: number(data.shops.new_7d) })"
          :to="to({ section: 'shops' })"
        />
        <StatTile
          :label="t('support.dash.active')"
          :value="number(data.shops.active)"
          tone="good"
          :hint="t('support.dash.activeHint')"
          :to="to({ section: 'shops', activity: 'active' })"
        >
          <Sparkline :values="data.series.active_shops" :label="t('support.dash.activeLine')" />
        </StatTile>
        <StatTile
          :label="t('support.dash.accounts')"
          :value="number(data.accounts.total)"
          :delta="against(data.accounts.new_7d, data.accounts.new_prev_7d).delta"
          :delta-text="against(data.accounts.new_7d, data.accounts.new_prev_7d).text"
          :hint="t('support.dash.newThisWeek', { n: number(data.accounts.new_7d) })"
          :to="to({ section: 'accounts' })"
        />
        <StatTile
          v-if="data.money"
          data-testid="tile-money"
          :label="t('support.dash.collected')"
          :value="collected"
          :hint="t('support.dash.collectedHint', { paid: number(data.money.paid_30d), plus: number(data.money.plus_active) })"
          :to="to({ section: 'payments' })"
        />
        <StatTile
          v-else
          :label="t('support.dash.payments')"
          :value="data.payments_on ? t('support.dash.on') : t('support.dash.off')"
          :hint="data.payments_on ? t('support.dash.paymentsOnHint') : t('support.dash.paymentsOffHint')"
        />
      </div>

      <section v-if="usage" class="rounded-2xl border border-slate-200 bg-white p-4 space-y-4" aria-labelledby="usage-title">
        <div class="flex flex-wrap items-baseline justify-between gap-2">
          <h3 id="usage-title" class="font-semibold text-slate-900">{{ t('support.usage.title') }}</h3>
          <p class="text-sm text-slate-600">{{ t('support.usage.period', { days: usage.days }) }}</p>
        </div>
        <div class="grid gap-3 sm:grid-cols-3">
          <div class="rounded-xl bg-slate-50 p-3">
            <p class="text-sm text-slate-600">{{ t('support.usage.topFeature') }}</p>
            <p class="mt-1 font-semibold text-slate-900">{{ usage.top_feature ? usage.top_feature.key.replaceAll('_', ' ') : t('support.usage.noData') }}</p>
            <p class="text-sm text-slate-600">{{ number(usage.top_feature?.uses ?? 0) }} {{ t('support.usage.featureUses') }}</p>
          </div>
          <div class="rounded-xl bg-slate-50 p-3">
            <p class="text-sm text-slate-600">{{ t('support.usage.topGame') }}</p>
            <p class="mt-1 font-semibold text-slate-900">{{ usage.top_game ? usage.top_game.key.replaceAll('_', ' ') : t('support.usage.noData') }}</p>
            <p class="text-sm text-slate-600">{{ number(usage.top_game?.plays ?? 0) }} {{ t('support.usage.gamePlays') }}</p>
          </div>
          <div class="rounded-xl bg-slate-50 p-3">
            <p class="text-sm text-slate-600">{{ t('support.usage.activeShops') }}</p>
            <p class="mt-1 text-2xl font-semibold tabular-nums text-slate-900">{{ number(usage.active_shops) }}</p>
            <p class="text-sm text-slate-600">{{ t('support.usage.activeShopsHint') }}</p>
          </div>
        </div>
        <div class="grid gap-4 md:grid-cols-2">
          <div>
            <h4 class="mb-2 text-sm font-semibold text-slate-900">{{ t('support.usage.features') }}</h4>
            <p v-if="!usage.features.length" class="text-sm text-slate-600">{{ t('support.usage.noData') }}</p>
            <ol v-else class="space-y-1 text-sm">
              <li v-for="item in usage.features.slice(0, 5)" :key="item.key" class="flex justify-between gap-3">
                <span class="capitalize">{{ item.key.replaceAll('_', ' ') }}</span><span class="tabular-nums">{{ number(item.uses ?? 0) }} · {{ number(item.shops) }} {{ t('support.usage.shops') }}</span>
              </li>
            </ol>
          </div>
          <div>
            <h4 class="mb-2 text-sm font-semibold text-slate-900">{{ t('support.usage.games') }}</h4>
            <p v-if="!usage.games.length" class="text-sm text-slate-600">{{ t('support.usage.noData') }}</p>
            <ol v-else class="space-y-1 text-sm">
              <li v-for="item in usage.games" :key="item.key" class="flex justify-between gap-3">
                <span class="capitalize">{{ item.key.replaceAll('_', ' ') }}</span><span class="tabular-nums">{{ number(item.plays ?? 0) }} · {{ number(item.shops) }} {{ t('support.usage.shops') }}</span>
              </li>
            </ol>
          </div>
        </div>
      </section>

      <div class="grid lg:grid-cols-2 gap-4">
        <section class="rounded-2xl border border-slate-200 bg-white p-4 space-y-2">
          <div class="flex items-baseline justify-between gap-3">
            <h3 class="font-semibold text-slate-900">{{ t('support.dash.newShops30') }}</h3>
            <span class="text-2xl font-semibold tabular-nums text-slate-900">{{ number(sum(data.series.new_shops)) }}</span>
          </div>
          <Sparkline :values="data.series.new_shops" :label="t('support.dash.newShopsLine')" class="!h-16" />
          <p class="flex justify-between text-xs text-slate-600">
            <span>{{ day(data.series.days[0] ?? '') }}</span>
            <span>{{ t('app.today') }}</span>
          </p>
        </section>

        <section class="rounded-2xl border border-slate-200 bg-white p-4 space-y-2">
          <h3 class="font-semibold text-slate-900">{{ t('support.dash.newest') }}</h3>
          <p v-if="data.recent_shops.length === 0" class="text-slate-600">{{ t('support.none') }}</p>
          <ul v-else class="divide-y divide-slate-200">
            <li v-for="shop in data.recent_shops" :key="shop.id">
              <RouterLink :to="to({ section: 'shops', q: shop.name })" class="min-h-12 py-2 flex items-center justify-between gap-3 hover:bg-slate-50 rounded-lg px-2 -mx-2">
                <span class="min-w-0">
                  <span class="block font-medium text-slate-900 truncate">{{ shop.name }}</span>
                  <span class="block text-sm text-slate-600">{{ day(shop.created_at) }}</span>
                </span>
                <StatusPill :tone="shop.activity === 'active' ? 'good' : shop.activity === 'quiet' ? 'warn' : 'quiet'">
                  {{ t(`support.activity.${shop.activity}`) }}
                </StatusPill>
              </RouterLink>
            </li>
          </ul>
        </section>
      </div>

      <p class="text-sm text-slate-600">
        {{ t('support.dash.small', { suspended: number(data.shops.suspended), quiet: number(data.shops.quiet), never: number(data.shops.never), team: number(data.team) }) }}
        · {{ data.payments_on ? t('support.dash.paymentsOnHint') : t('support.dash.paymentsOffHint') }}
      </p>
    </template>
  </section>
</template>
