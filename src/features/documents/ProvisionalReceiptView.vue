<script setup lang="ts">
/**
 * A receipt for a sale that is waiting on this phone to sync. It is clearly provisional and has no
 * number: numbers come only from the books. Once the sale syncs, the sync step issues the real
 * receipt and this page sends the trader to it.
 */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { RouterLink, useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { getProvisionalReceipt, saleStatus } from '@/features/documents/provisional'
import { shopInitials } from '@/features/documents/pdf'
import type { ProvisionalReceipt } from '@/lib/offline/db'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import { useSyncStore } from '@/stores/sync'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const business = useBusinessStore()
const auth = useAuthStore()
const sync = useSyncStore()

const receipt = ref<ProvisionalReceipt | null>(null)
const status = ref<'waiting' | 'needs_attention' | 'sent'>('waiting')
const notFound = ref(false)
const online = ref(typeof navigator === 'undefined' ? true : navigator.onLine)

async function load() {
  const saleId = route.params.saleId
  const businessId = business.current?.id
  const userId = auth.user?.id
  if (typeof saleId !== 'string' || !businessId || !userId) return
  receipt.value = await getProvisionalReceipt(saleId, businessId, userId)
  notFound.value = receipt.value === null
  if (receipt.value) status.value = await saleStatus(saleId)
}

watch([() => route.params.saleId, () => business.current?.id], () => void load(), { immediate: true })
// A sync may run from anywhere in the app; look again when it finishes.
watch(
  () => sync.syncing,
  (now, before) => {
    if (before && !now) void load()
  },
)

function onOnline() {
  online.value = true
}
function onOffline() {
  online.value = false
}
onMounted(() => {
  window.addEventListener('online', onOnline)
  window.addEventListener('offline', onOffline)
})
onBeforeUnmount(() => {
  window.removeEventListener('online', onOnline)
  window.removeEventListener('offline', onOffline)
})

const ready = computed(() => receipt.value?.documentId ?? null)
const initials = computed(() => (receipt.value ? shopInitials(receipt.value.businessName) : ''))

function money(minor: number): string {
  return formatMoney(BigInt(minor), receipt.value?.currencyCode ?? 'GHS', locale.value)
}

function niceDate(iso: string): string {
  const date = new Date(`${iso}T12:00:00`)
  return Number.isNaN(date.getTime())
    ? iso
    : new Intl.DateTimeFormat(locale.value, { day: 'numeric', month: 'short', year: 'numeric' }).format(date)
}

async function syncNow() {
  await sync.syncNow()
  await load()
}

async function openNumbered() {
  if (ready.value) await router.replace({ name: 'document', params: { documentId: ready.value } })
}

function shareWhatsApp() {
  const r = receipt.value
  if (!r) return
  const lines = [
    `*${t('documents.shareProvisionalFrom', { shop: r.businessName })}*`,
    t('documents.provisionalNote'),
    '',
    `• ${t('documents.date')}: ${niceDate(r.businessDate)}`,
    ...(r.contactName ? [`• ${t('documents.customer')}: ${r.contactName}`] : []),
    ...(r.description ? [`• ${t('documents.details')}: ${r.description}`] : []),
    `• ${t('documents.moneyReceived')}: ${money(r.totalMinor)}`,
    ...(r.paidInto ? [`• ${t('documents.paidInto')}: ${r.paidInto}`] : []),
    '',
    t('documents.thanks'),
  ]
  window.open(`https://wa.me/?text=${encodeURIComponent(lines.join('\n'))}`, '_blank', 'noopener')
}

function printReceipt() {
  window.print()
}
</script>

<template>
  <PageHeader :title="t('documents.provisionalTitle')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-lg mx-auto">
    <AppAlert v-if="notFound" kind="error">{{ t('documents.provisionalNotFound') }}</AppAlert>

    <template v-if="receipt">
      <!-- Where things stand, in plain words. Not printed. -->
      <div class="no-print space-y-3">
        <AppAlert v-if="ready" kind="success">{{ t('documents.provisionalReady') }}</AppAlert>
        <AppButton v-if="ready" type="button" block size="lg" @click="openNumbered">
          {{ t('documents.openNumbered') }}
        </AppButton>
        <AppAlert v-else-if="receipt.issueFailed" kind="info">{{ t('documents.provisionalIssueFailed') }}</AppAlert>
        <AppAlert v-else-if="status === 'needs_attention'" kind="error">
          {{ t('documents.provisionalNotAccepted') }}
          <RouterLink :to="{ name: 'sync' }" class="underline font-semibold">{{ t('nav.sync') }}</RouterLink>
        </AppAlert>
        <template v-else>
          <AppAlert kind="info">{{ t('documents.provisionalWaiting') }}</AppAlert>
          <AppButton v-if="online" type="button" variant="secondary" block :loading="sync.syncing" @click="syncNow">
            {{ t('nav.sync') }}
          </AppButton>
        </template>
      </div>

      <article
        class="bg-white rounded-2xl px-6 py-7 space-y-6 shadow-[0_1px_2px_rgba(15,23,42,0.06),0_8px_24px_rgba(15,23,42,0.06)] print:shadow-none"
      >
        <header class="flex items-start justify-between gap-3">
          <div class="flex items-center gap-3 min-w-0">
            <div
              class="size-11 shrink-0 rounded-xl bg-brand-700 text-white flex items-center justify-center font-extrabold tracking-wide"
              aria-hidden="true"
            >
              {{ initials }}
            </div>
            <div class="min-w-0">
              <p class="font-bold text-slate-900 leading-tight truncate">{{ receipt.businessName }}</p>
              <p class="text-sm text-slate-600">{{ t('documents.provisionalTitle') }}</p>
            </div>
          </div>
          <span class="shrink-0 text-xs font-bold border rounded-full px-2.5 py-1 bg-amber-50 text-amber-900 border-amber-300">
            {{ t('documents.provisional') }}
          </span>
        </header>

        <div class="space-y-1">
          <p class="text-sm text-slate-600">{{ t('documents.moneyReceived') }}</p>
          <p class="text-4xl font-extrabold tracking-tight text-slate-900 break-words">{{ money(receipt.totalMinor) }}</p>
        </div>

        <dl class="grid grid-cols-2 gap-x-3 gap-y-4 pt-5 border-t border-slate-200">
          <div>
            <dt class="text-xs text-slate-600">{{ t('documents.number') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-amber-900">{{ t('documents.numberLater') }}</dd>
          </div>
          <div>
            <dt class="text-xs text-slate-600">{{ t('documents.date') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ niceDate(receipt.businessDate) }}</dd>
          </div>
          <div v-if="receipt.contactName">
            <dt class="text-xs text-slate-600">{{ t('documents.customer') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-slate-900 break-words">{{ receipt.contactName }}</dd>
          </div>
          <div v-if="receipt.paidInto">
            <dt class="text-xs text-slate-600">{{ t('documents.paidInto') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ receipt.paidInto }}</dd>
          </div>
        </dl>

        <div v-if="receipt.description" class="rounded-xl bg-slate-50 px-4 py-3.5 space-y-1">
          <p class="text-xs text-slate-600">{{ t('documents.details') }}</p>
          <p class="text-sm font-medium text-slate-900 break-words">{{ receipt.description }}</p>
        </div>

        <!-- Printed with the receipt, so a paper copy is never mistaken for a numbered one. -->
        <p class="rounded-xl border border-amber-300 bg-amber-50 px-4 py-3 text-sm text-amber-900">
          {{ t('documents.provisionalNote') }}
        </p>

        <footer class="pt-2 text-center space-y-1">
          <p class="text-sm font-semibold text-slate-900">{{ t('documents.thanks') }}</p>
          <p class="text-xs text-slate-600">{{ t('documents.madeWith') }}</p>
        </footer>
      </article>

      <div class="grid grid-cols-2 gap-3 no-print">
        <button
          type="button"
          class="min-h-12 inline-flex items-center justify-center rounded-2xl bg-white border border-slate-300 hover:bg-slate-50 text-slate-900 font-semibold px-4"
          @click="shareWhatsApp"
        >
          {{ t('documents.shareWhatsApp') }}
        </button>
        <button
          type="button"
          class="min-h-12 inline-flex items-center justify-center rounded-2xl bg-white border border-slate-300 hover:bg-slate-50 text-slate-900 font-semibold px-4"
          @click="printReceipt"
        >
          {{ t('documents.print') }}
        </button>
      </div>
    </template>
  </section>
</template>
