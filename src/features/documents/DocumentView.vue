<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { getDocument, type ShopDocument } from '@/features/documents/api'
import { buildDocumentPdf, downloadPdf, paymentState, pdfMoney, shopInitials } from '@/features/documents/pdf'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { minorUnitFor } from '@/utils/locales'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const paper = ref<ShopDocument | null>(null)
const error = ref<string | null>(null)
const downloading = ref(false)

const title = computed(() =>
  paper.value ? t(paper.value.kind === 'invoice' ? 'documents.invoice' : 'documents.receipt') : t('documents.title'),
)

// Only a real document from the shop's books is ever shown. If it cannot be loaded, say so;
// never put a stand-in in its place (a made-up "paid" receipt is a forgery waiting to happen).
watch(
  [() => business.current?.id, () => route.params.documentId],
  async ([id, documentId]) => {
    if (!id || typeof documentId !== 'string') return
    error.value = null
    try {
      paper.value = await getDocument(id, documentId)
    } catch (e) {
      paper.value = null
      error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
    }
  },
  { immediate: true },
)

const STAMP_KEY = {
  cancelled: 'documents.cancelled',
  paid: 'documents.stampPaid',
  part: 'documents.stampPartPaid',
  unpaid: 'documents.stampUnpaid',
} as const
const state = computed(() => (paper.value ? paymentState(paper.value) : null))
const stamp = computed(() => (state.value ? t(STAMP_KEY[state.value]) : ''))
const initials = computed(() => (paper.value ? shopInitials(paper.value.business_name) : ''))
const stampClass = computed(() =>
  state.value === 'paid'
    ? 'bg-emerald-50 text-emerald-800 border-emerald-200'
    : state.value === 'cancelled'
      ? 'bg-rose-50 text-rose-800 border-rose-200'
      : 'bg-amber-50 text-amber-900 border-amber-300',
)

function money(minor: number): string {
  return formatMoney(BigInt(minor), paper.value?.currency_code ?? 'GHS', locale.value)
}

function fileMoney(minor: number): string {
  const currency = paper.value?.currency_code ?? 'GHS'
  return pdfMoney(minor, currency, minorUnitFor(currency))
}

function niceDate(iso: string): string {
  const date = new Date(`${iso}T12:00:00`)
  return Number.isNaN(date.getTime())
    ? iso
    : new Intl.DateTimeFormat(locale.value, { day: 'numeric', month: 'short', year: 'numeric' }).format(date)
}

async function download() {
  if (!paper.value) return
  downloading.value = true
  error.value = null
  try {
    const bytes = await buildDocumentPdf(paper.value, {
      title: title.value,
      customer: paper.value.kind === 'invoice' ? t('documents.billTo') : t('documents.customer'),
      saleAmount: t('documents.saleAmount'),
      moneyReceived: t('documents.moneyReceived'),
      customerOwes: t('documents.customerOwes'),
      cancelled: t('documents.cancelled'),
      total: fileMoney(paper.value.total_minor),
      received: paper.value.kind === 'invoice' ? fileMoney(paper.value.received_minor) : null,
      outstanding: paper.value.outstanding_minor > 0 ? fileMoney(paper.value.outstanding_minor) : null,
      stamp: stamp.value,
      date: t('documents.date'),
      dateValue: niceDate(paper.value.business_date),
      number: t('documents.number'),
      details: t('documents.details'),
      amount: t('documents.amount'),
      paidInto: t('documents.paidInto'),
      thanks: t('documents.thanks'),
      madeWith: t('documents.madeWith'),
    })
    downloadPdf(bytes, `${paper.value.display_number}.pdf`)
  } catch {
    error.value = t('errors.generic')
  } finally {
    downloading.value = false
  }
}

function shareWhatsApp() {
  const doc = paper.value
  if (!doc) return
  const lines = [
    `*${t('documents.shareFrom', { kind: title.value, shop: doc.business_name })}*`,
    ...(doc.business_phone ? [doc.business_phone] : []),
    '',
    `• ${t('documents.number')}: ${doc.display_number}`,
    `• ${t('documents.date')}: ${niceDate(doc.business_date)}`,
    ...(doc.contact_name ? [`• ${t('documents.customer')}: ${doc.contact_name}`] : []),
    ...(doc.description ? [`• ${t('documents.details')}: ${doc.description}`] : []),
    `• ${doc.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived')}: ${money(doc.total_minor)}`,
    ...(doc.kind === 'invoice' ? [`• ${t('documents.moneyReceived')}: ${money(doc.received_minor)}`] : []),
    ...(doc.outstanding_minor > 0 ? [`• ${t('documents.customerOwes')}: ${money(doc.outstanding_minor)}`] : []),
    ...(doc.paid_into ? [`• ${t('documents.paidInto')}: ${doc.paid_into}`] : []),
    `• ${stamp.value}`,
    '',
    t('documents.thanks'),
  ]
  window.open(`https://wa.me/?text=${encodeURIComponent(lines.join('\n'))}`, '_blank', 'noopener')
}

function printDocument() {
  window.print()
}
</script>

<template>
  <PageHeader :title="title" back />
  <section class="p-4 md:p-6 space-y-4 max-w-lg mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <article
      v-if="paper"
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
            <p class="font-bold text-slate-900 leading-tight truncate">{{ paper.business_name }}</p>
            <p class="text-sm text-slate-600">
              {{ title }}<template v-if="paper.business_phone"> · {{ paper.business_phone }}</template>
            </p>
          </div>
        </div>
        <span class="shrink-0 text-xs font-bold border rounded-full px-2.5 py-1" :class="stampClass">{{ stamp }}</span>
      </header>

      <div class="space-y-1">
        <p class="text-sm text-slate-600">
          {{ paper.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived') }}
        </p>
        <p class="text-4xl font-extrabold tracking-tight text-slate-900 break-words">{{ money(paper.total_minor) }}</p>
      </div>

      <dl class="grid grid-cols-2 gap-x-3 gap-y-4 pt-5 border-t border-slate-200">
        <div>
          <dt class="text-xs text-slate-600">{{ t('documents.number') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ paper.display_number }}</dd>
        </div>
        <div>
          <dt class="text-xs text-slate-600">{{ t('documents.date') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ niceDate(paper.business_date) }}</dd>
        </div>
        <div v-if="paper.contact_name">
          <dt class="text-xs text-slate-600">{{ paper.kind === 'invoice' ? t('documents.billTo') : t('documents.customer') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900 break-words">{{ paper.contact_name }}</dd>
        </div>
        <div v-if="paper.paid_into">
          <dt class="text-xs text-slate-600">{{ t('documents.paidInto') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ paper.paid_into }}</dd>
        </div>
      </dl>

      <div v-if="paper.description" class="rounded-xl bg-slate-50 px-4 py-3.5 space-y-1">
        <p class="text-xs text-slate-600">{{ t('documents.details') }}</p>
        <p class="text-sm font-medium text-slate-900 break-words">{{ paper.description }}</p>
      </div>

      <dl v-if="paper.kind === 'invoice'" class="space-y-2.5 text-sm">
        <div class="flex justify-between gap-3">
          <dt class="text-slate-600">{{ t('documents.moneyReceived') }}</dt>
          <dd class="font-semibold text-slate-900">{{ money(paper.received_minor) }}</dd>
        </div>
        <div
          v-if="paper.outstanding_minor > 0"
          class="flex justify-between items-baseline gap-3 pt-2.5 border-t-2 border-slate-900"
        >
          <dt class="font-bold text-slate-900">{{ t('documents.customerOwes') }}</dt>
          <dd class="text-xl font-extrabold text-brand-800">{{ money(paper.outstanding_minor) }}</dd>
        </div>
      </dl>

      <p v-if="state === 'cancelled'" class="text-sm font-bold text-rose-800">{{ t('documents.cancelled') }}</p>

      <footer class="pt-2 text-center space-y-1">
        <p class="text-sm font-semibold text-slate-900">{{ t('documents.thanks') }}</p>
        <p class="text-xs text-slate-600">{{ t('documents.madeWith') }}</p>
      </footer>
    </article>

    <div v-if="paper" class="space-y-3 no-print">
      <button
        type="button"
        class="w-full min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-6 disabled:opacity-50"
        :disabled="downloading"
        @click="download"
      >
        <svg class="size-5" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
          <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
          <polyline points="7 10 12 15 17 10"></polyline>
          <line x1="12" y1="15" x2="12" y2="3"></line>
        </svg>
        <span>{{ downloading ? t('documents.making') : t('documents.downloadPdf') }}</span>
      </button>
      <div class="grid grid-cols-2 gap-3">
        <button
          type="button"
          class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-white border border-slate-300 hover:bg-slate-50 text-slate-900 font-semibold px-4"
          @click="shareWhatsApp"
        >
          {{ t('documents.shareWhatsApp') }}
        </button>
        <button
          type="button"
          class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-white border border-slate-300 hover:bg-slate-50 text-slate-900 font-semibold px-4"
          @click="printDocument"
        >
          {{ t('documents.print') }}
        </button>
      </div>
    </div>
  </section>
</template>
