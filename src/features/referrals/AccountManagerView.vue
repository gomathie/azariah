<script setup lang="ts">
/**
 * The account manager's own page: their code and link, what they earn, and the shops they
 * brought, with the ones that need a visit first. It shows no figure from any shop's books.
 */
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import BrandMark from '@/components/BrandMark.vue'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { getMyEarnings, getMyShops, type Earning, type EarningMonth, type EarningTotals, type ReferredShop } from '@/features/referrals/api'
import { joinLink, whatsappLink } from '@/features/referrals/referral'
import { RpcError } from '@/lib/supabase/rpc'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import { dateLocale } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const router = useRouter()
const auth = useAuthStore()
const business = useBusinessStore()

const me = computed(() => business.accountManager)
const link = computed(() => (me.value ? joinLink(me.value.code) : ''))
const shops = ref<ReferredShop[]>([])
const shopTotal = ref(0)
const totals = ref<EarningTotals[]>([])
const months = ref<EarningMonth[]>([])
const earnings = ref<Earning[]>([])
const more = ref(false)
const loading = ref(true)
const loadingMore = ref(false)
const error = ref<string | null>(null)
const copied = ref(false)

const message = (e: unknown) =>
  e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
const rate = (percent: number) => String(Number(percent))
const day = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { dateStyle: 'medium' }).format(new Date(iso))
const monthName = (month: string) =>
  new Intl.DateTimeFormat(dateLocale(locale.value), { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(new Date(`${month}-01T00:00:00Z`))
const kindKnown = ['retail', 'food', 'services', 'salon', 'other']
const kind = (type: string) => (kindKnown.includes(type) ? t(`onboarding.types.${type}`) : type)

/** With nothing earned yet there is no currency to show; Ghana cedis is where Azaria sells today. */
const shownTotals = computed<EarningTotals[]>(() =>
  totals.value.length ? totals.value : [{ currency_code: 'GHS', waiting_minor: 0, payable_minor: 0, paid_out_minor: 0 }],
)
const endsSoon = (shop: ReferredShop) => shop.plus_days_left !== null && shop.plus_days_left <= 7

const shareText = computed(() => t('partner.shareMessage', { link: link.value }))
/** A ready message for the shop's owner. The manager picks the person in WhatsApp; no number is stored here. */
function nudge(shop: ReferredShop): string | null {
  const origin = window.location.origin
  if (endsSoon(shop)) {
    return whatsappLink(t('partner.nudgeRenew', { shop: shop.name, days: shop.plus_days_left ?? 0, link: `${origin}/settings/plus` }, shop.plus_days_left ?? 0))
  }
  if (shop.state === 'never') return whatsappLink(t('partner.nudgeStart', { shop: shop.name, link: origin }))
  if (shop.state === 'quiet') return whatsappLink(t('partner.nudgeQuiet', { shop: shop.name, link: origin }))
  return null
}

async function copyLink() {
  try {
    await navigator.clipboard.writeText(link.value)
    copied.value = true
    setTimeout(() => (copied.value = false), 3000)
  } catch {
    copied.value = false
  }
}

async function load() {
  loading.value = true
  error.value = null
  try {
    const [shopPage, earned] = await Promise.all([getMyShops(), getMyEarnings()])
    shops.value = shopPage?.rows ?? []
    shopTotal.value = shopPage?.total ?? 0
    totals.value = earned?.totals ?? []
    months.value = earned?.months ?? []
    earnings.value = earned?.rows ?? []
    more.value = earnings.value.length === 25
  } catch (e) {
    error.value = message(e)
  } finally {
    loading.value = false
  }
}

async function loadMore() {
  const last = earnings.value.at(-1)
  if (!last) return
  loadingMore.value = true
  try {
    const next = (await getMyEarnings(last.created_at))?.rows ?? []
    earnings.value = [...earnings.value, ...next]
    more.value = next.length === 25
  } catch (e) {
    error.value = message(e)
  } finally {
    loadingMore.value = false
  }
}

async function signOut() {
  await auth.signOut()
  await router.replace({ name: 'welcome' })
}

onMounted(() => void load())
</script>

<template>
  <div class="min-h-dvh bg-slate-50">
    <header class="bg-white border-b border-slate-200">
      <div class="max-w-2xl mx-auto px-4 py-3 flex items-center gap-3">
        <BrandMark class="size-9 shrink-0" />
        <h1 class="text-lg font-semibold text-slate-900 flex-1 min-w-0 truncate">{{ t('partner.title') }}</h1>
        <RouterLink v-if="business.businesses.length" :to="{ name: 'home' }" class="text-sm font-semibold text-brand-800 underline min-h-11 inline-flex items-center">
          {{ t('support.myShop') }}
        </RouterLink>
        <button v-else type="button" class="text-sm text-slate-700 underline min-h-11" @click="signOut">{{ t('nav.signOut') }}</button>
      </div>
    </header>

    <main v-if="me" class="max-w-2xl mx-auto p-4 md:p-6 space-y-5">
      <!-- The code and the link -->
      <section class="rounded-2xl bg-brand-900 text-white p-5 space-y-3" aria-labelledby="partner-code">
        <h2 id="partner-code" class="text-sm text-brand-50">{{ t('partner.yourCode') }}</h2>
        <p class="text-4xl font-semibold tracking-widest break-all" data-testid="partner-code">{{ me.code }}</p>
        <p class="text-sm text-brand-50 break-all" data-testid="partner-link">{{ link }}</p>
        <div class="flex flex-wrap gap-2 pt-1">
          <a
            :href="whatsappLink(shareText)"
            target="_blank"
            rel="noopener"
            class="inline-flex items-center justify-center rounded-xl bg-white text-brand-900 font-semibold px-4 min-h-12"
            >{{ t('partner.shareWhatsApp') }}</a
          >
          <button type="button" class="rounded-xl border border-white/60 text-white font-semibold px-4 min-h-12" @click="copyLink">
            {{ copied ? t('partner.copied') : t('partner.copyLink') }}
          </button>
        </div>
        <p class="text-sm text-brand-50">{{ t('partner.howItWorks') }}</p>
      </section>

      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppAlert v-if="!me.paymentsOn" kind="info" data-testid="partner-payments-off">{{ t('partner.paymentsOff') }}</AppAlert>

      <!-- What is earned -->
      <section class="space-y-2" aria-labelledby="partner-earned">
        <h2 id="partner-earned" class="text-lg font-semibold text-slate-900">{{ t('partner.earned') }}</h2>
        <p class="text-slate-700">{{ t('partner.rate', { percent: rate(me.effectivePercent) }) }}</p>
        <div v-for="total in shownTotals" :key="total.currency_code" class="grid grid-cols-3 gap-2">
          <div class="rounded-2xl border border-slate-200 bg-white p-3">
            <p class="text-sm text-slate-600">{{ t('partner.payable') }}</p>
            <p class="text-xl font-semibold text-emerald-800 tabular-nums break-words" data-testid="partner-payable">{{ formatMoney(total.payable_minor, total.currency_code) }}</p>
          </div>
          <div class="rounded-2xl border border-slate-200 bg-white p-3">
            <p class="text-sm text-slate-600">{{ t('partner.waiting') }}</p>
            <p class="text-xl font-semibold text-slate-900 tabular-nums break-words">{{ formatMoney(total.waiting_minor, total.currency_code) }}</p>
          </div>
          <div class="rounded-2xl border border-slate-200 bg-white p-3">
            <p class="text-sm text-slate-600">{{ t('partner.paidOut') }}</p>
            <p class="text-xl font-semibold text-slate-900 tabular-nums break-words">{{ formatMoney(total.paid_out_minor, total.currency_code) }}</p>
          </div>
        </div>
        <p class="text-sm text-slate-600">
          {{ t('partner.rules', { days: me.holdDays, min: formatMoney(me.minPayoutMinor, shownTotals[0]?.currency_code ?? 'GHS') }, me.holdDays) }}
        </p>
      </section>

      <!-- Shops -->
      <section class="space-y-2" aria-labelledby="partner-shops">
        <h2 id="partner-shops" class="text-lg font-semibold text-slate-900">{{ t('partner.shops') }} ({{ shopTotal }})</h2>
        <p v-if="loading" class="text-slate-600">{{ t('app.loading') }}</p>
        <p v-else-if="!shops.length" class="rounded-2xl border border-dashed border-slate-300 bg-white p-4 text-slate-700">{{ t('partner.noShops') }}</p>
        <ul v-else class="rounded-2xl border border-slate-200 bg-white divide-y divide-slate-200">
          <li v-for="(shop, index) in shops" :key="index" class="p-4 space-y-2" data-testid="partner-shop">
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="font-semibold text-slate-900 break-words">{{ shop.name }}</p>
                <p class="text-sm text-slate-600">{{ kind(shop.business_type) }} · {{ t('partner.joined', { date: day(shop.joined_at) }) }}</p>
              </div>
              <StatusPill :tone="shop.state === 'active' ? 'good' : shop.state === 'quiet' ? 'warn' : 'quiet'">{{ t(`partner.state.${shop.state}`) }}</StatusPill>
            </div>
            <p class="text-sm" :class="endsSoon(shop) ? 'text-red-800 font-semibold' : 'text-slate-700'">
              <template v-if="shop.plus_days_left !== null && endsSoon(shop)">{{ t('partner.plusEnds', { days: shop.plus_days_left }, shop.plus_days_left) }}</template>
              <template v-else-if="shop.plus_until && shop.plus_days_left !== null">{{ t('partner.plusUntil', { date: day(shop.plus_until) }) }}</template>
              <template v-else>{{ t('partner.noPlus') }}</template>
            </p>
            <div class="flex flex-wrap items-center justify-between gap-2">
              <p class="text-sm text-slate-700">
                {{ t('partner.earnedFromShop', { amount: formatMoney(shop.earned_minor, shop.currency_code), percent: rate(shop.percent) }) }}
              </p>
              <a
                v-if="nudge(shop)"
                :href="nudge(shop) ?? undefined"
                target="_blank"
                rel="noopener"
                class="inline-flex items-center rounded-xl border border-brand-700 text-brand-800 font-semibold px-3 min-h-11 text-sm"
                >{{ t('partner.remind') }}</a
              >
            </div>
          </li>
        </ul>
        <p v-if="shopTotal > shops.length" class="text-sm text-slate-600">{{ t('partner.shopsShown', { shown: shops.length, total: shopTotal }) }}</p>
      </section>

      <!-- Month by month -->
      <section v-if="months.length" class="space-y-2" aria-labelledby="partner-months">
        <h2 id="partner-months" class="text-lg font-semibold text-slate-900">{{ t('partner.byMonth') }}</h2>
        <ul class="rounded-2xl border border-slate-200 bg-white divide-y divide-slate-200">
          <li v-for="row in months" :key="row.month + row.currency_code" class="p-4 flex items-center justify-between gap-3">
            <span class="text-slate-900">{{ monthName(row.month) }}</span>
            <span class="text-right text-sm">
              <span class="block font-semibold text-slate-900 tabular-nums">{{ formatMoney(row.earned_minor, row.currency_code) }}</span>
              <span class="block text-slate-600">{{ t('partner.monthPaid', { amount: formatMoney(row.paid_out_minor, row.currency_code) }) }}</span>
            </span>
          </li>
        </ul>
      </section>

      <!-- Each earning -->
      <section v-if="earnings.length" class="space-y-2" aria-labelledby="partner-rows">
        <h2 id="partner-rows" class="text-lg font-semibold text-slate-900">{{ t('partner.recent') }}</h2>
        <ul class="rounded-2xl border border-slate-200 bg-white divide-y divide-slate-200">
          <li v-for="(row, index) in earnings" :key="index" class="p-4 flex items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="text-slate-900 break-words">{{ row.shop_name }}</p>
              <p class="text-sm text-slate-600">
                {{ day(row.created_at) }} · {{ t('partner.shareOf', { percent: rate(row.percent), amount: formatMoney(row.base_amount_minor, row.currency_code) }) }}
              </p>
              <p class="text-sm" :class="row.status === 'cancelled' ? 'text-red-800' : 'text-slate-600'">
                <template v-if="row.status === 'paid_out' && row.paid_out_at">{{ t('partner.rowPaid', { date: day(row.paid_out_at), reference: row.payout_reference ?? '' }) }}</template>
                <template v-else-if="row.status === 'cancelled'">{{ t('partner.rowCancelled') }}</template>
                <template v-else-if="new Date(row.payable_at) > new Date()">{{ t('partner.rowWaiting', { date: day(row.payable_at) }) }}</template>
                <template v-else>{{ t('partner.rowPayable') }}</template>
              </p>
            </div>
            <span class="font-semibold tabular-nums whitespace-nowrap" :class="row.status === 'cancelled' ? 'text-slate-500 line-through' : 'text-slate-900'">
              {{ formatMoney(row.amount_minor, row.currency_code) }}
            </span>
          </li>
        </ul>
        <AppButton v-if="more" type="button" variant="secondary" :loading="loadingMore" @click="loadMore">{{ t('partner.more') }}</AppButton>
      </section>
    </main>
  </div>
</template>
