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

</script>

<template>
  <PageHeader :title="title" back />
  <section class="p-4 md:p-6 space-y-4 max-w-lg mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <article
      v-if="paper"
      class="relative bg-white rounded-2xl overflow-hidden border border-slate-200 shadow-[0_1px_2px_rgba(15,23,42,0.06),0_8px_24px_rgba(15,23,42,0.06)]"
    >
      <!-- Accent ribbon across the top. -->
      <div class="h-2 bg-gradient-to-r from-brand-700 via-emerald-600 to-brand-800" aria-hidden="true" />

      <!-- Faint watermark: the document's own name, nothing more. -->
      <div class="absolute inset-0 flex items-center justify-center pointer-events-none select-none overflow-hidden" aria-hidden="true">
        <span class="text-slate-100 font-black text-5xl tracking-widest uppercase -rotate-45 whitespace-nowrap">{{ title }}</span>
      </div>

      <div class="relative px-6 py-6 space-y-5">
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
              <p class="mt-1 flex flex-wrap items-center gap-2">
                <span class="text-xs font-mono font-bold text-brand-900 bg-brand-50 border border-brand-200 rounded px-2 py-0.5">
                  {{ paper.display_number }}
                </span>
                <span class="text-sm text-slate-600">{{ title }}</span>
              </p>
              <p v-if="paper.business_phone" class="mt-1 text-sm text-slate-600">{{ paper.business_phone }}</p>
            </div>
          </div>
          <span class="shrink-0 text-xs font-bold border rounded-full px-2.5 py-1" :class="stampClass">{{ stamp }}</span>
        </header>

        <div class="border-t border-dashed border-slate-300" aria-hidden="true" />

        <dl class="grid grid-cols-2 gap-x-3 gap-y-4">
          <div>
            <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.date') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ niceDate(paper.business_date) }}</dd>
          </div>
          <div v-if="paper.paid_into">
            <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.paidInto') }}</dt>
            <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ paper.paid_into }}</dd>
          </div>
          <div v-if="paper.contact_name" class="col-span-2">
            <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">
              {{ paper.kind === 'invoice' ? t('documents.billTo') : t('documents.customer') }}
            </dt>
            <dd class="mt-0.5 text-sm font-bold text-slate-900 break-words">{{ paper.contact_name }}</dd>
          </div>
        </dl>

        <div v-if="paper.description" class="rounded-xl bg-slate-50 border border-slate-200 px-4 py-3.5 space-y-1">
          <p class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.details') }}</p>
          <p class="text-sm font-semibold text-slate-900 break-words">{{ paper.description }}</p>
        </div>

        <!-- The amount, in a dark card. The tick shows only when nothing is owed. -->
        <div class="rounded-xl bg-gradient-to-br from-brand-900 to-slate-900 text-white px-5 py-4 flex items-center justify-between gap-3 shadow-sm">
          <div class="min-w-0">
            <p class="text-xs font-semibold uppercase tracking-wide text-brand-100">
              {{ paper.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived') }}
            </p>
            <p class="mt-0.5 text-3xl font-extrabold tracking-tight break-words">{{ money(paper.total_minor) }}</p>
          </div>
          <span
            v-if="state === 'paid'"
            class="size-10 shrink-0 rounded-full bg-white/15 flex items-center justify-center"
            :aria-label="stamp"
            role="img"
          >
            <svg class="size-5 text-emerald-300" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
              <polyline points="20 6 9 17 4 12"></polyline>
            </svg>
          </span>
        </div>

        <dl v-if="paper.kind === 'invoice'" class="space-y-2.5 text-sm">
          <div class="flex justify-between gap-3">
            <dt class="text-slate-600">{{ t('documents.moneyReceived') }}</dt>
            <dd class="font-semibold text-slate-900">{{ money(paper.received_minor) }}</dd>
          </div>
          <div v-if="paper.outstanding_minor > 0" class="flex justify-between items-baseline gap-3 pt-2.5 border-t-2 border-slate-900">
            <dt class="font-bold text-slate-900">{{ t('documents.customerOwes') }}</dt>
            <dd class="text-xl font-extrabold text-brand-800">{{ money(paper.outstanding_minor) }}</dd>
          </div>
        </dl>

        <p v-if="state === 'cancelled'" class="text-sm font-bold text-rose-800">{{ t('documents.cancelled') }}</p>

        <div class="border-t border-dashed border-slate-300" aria-hidden="true" />

        <footer class="text-center space-y-1">
          <p class="text-sm font-semibold text-slate-900">{{ t('documents.thanks') }}</p>
          <p class="text-xs text-slate-600">{{ t('documents.madeWith') }}</p>
        </footer>
      </div>
    </article>

    <!-- Two ways to send it: a PDF to keep, or straight to WhatsApp. -->
    <div v-if="paper" class="grid grid-cols-2 gap-3">
      <button
        type="button"
        class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4 disabled:opacity-50"
        :disabled="downloading"
        @click="download"
      >
        <svg class="size-5 shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
          <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
          <polyline points="7 10 12 15 17 10"></polyline>
          <line x1="12" y1="15" x2="12" y2="3"></line>
        </svg>
        <span>{{ downloading ? t('documents.making') : t('documents.downloadPdf') }}</span>
      </button>
      <button
        type="button"
        class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold px-4"
        :aria-label="t('documents.shareWhatsApp')"
        @click="shareWhatsApp"
      >
        <svg class="size-5 shrink-0" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
          <path d="M12 2a10 10 0 0 0-8.66 15l-1.3 4.76 4.88-1.28A10 10 0 1 0 12 2zm0 18.2a8.2 8.2 0 0 1-4.18-1.15l-.3-.18-2.9.76.78-2.83-.2-.3A8.2 8.2 0 1 1 12 20.2zm4.5-6.14c-.25-.12-1.46-.72-1.69-.8s-.39-.12-.55.12-.63.8-.78.96-.29.19-.53.06a6.7 6.7 0 0 1-3.32-2.9c-.25-.43.25-.4.72-1.33a.45.45 0 0 0-.02-.43c-.06-.12-.55-1.33-.76-1.82s-.4-.41-.55-.42h-.47a.9.9 0 0 0-.65.3 2.74 2.74 0 0 0-.85 2.03 4.75 4.75 0 0 0 1 2.53 10.9 10.9 0 0 0 4.17 3.68c1.55.67 2.16.73 2.94.61a2.5 2.5 0 0 0 1.65-1.16 2 2 0 0 0 .14-1.16c-.06-.1-.22-.16-.47-.28z" />
        </svg>
        <span>{{ t('documents.whatsapp') }}</span>
      </button>
    </div>
  </section>
</template>
