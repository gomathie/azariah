<script setup lang="ts">
/** Every account that was created, newest first, with the two groups worth chasing one tap away. */
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { searchAccounts, type Account, type AccountFilter } from '@/features/support/api'
import DeleteAccount from '@/features/support/DeleteAccount.vue'
import FilterChips from '@/features/support/ui/FilterChips.vue'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { dateLocale } from '@/utils/dates'

const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const PAGE = 25
const term = ref(typeof route.query.q === 'string' ? route.query.q : '')
const filter = computed<AccountFilter | null>(() =>
  route.query.filter === 'no_shop' || route.query.filter === 'unconfirmed' ? route.query.filter : null,
)
const accounts = ref<Account[]>([])
const total = ref<number | null>(null)
const hasMore = ref(false)
const loading = ref(false)
const error = ref<string | null>(null)
const business = useBusinessStore()
const done = ref<string | null>(null)
/** Only a superadmin deletes, and never a team account (it is taken off the team first). */
const mayDelete = (account: Account) => business.superAdmin && !account.is_admin

function removed(id: string) {
  const gone = accounts.value.find((a) => a.id === id)
  accounts.value = accounts.value.filter((a) => a.id !== id)
  if (total.value !== null) total.value = Math.max(0, total.value - 1)
  done.value = t('support.deleteAccount.done', { email: gone?.email ?? '' })
  // A list still on its way was asked for before the deletion and would bring the account back. Ask again.
  if (loading.value) void load(true)
}

const message = (e: unknown) =>
  e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
const time = (iso: string | null) =>
  iso
    ? new Intl.DateTimeFormat(dateLocale(locale.value), { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(iso))
    : t('support.accountNever')

function setQuery(change: Record<string, string | null>) {
  const query: Record<string, string> = { section: 'accounts' }
  const next = { q: term.value.trim() || null, filter: filter.value, ...change }
  for (const [key, value] of Object.entries(next)) if (value) query[key] = value
  void router.push({ name: 'support-console', query })
}

// Only the newest request may fill the list (see ShopsPanel): a slow answer to an earlier search must not put
// old rows back, such as an account that was just deleted.
let newest = 0

async function load(reset: boolean) {
  const mine = ++newest
  loading.value = true
  error.value = null
  try {
    const before = reset ? null : (accounts.value.at(-1)?.created_at ?? null)
    const search = typeof route.query.q === 'string' && route.query.q.trim() ? route.query.q.trim() : null
    const page = await searchAccounts(search, filter.value, before)
    if (mine !== newest) return
    accounts.value = reset ? page.rows : [...accounts.value, ...page.rows]
    total.value = page.total
    hasMore.value = page.rows.length === PAGE
  } catch (e) {
    if (mine === newest) error.value = message(e)
  } finally {
    if (mine === newest) loading.value = false
  }
}

watch(
  () => [route.query.q, route.query.filter],
  () => {
    term.value = typeof route.query.q === 'string' ? route.query.q : ''
    void load(true)
  },
)
onMounted(() => void load(true))
</script>

<template>
  <section class="space-y-4" aria-labelledby="accounts-title">
    <h2 id="accounts-title" class="sr-only">{{ t('support.accounts') }}</h2>
    <form class="flex gap-2 items-end" role="search" @submit.prevent="setQuery({ q: term.trim() || null })">
      <div class="flex-1">
        <AppInput v-model="term" :label="t('support.accountSearch')" inputmode="search" autocomplete="off" />
      </div>
      <AppButton type="submit" :loading="loading">{{ t('support.searchAction') }}</AppButton>
    </form>
    <FilterChips
      :model-value="filter"
      :label="t('support.filters.show')"
      :options="[
        { value: 'no_shop', label: t('support.filters.noShop') },
        { value: 'unconfirmed', label: t('support.filters.unconfirmed') },
      ]"
      @update:model-value="setQuery({ filter: $event })"
    />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="done" kind="success" data-testid="account-deleted">{{ done }}</AppAlert>
    <p v-if="total !== null" class="text-sm text-slate-600" role="status">{{ t('support.accountCount', { n: total }, total) }}</p>
    <p v-if="!loading && !error && accounts.length === 0" class="text-slate-600">{{ t('support.accountNone') }}</p>

    <div v-if="accounts.length" class="hidden md:block rounded-xl border border-slate-200 bg-white overflow-hidden">
      <table class="w-full text-sm">
        <thead class="bg-slate-50 text-left text-slate-600">
          <tr>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.accountSearch') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.shops') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.accountCreated') }}</th>
            <th scope="col" class="px-4 py-3 font-medium">{{ t('support.accountLastSeen') }}</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-200">
          <tr v-for="account in accounts" :key="account.id" class="align-top">
            <th scope="row" class="px-4 py-3 text-left font-normal max-w-xs">
              <span class="block font-semibold text-slate-900 break-all">{{ account.email ?? '—' }}</span>
              <span class="flex flex-wrap gap-1 mt-1">
                <StatusPill v-if="account.is_admin" tone="good">{{ t('support.accountTeam') }}</StatusPill>
                <StatusPill v-if="!account.confirmed" tone="warn">{{ t('support.accountUnconfirmed') }}</StatusPill>
              </span>
              <DeleteAccount v-if="mayDelete(account)" :account="account" @deleted="removed" />
            </th>
            <td class="px-4 py-3 text-slate-900">
              <span v-if="account.shops.length === 0" class="text-slate-600">{{ t('support.accountNoShop') }}</span>
              <ul v-else class="space-y-1">
                <li v-for="shop in account.shops" :key="shop.id" class="break-words">
                  {{ shop.name }} · {{ t(`support.roles.${shop.role}`) }}
                  <span v-if="shop.status !== 'active'" class="font-medium text-red-800"> · {{ t('support.statusSuspended') }}</span>
                </li>
              </ul>
            </td>
            <td class="px-4 py-3 text-slate-900 whitespace-nowrap">{{ time(account.created_at) }}</td>
            <td class="px-4 py-3 text-slate-900 whitespace-nowrap">{{ time(account.last_sign_in_at) }}</td>
          </tr>
        </tbody>
      </table>
    </div>

    <ul v-if="accounts.length" class="md:hidden divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="account in accounts" :key="account.id" class="px-4 py-3 space-y-1">
        <p class="font-semibold text-slate-900 break-all">{{ account.email ?? '—' }}</p>
        <p class="flex flex-wrap gap-1">
          <StatusPill v-if="account.is_admin" tone="good">{{ t('support.accountTeam') }}</StatusPill>
          <StatusPill v-if="!account.confirmed" tone="warn">{{ t('support.accountUnconfirmed') }}</StatusPill>
        </p>
        <p class="text-sm text-slate-600">{{ t('support.accountCreated') }}: {{ time(account.created_at) }}</p>
        <p v-if="account.shops.length === 0" class="text-sm text-slate-600">{{ t('support.accountNoShop') }}</p>
        <ul v-else class="text-sm text-slate-900 space-y-1">
          <li v-for="shop in account.shops" :key="shop.id" class="break-words">
            {{ shop.name }} · {{ t(`support.roles.${shop.role}`) }}
            <span v-if="shop.status !== 'active'" class="font-medium text-red-800"> · {{ t('support.statusSuspended') }}</span>
          </li>
        </ul>
        <DeleteAccount v-if="mayDelete(account)" :account="account" @deleted="removed" />
      </li>
    </ul>

    <AppButton v-if="hasMore" type="button" variant="secondary" block :loading="loading" @click="load(false)">
      {{ t('support.accountMore') }}
    </AppButton>
  </section>
</template>
