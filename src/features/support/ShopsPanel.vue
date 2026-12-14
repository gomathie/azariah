<script setup lang="ts">
/**
 * The shop directory: search, filter, and one row per shop. A row opens the drawer, where the
 * actions live. Search and filters are kept in the address, so links from the dashboard and the
 * Back button work.
 */
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import ShopDrawer from '@/features/support/ShopDrawer.vue'
import BulkDeleteShops from '@/features/support/BulkDeleteShops.vue'
import DuplicateShops from '@/features/support/DuplicateShops.vue'
import { activityOf, getBillingSettings, searchShops, type DirectoryShopRow, type ShopActivity, type ShopFilters } from '@/features/support/api'
import FilterChips from '@/features/support/ui/FilterChips.vue'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { dateLocale, friendlyDate } from '@/utils/dates'

const PAGE = 25
const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const business = useBusinessStore()

const one = <T extends string>(value: unknown, allowed: readonly T[]): T | null =>
  typeof value === 'string' && (allowed as readonly string[]).includes(value) ? (value as T) : null

const term = ref(typeof route.query.q === 'string' ? route.query.q : '')
const status = computed(() => one(route.query.status, ['active', 'suspended'] as const))
const plan = computed(() => one(route.query.plan, ['plus', 'free'] as const))
const activity = computed(() => one(route.query.activity, ['active', 'quiet', 'never'] as const))
const openId = computed(() => (typeof route.query.shop === 'string' ? route.query.shop : null))

const shops = ref<DirectoryShopRow[]>([])
const total = ref<number | null>(null)
const hasMore = ref(false)
const loading = ref(false)
const error = ref<string | null>(null)
const done = ref<string | null>(null)
const generalOn = ref(false)
const opened = computed(() => shops.value.find((shop) => shop.id === openId.value) ?? null)
// Choosing several shops to delete (superadmin only). A tap on a row then ticks it instead of opening it.
const selecting = ref(false)
const picked = ref<string[]>([])
const confirming = ref(false)
const isPicked = (id: string) => picked.value.includes(id)
function rowTap(id: string) {
  if (!selecting.value) return setQuery({ shop: id })
  picked.value = isPicked(id) ? picked.value.filter((x) => x !== id) : [...picked.value, id]
}
function stopSelecting() {
  selecting.value = false
  picked.value = []
  confirming.value = false
}

const message = (e: unknown) =>
  e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
const entryDay = (iso: string | null) =>
  iso ? friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }) : t('support.never')
const shortDay = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short', year: 'numeric' }).format(new Date(iso))
const kindKnown = ['retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other']
const kind = (shop: DirectoryShopRow) => (kindKnown.includes(shop.business_type) ? t(`onboarding.types.${shop.business_type}`) : shop.business_type)
const hasPlus = (shop: DirectoryShopRow) =>
  shop.plus_mode === 'on' || (shop.plus_mode !== 'off' && !!shop.plus_until && new Date(shop.plus_until) > new Date())
const tone = (a: ShopActivity) => (a === 'active' ? 'good' : a === 'quiet' ? 'warn' : 'quiet')

/** Change the address; the watcher below reloads the list. Empty values are dropped. */
function setQuery(change: Record<string, string | null>, replace = false) {
  const query: Record<string, string> = { section: 'shops' }
  const next = { q: term.value.trim() || null, status: status.value, plan: plan.value, activity: activity.value, shop: openId.value, ...change }
  for (const [key, value] of Object.entries(next)) if (value) query[key] = value
  void router[replace ? 'replace' : 'push']({ name: 'support-console', query })
}

// Only the newest request may fill the list. A slow answer to an earlier search or filter used to land after a
// newer one and put old rows back, so a shop just suspended could show as open again.
let newest = 0

async function load(reset: boolean) {
  const mine = ++newest
  loading.value = true
  error.value = null
  try {
    const filters: ShopFilters = {}
    if (status.value) filters.status = status.value
    if (plan.value) filters.plan = plan.value
    if (activity.value) filters.activity = activity.value
    const before = reset ? null : (shops.value.at(-1)?.created_at ?? null)
    const search = typeof route.query.q === 'string' && route.query.q.trim() ? route.query.q.trim() : null
    const page = await searchShops(search, filters, before)
    if (mine !== newest) return
    shops.value = reset ? page.rows : [...shops.value, ...page.rows]
    total.value = page.total
    hasMore.value = page.rows.length === PAGE
  } catch (e) {
    if (mine === newest) error.value = message(e)
  } finally {
    if (mine === newest) loading.value = false
  }
}

function replaceShop(next: DirectoryShopRow) {
  shops.value = shops.value.map((shop) => (shop.id === next.id ? next : shop))
  // A list still on its way was asked for before this change and would put the old row back. Ask again.
  if (loading.value) void load(true)
}

function shopDeleted(id: string) {
  const gone = shops.value.find((shop) => shop.id === id)
  shops.value = shops.value.filter((shop) => shop.id !== id)
  if (total.value !== null) total.value = Math.max(0, total.value - 1)
  done.value = t('support.deleteShop.done', { name: gone?.name ?? '' })
  setQuery({ shop: null })
  if (loading.value) void load(true)
}

function shopsDeleted(ids: string[]) {
  shops.value = shops.value.filter((shop) => !ids.includes(shop.id))
  if (total.value !== null) total.value = Math.max(0, total.value - ids.length)
  done.value = t('support.bulk.done', { n: ids.length }, ids.length)
  stopSelecting()
  if (loading.value) void load(true)
}

// Everything but the open drawer decides what the list holds.
watch(
  () => [route.query.q, route.query.status, route.query.plan, route.query.activity],
  () => {
    term.value = typeof route.query.q === 'string' ? route.query.q : ''
    void load(true)
  },
)

onMounted(() => {
  void load(true)
  // Only an admin with the billing right sees the payment switch, and only they may read the general one.
  if (business.can('billing'))
    getBillingSettings()
      .then((s) => (generalOn.value = s.payments_on))
      .catch(() => undefined)
})
</script>

<template>
  <section class="space-y-4" aria-labelledby="shops-title">
    <h2 id="shops-title" class="sr-only">{{ t('support.shops') }}</h2>
    <form class="flex gap-2 items-end" role="search" @submit.prevent="setQuery({ q: term.trim() || null, shop: null })">
      <div class="flex-1">
        <AppInput v-model="term" :label="t('support.search')" inputmode="search" autocomplete="off" />
      </div>
      <AppButton type="submit" :loading="loading">{{ t('support.searchAction') }}</AppButton>
    </form>

    <div class="space-y-2">
      <FilterChips
        :model-value="activity"
        :label="t('support.filters.activity')"
        :options="[
          { value: 'active', label: t('support.activity.active') },
          { value: 'quiet', label: t('support.activity.quiet') },
          { value: 'never', label: t('support.activity.never') },
        ]"
        @update:model-value="setQuery({ activity: $event, shop: null })"
      />
      <FilterChips
        :model-value="plan"
        :label="t('support.filters.plan')"
        :options="[
          { value: 'plus', label: t('support.filters.plus') },
          { value: 'free', label: t('support.filters.free') },
        ]"
        @update:model-value="setQuery({ plan: $event, shop: null })"
      />
      <FilterChips
        :model-value="status"
        :label="t('support.filters.status')"
        :options="[
          { value: 'active', label: t('support.filters.open') },
          { value: 'suspended', label: t('support.statusSuspended') },
        ]"
        @update:model-value="setQuery({ status: $event, shop: null })"
      />
    </div>

    <DuplicateShops @deleted="shopsDeleted" />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="done" kind="success" data-testid="shop-deleted">{{ done }}</AppAlert>
    <div class="flex items-center justify-between gap-3">
      <p v-if="total !== null" class="text-sm text-slate-600" role="status" data-testid="shop-count">
        {{ t('support.shopCount', { n: total }, total) }}
      </p>
      <button
        v-if="business.superAdmin && shops.length"
        type="button"
        class="text-sm font-medium text-brand-800 underline min-h-11"
        data-testid="shops-select"
        @click="selecting ? stopSelecting() : (selecting = true)"
      >
        {{ selecting ? t('app.cancel') : t('support.bulk.select') }}
      </button>
    </div>
    <p v-if="!loading && !error && shops.length === 0" class="text-slate-600">{{ t('support.none') }}</p>

    <!-- Computer: a table. Each name is a button that opens the shop's panel. -->
    <div v-if="shops.length" class="hidden md:block rounded-xl border border-slate-200 bg-white overflow-hidden">
      <table class="w-full text-sm">
        <thead class="bg-slate-50 text-left text-slate-600">
          <tr>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.cols.shop') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.cols.kind') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.cols.activity') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.cols.plus') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.cols.signedUp') }}</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-200">
          <tr v-for="shop in shops" :key="shop.id" class="hover:bg-slate-50">
            <th scope="row" class="px-4 py-2 text-left font-normal max-w-xs">
              <button type="button" class="text-left min-h-11 w-full flex items-center gap-3" :aria-pressed="selecting ? isPicked(shop.id) : undefined" @click="rowTap(shop.id)">
                <span v-if="selecting" aria-hidden="true" class="size-5 shrink-0 rounded border-2 flex items-center justify-center text-xs font-bold" :class="isPicked(shop.id) ? 'bg-red-700 border-red-700 text-white' : 'border-slate-400 bg-white'">{{ isPicked(shop.id) ? '✓' : '' }}</span>
                <span class="min-w-0">
                <span class="block font-semibold text-brand-800 underline truncate">{{ shop.name }}</span>
                <span class="block text-slate-600 truncate">{{ shop.owner_email ?? '—' }}</span>
                </span>
              </button>
            </th>
            <td class="px-4 py-2 text-slate-900">{{ kind(shop) }}</td>
            <td class="px-4 py-2">
              <StatusPill v-if="shop.status === 'suspended'" tone="bad">{{ t('support.statusSuspended') }}</StatusPill>
              <StatusPill v-else :tone="tone(activityOf(shop))">{{ t(`support.activity.${activityOf(shop)}`) }}</StatusPill>
              <span class="block text-slate-600 mt-1">{{ entryDay(shop.last_entry_date) }}</span>
            </td>
            <td class="px-4 py-2 text-slate-900">{{ hasPlus(shop) && shop.plus_until ? shortDay(shop.plus_until) : '—' }}</td>
            <td class="px-4 py-2 text-slate-900 whitespace-nowrap">{{ shortDay(shop.created_at) }}</td>
          </tr>
        </tbody>
      </table>
    </div>

    <!-- Phone: the same facts in two lines. -->
    <ul v-if="shops.length" class="md:hidden divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="shop in shops" :key="shop.id">
        <button
          type="button"
          class="w-full text-left px-4 py-3 min-h-14 flex items-center justify-between gap-3"
          :aria-pressed="selecting ? isPicked(shop.id) : undefined"
          :data-testid="`shop-row-${shop.id}`"
          @click="rowTap(shop.id)"
        >
          <span v-if="selecting" aria-hidden="true" class="size-5 shrink-0 rounded border-2 flex items-center justify-center text-xs font-bold" :class="isPicked(shop.id) ? 'bg-red-700 border-red-700 text-white' : 'border-slate-400 bg-white'">{{ isPicked(shop.id) ? '✓' : '' }}</span>
          <span class="min-w-0 flex-1">
            <span class="block font-semibold text-slate-900 truncate">{{ shop.name }}</span>
            <span class="block text-sm text-slate-600 truncate">{{ kind(shop) }} · {{ entryDay(shop.last_entry_date) }}</span>
          </span>
          <span class="flex flex-col items-end gap-1 shrink-0">
            <StatusPill v-if="shop.status === 'suspended'" tone="bad">{{ t('support.statusSuspended') }}</StatusPill>
            <StatusPill v-else :tone="tone(activityOf(shop))">{{ t(`support.activity.${activityOf(shop)}`) }}</StatusPill>
            <StatusPill v-if="hasPlus(shop)" tone="good">Premium</StatusPill>
          </span>
        </button>
      </li>
    </ul>

    <AppButton v-if="hasMore" type="button" variant="secondary" block :loading="loading" @click="load(false)">
      {{ t('support.more') }}
    </AppButton>

    <!-- Chosen shops: one bar at the bottom, then the confirm form. -->
    <div v-if="selecting && picked.length" class="sticky bottom-20 md:bottom-4 z-10 rounded-xl border border-slate-200 bg-white p-3 shadow-lg space-y-3" data-testid="bulk-bar">
      <div v-if="!confirming" class="flex items-center justify-between gap-3">
        <span class="text-sm font-medium text-slate-900">{{ t('support.bulk.chosen', { n: picked.length }, picked.length) }}</span>
        <AppButton type="button" variant="danger" data-testid="bulk-delete" @click="confirming = true">{{ t('support.bulk.deleteChosen', { n: picked.length }, picked.length) }}</AppButton>
      </div>
      <BulkDeleteShops v-else :ids="picked" @deleted="shopsDeleted" @cancel="confirming = false" />
    </div>

    <ShopDrawer v-if="opened" :shop="opened" :general-on="generalOn" @close="setQuery({ shop: null })" @changed="replaceShop" @deleted="shopDeleted" />
  </section>
</template>
