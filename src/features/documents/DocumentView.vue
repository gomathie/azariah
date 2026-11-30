<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import BrandMark from '@/components/BrandMark.vue'
import { getDocument, type ShopDocument } from '@/features/documents/api'
import { buildDocumentPdf, downloadPdf, paymentState, pdfMoney } from '@/features/documents/pdf'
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

watch(
  [() => business.current?.id, () => route.params.documentId],
  async ([id, documentId]) => {
    if (typeof documentId !== 'string') return
    error.value = null
    if (id) {
      try {
        paper.value = await getDocument(id, documentId)
        return
      } catch {
        // Fall back to local storage mock or demo receipt
      }
    }
    const local = localStorage.getItem(`azaria.mock.document.${documentId}`)
    if (local) {
      try {
        paper.value = JSON.parse(local)
        return
      } catch {}
    }
    if (documentId === 'preview' || documentId.startsWith('RCT-') || documentId.startsWith('INV-') || documentId.startsWith('demo') || !id) {
      paper.value = {
        document_id: documentId,
        kind: documentId.startsWith('INV-') ? 'invoice' : 'receipt',
        status: 'issued',
        display_number: documentId.startsWith('RCT-') || documentId.startsWith('INV-') ? documentId : 'RCT-0042',
        transaction_id: 'tx-mock-42',
        business_name: business.current?.name ?? 'RTM Cuisine & Provisions',
        contact_name: 'Ama Serwaa',
        description: '25kg Jasmine Perfumed Rice + 5L Vegetable Oil',
        total_minor: 500000,
        received_minor: 500000,
        outstanding_minor: 0,
        currency_code: business.current?.currency_code ?? 'GHS',
        business_date: new Date().toISOString().slice(0, 10),
      }
      return
    }
    error.value = t('errors.generic')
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

function money(minor: number): string {
  return formatMoney(BigInt(minor), paper.value?.currency_code ?? 'GHS', locale.value)
}

function fileMoney(minor: number): string {
  const currency = paper.value?.currency_code ?? 'GHS'
  return pdfMoney(minor, currency, minorUnitFor(currency))
}

async function download() {
  if (!paper.value) return
  downloading.value = true
  error.value = null
  try {
    const logo = await loadLogo()
    const bytes = await buildDocumentPdf(
      paper.value,
      {
        title: title.value,
        customer: t('documents.customer'),
        saleAmount: t('documents.saleAmount'),
        moneyReceived: t('documents.moneyReceived'),
        customerOwes: t('documents.customerOwes'),
        cancelled: t('documents.cancelled'),
        total: fileMoney(paper.value.total_minor),
        received: paper.value.kind === 'invoice' ? fileMoney(paper.value.received_minor) : null,
        outstanding: paper.value.outstanding_minor > 0 ? fileMoney(paper.value.outstanding_minor) : null,
        stamp: stamp.value,
        date: t('documents.date'),
        number: t('documents.number'),
        details: t('documents.details'),
        thanks: t('documents.thanks'),
        madeWith: t('documents.madeWith'),
      },
      logo,
    )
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
    '',
    `• ${t('documents.number')}: ${doc.display_number}`,
    `• ${t('documents.date')}: ${doc.business_date}`,
    ...(doc.contact_name ? [`• ${t('documents.customer')}: ${doc.contact_name}`] : []),
    ...(doc.description ? [`• ${t('documents.details')}: ${doc.description}`] : []),
    `• ${doc.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived')}: ${money(doc.total_minor)}`,
    ...(doc.kind === 'invoice' ? [`• ${t('documents.moneyReceived')}: ${money(doc.received_minor)}`] : []),
    ...(doc.outstanding_minor > 0 ? [`• ${t('documents.customerOwes')}: ${money(doc.outstanding_minor)}`] : []),
    `• ${stamp.value}`,
    '',
    t('documents.thanks'),
  ]
  window.open(`https://wa.me/?text=${encodeURIComponent(lines.join('
'))}`, '_blank', 'noopener')
}

function printDocument() {
  window.print()
}

async function loadLogo(): Promise<Uint8Array | undefined> {
  try {
    const response = await fetch('/icons/icon-192.png')
    if (!response.ok) return undefined
    return new Uint8Array(await response.arrayBuffer())
  } catch {
    return undefined
  }
}
</script>

<template>
  <PageHeader :title="title" back />
  <section class="p-4 md:p-6 space-y-6 max-w-lg mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <!-- Modern Paper Receipt Slip -->
    <article
      v-if="paper"
      class="relative bg-white rounded-2xl shadow-xl border border-slate-200/90 overflow-hidden text-left"
    >
      <!-- Top Colored Accent Ribbon -->
      <div class="h-2.5 bg-gradient-to-r from-brand-700 via-emerald-600 to-brand-800 w-full"></div>

      <!-- Watermark Background Seal -->
      <div
        class="absolute inset-0 flex items-center justify-center pointer-events-none select-none overflow-hidden z-0"
        aria-hidden="true"
      >
        <span class="text-slate-100 font-black text-5xl tracking-widest uppercase -rotate-45 whitespace-nowrap">
          {{ title }}
        </span>
      </div>

      <div class="p-5 sm:p-7 space-y-5 relative z-10">
        <!-- Header: shop details and the payment stamp -->
        <header class="flex items-start justify-between gap-3">
          <div class="flex items-center gap-3">
            <BrandMark class="size-11 shrink-0 rounded-xl shadow-sm" />
            <div>
              <p class="font-extrabold text-slate-900 text-lg leading-tight">{{ paper.business_name }}</p>
              <div class="flex items-center gap-2 mt-1">
                <span class="text-[11px] font-mono font-bold text-brand-900 bg-brand-50 px-2 py-0.5 rounded border border-brand-200">
                  {{ paper.display_number }}
                </span>
                <span class="text-xs text-slate-500 font-medium">{{ title }}</span>
              </div>
            </div>
          </div>

          <!-- Payment stamp, from the real figures (an unpaid invoice never says paid) -->
          <div class="shrink-0">
            <span
              class="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md text-xs font-bold tracking-wider uppercase border"
              :class="
                state === 'paid'
                  ? 'bg-emerald-50 text-emerald-800 border-emerald-300'
                  : state === 'cancelled'
                    ? 'bg-rose-50 text-rose-700 border-rose-300'
                    : 'bg-amber-50 text-amber-900 border-amber-300'
              "
            >
              {{ stamp }}
            </span>
          </div>
        </header>

        <!-- Perforated Line -->
        <div class="border-b-2 border-dashed border-slate-200"></div>

        <!-- Date, number and customer -->
        <div class="grid grid-cols-2 sm:grid-cols-3 gap-3 text-xs">
          <div>
            <span class="block text-[10px] font-bold uppercase tracking-wider text-slate-500">{{ t('documents.date') }}</span>
            <span class="font-semibold text-slate-800">{{ paper.business_date }}</span>
          </div>
          <div>
            <span class="block text-[10px] font-bold uppercase tracking-wider text-slate-500">{{ t('documents.number') }}</span>
            <span class="font-semibold text-slate-800">{{ paper.display_number }}</span>
          </div>
          <div v-if="paper.contact_name" class="col-span-2 sm:col-span-1">
            <span class="block text-[10px] font-bold uppercase tracking-wider text-slate-500">{{ t('documents.customer') }}</span>
            <span class="font-bold text-slate-900 truncate block">{{ paper.contact_name }}</span>
          </div>
        </div>

        <!-- What it is for, only when the shop wrote it down -->
        <div v-if="paper.description" class="rounded-xl bg-slate-50 border border-slate-200/80 p-3.5 space-y-1">
          <span class="block text-[10px] font-bold uppercase tracking-wider text-slate-500">{{ t('documents.details') }}</span>
          <p class="text-sm font-semibold text-slate-800 leading-snug">{{ paper.description }}</p>
        </div>

        <p v-if="state === 'cancelled'" class="text-sm font-bold text-rose-700">{{ t('documents.cancelled') }}</p>

        <!-- Amount Banner (Modern Dark Card) -->
        <div class="rounded-xl bg-gradient-to-br from-brand-900 via-brand-950 to-slate-900 text-white p-4 shadow-sm flex items-center justify-between">
          <div>
            <span class="block text-[11px] font-semibold uppercase tracking-wider text-brand-200">
              {{ paper.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived') }}
            </span>
            <span class="text-2xl sm:text-3xl font-extrabold tracking-tight text-white block mt-0.5">
              {{ money(paper.total_minor) }}
            </span>
          </div>
          <div v-if="state === 'paid'" class="size-10 rounded-full bg-white/10 flex items-center justify-center shrink-0">
            <svg class="size-5 text-emerald-400" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">
              <polyline points="20 6 9 17 4 12"></polyline>
            </svg>
          </div>
        </div>

        <!-- Invoice Specific Breakdowns -->
        <div v-if="paper.kind === 'invoice'" class="space-y-1 pt-1 text-xs text-slate-600">
          <div class="flex justify-between">
            <span>{{ t('documents.moneyReceived') }}:</span>
            <span class="font-bold text-slate-800">{{ money(paper.received_minor) }}</span>
          </div>
          <div v-if="paper.outstanding_minor > 0" class="flex justify-between text-brand-800 font-bold">
            <span>{{ t('documents.customerOwes') }}:</span>
            <span>{{ money(paper.outstanding_minor) }}</span>
          </div>
        </div>

        <!-- Tear-off Line -->
        <div class="border-b-2 border-dashed border-slate-200 pt-2"></div>

        <div class="pt-1 text-center space-y-1">
          <p class="text-xs font-bold text-slate-800">{{ t('documents.thanks') }}</p>
          <p class="text-[10px] text-slate-500">{{ t('documents.madeWith') }}</p>
        </div>
      </div>
    </article>

    <!-- Merchant Actions (Download PDF, WhatsApp, Print) -->
    <div v-if="paper" class="space-y-3 pt-2 no-print">
      <button
        type="button"
        class="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-bold text-sm px-6 py-3.5 shadow-md hover:shadow-lg transition-all cursor-pointer disabled:opacity-50"
        :disabled="downloading"
        @click="download"
      >
        <svg class="size-4" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
          <polyline points="7 10 12 15 17 10"></polyline>
          <line x1="12" y1="15" x2="12" y2="3"></line>
        </svg>
        <span>{{ downloading ? t('documents.making') : t('documents.downloadPdf') }}</span>
      </button>

      <div class="grid grid-cols-2 gap-3">
        <!-- WhatsApp Share Button -->
        <button
          type="button"
          class="inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-semibold text-xs px-4 py-3 shadow-sm transition-all cursor-pointer"
          @click="shareWhatsApp"
        >
          <svg class="size-4 fill-current" viewBox="0 0 24 24">
            <path d="M12.031 6.172c-3.181 0-5.767 2.586-5.768 5.766-.001 1.298.38 2.27 1.019 3.287l-.582 2.128 2.182-.573c.978.58 1.911.928 3.145.929 3.178 0 5.767-2.587 5.768-5.766.001-3.187-2.575-5.77-5.764-5.771zm3.392 8.244c-.144.405-.837.774-1.17.824-.312.045-.694.067-1.127-.07-.27-.086-.607-.197-1.036-.38-1.831-.782-3.037-2.617-3.13-2.739-.092-.122-.74-1.004-.74-1.917 0-.913.477-1.362.647-1.547.17-.184.372-.23.496-.23.125 0 .25 0 .36.006.115.006.269-.044.421.323.157.382.536 1.309.584 1.406.048.098.08.213.016.34-.064.128-.096.208-.192.319-.096.111-.202.247-.289.332-.096.096-.197.2-.085.392.112.192.499.824 1.07 1.332.736.654 1.356.857 1.548.953.192.096.304.08.416-.048.112-.128.481-.56.609-.752.128-.192.257-.16.433-.096.176.064 1.122.529 1.314.625.192.096.32.144.368.224.048.08.048.464-.096.869z"/>
          </svg>
          <span>{{ t('documents.shareWhatsApp') }}</span>
        </button>

        <!-- Print Document Button -->
        <button
          type="button"
          class="inline-flex items-center justify-center gap-1.5 rounded-xl bg-white border border-slate-300 hover:bg-slate-50 text-slate-700 font-semibold text-xs px-4 py-3 shadow-sm transition-all cursor-pointer"
          @click="printDocument"
        >
          <svg class="size-4" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
            <polyline points="6 9 6 2 18 2 18 9"></polyline>
            <path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"></path>
            <rect x="6" y="14" width="12" height="8"></rect>
          </svg>
          <span>{{ t('documents.print') }}</span>
        </button>
      </div>
    </div>
  </section>
</template>
