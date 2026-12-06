<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import DocumentCard from '@/features/documents/DocumentCard.vue'
import {
  getDocument,
  getDocumentShare,
  shareDocument,
  shareUrl,
  stopSharingDocument,
  type ShopDocument,
} from '@/features/documents/api'
import { startTrial } from '@/features/billing/api'
import { useDocumentDisplay } from '@/features/documents/useDocumentDisplay'
import { RpcError } from '@/lib/supabase/rpc'
import { useBillingStore } from '@/stores/billing'
import { useBusinessStore } from '@/stores/business'

const { t } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const billing = useBillingStore()
const paper = ref<ShopDocument | null>(null)
const error = ref<string | null>(null)
const { title, downloading, download, pdfFile, summaryLines } = useDocumentDisplay(paper)

/**
 * WhatsApp gets the PDF itself where the phone can hand a file to another app (the share sheet).
 * A web page cannot attach a file to a wa.me link, so elsewhere the link or the text is sent.
 * The file is made as soon as the document opens: some phones only allow sharing straight from
 * the tap, with no waiting in between.
 */
const readyFile = ref<File | null>(null)
function canShareFile(file: File): boolean {
  try {
    return (
      typeof navigator.share === 'function' &&
      typeof navigator.canShare === 'function' &&
      navigator.canShare({ files: [file] })
    )
  } catch {
    return false
  }
}
const sharesFiles = canShareFile(new File([''], 'x.pdf', { type: 'application/pdf' }))

// Customer link (Azaria Plus). The database decides who has Plus and makes the link.
const token = ref<string | null>(null)
/** Links work only once the database has them; until then the panel stays hidden and WhatsApp sends text. */
const linksAvailable = ref(false)
const linkBusy = ref(false)
const copied = ref(false)
const link = computed(() => (token.value ? shareUrl(token.value) : null))
const hasPlus = computed(() => billing.hasPlus)
const useLinks = computed(() => linksAvailable.value && hasPlus.value)

// Only a real document from the shop's books is ever shown. If it cannot be loaded, say so;
// never put a stand-in in its place (a made-up "paid" receipt is a forgery waiting to happen).
watch(
  [() => business.current?.id, () => route.params.documentId],
  async ([id, documentId]) => {
    if (!id || typeof documentId !== 'string') return
    error.value = null
    token.value = null
    linksAvailable.value = false
    readyFile.value = null
    try {
      paper.value = await getDocument(id, documentId)
    } catch (e) {
      paper.value = null
      error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
      return
    }
    if (sharesFiles) {
      const made = paper.value
      void pdfFile()
        .then((file) => {
          if (paper.value === made) readyFile.value = file
        })
        .catch(() => undefined)
    }
    // The link panel is extra: if Plus or the link cannot be read, the document still shows,
    // and WhatsApp falls back to sending the document as text.
    try {
      if (billing.businessId !== id) await billing.load(id)
      token.value = await getDocumentShare(id, documentId)
      linksAvailable.value = true
    } catch {
      linksAvailable.value = false
    }
  },
  { immediate: true },
)

function showError(e: unknown) {
  error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
}

async function onDownload() {
  error.value = null
  try {
    await download()
  } catch {
    error.value = t('errors.generic')
  }
}

async function ensureLink(): Promise<string> {
  const id = business.current?.id
  const doc = paper.value
  if (!id || !doc) throw new Error('no document')
  if (!token.value) token.value = await shareDocument(id, doc.document_id)
  return shareUrl(token.value)
}

/**
 * With Plus, WhatsApp sends a short message with the customer link. Without it, the document is
 * written out as text. The WhatsApp window is opened first, while the tap still counts, so phones
 * and browsers do not block it while the link is being made.
 */
async function shareWhatsApp() {
  const doc = paper.value
  if (!doc) return
  error.value = null
  if (sharesFiles) {
    try {
      linkBusy.value = true
      const file = readyFile.value ?? (await pdfFile())
      if (file && canShareFile(file)) {
        await navigator.share({
          files: [file],
          title: `${title.value} ${doc.display_number}`,
          text: t('documents.fileMessage', {
            kind: title.value,
            number: doc.display_number,
            shop: doc.business_name,
          }),
        })
        return
      }
    } catch (e) {
      // The person closed the share sheet: nothing to say. Anything else falls back to the link or the text.
      if (e instanceof DOMException && e.name === 'AbortError') return
    } finally {
      linkBusy.value = false
    }
  }
  if (!useLinks.value) {
    window.open(
      `https://wa.me/?text=${encodeURIComponent(summaryLines().join('\n'))}`,
      '_blank',
      'noopener',
    )
    return
  }
  const win = window.open('', '_blank')
  try {
    linkBusy.value = true
    const url = await ensureLink()
    const text = `${t('documents.linkMessage', { kind: title.value, number: doc.display_number, shop: doc.business_name })}\n${url}`
    const target = `https://wa.me/?text=${encodeURIComponent(text)}`
    if (win) {
      win.opener = null
      win.location.href = target
    } else {
      window.location.href = target
    }
  } catch (e) {
    win?.close()
    showError(e)
  } finally {
    linkBusy.value = false
  }
}

const canTryHere = computed(
  () => billing.status?.trial_available === true && billing.status?.can_pay === true,
)

/** Start the free trial (the database decides whether it may start), then make the link. */
async function tryAndMakeLink() {
  const id = business.current?.id
  if (!id) return
  error.value = null
  linkBusy.value = true
  try {
    await startTrial(id)
    await billing.load(id)
    await ensureLink()
  } catch (e) {
    showError(e)
    await billing.load(id).catch(() => undefined)
  } finally {
    linkBusy.value = false
  }
}

async function makeLink() {
  error.value = null
  linkBusy.value = true
  try {
    await ensureLink()
  } catch (e) {
    showError(e)
  } finally {
    linkBusy.value = false
  }
}

async function copyLink() {
  if (!link.value) return
  try {
    await navigator.clipboard.writeText(link.value)
    copied.value = true
    window.setTimeout(() => (copied.value = false), 2500)
  } catch {
    error.value = t('errors.generic')
  }
}

async function stopSharing() {
  const id = business.current?.id
  const doc = paper.value
  if (!id || !doc) return
  error.value = null
  linkBusy.value = true
  try {
    await stopSharingDocument(id, doc.document_id)
    token.value = null
  } catch (e) {
    showError(e)
  } finally {
    linkBusy.value = false
  }
}
</script>

<template>
  <PageHeader :title="title" back />
  <section class="p-4 md:p-6 space-y-4 max-w-lg mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <DocumentCard v-if="paper" :paper="paper" />

    <!-- Two ways to send it: a PDF to keep, or straight to WhatsApp. -->
    <div v-if="paper" class="grid grid-cols-2 gap-3">
      <button
        type="button"
        class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4 disabled:opacity-50"
        :disabled="downloading"
        @click="onDownload"
      >
        <svg
          class="size-5 shrink-0"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2"
          stroke-linecap="round"
          stroke-linejoin="round"
          aria-hidden="true"
        >
          <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
          <polyline points="7 10 12 15 17 10"></polyline>
          <line x1="12" y1="15" x2="12" y2="3"></line>
        </svg>
        <span>{{ downloading ? t('documents.making') : t('documents.downloadPdf') }}</span>
      </button>
      <button
        type="button"
        class="min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-emerald-700 hover:bg-emerald-800 text-white font-semibold px-4 disabled:opacity-50"
        :aria-label="t('documents.shareWhatsApp')"
        :disabled="linkBusy"
        @click="shareWhatsApp"
      >
        <svg class="size-5 shrink-0" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
          <path
            d="M12 2a10 10 0 0 0-8.66 15l-1.3 4.76 4.88-1.28A10 10 0 1 0 12 2zm0 18.2a8.2 8.2 0 0 1-4.18-1.15l-.3-.18-2.9.76.78-2.83-.2-.3A8.2 8.2 0 1 1 12 20.2zm4.5-6.14c-.25-.12-1.46-.72-1.69-.8s-.39-.12-.55.12-.63.8-.78.96-.29.19-.53.06a6.7 6.7 0 0 1-3.32-2.9c-.25-.43.25-.4.72-1.33a.45.45 0 0 0-.02-.43c-.06-.12-.55-1.33-.76-1.82s-.4-.41-.55-.42h-.47a.9.9 0 0 0-.65.3 2.74 2.74 0 0 0-.85 2.03 4.75 4.75 0 0 0 1 2.53 10.9 10.9 0 0 0 4.17 3.68c1.55.67 2.16.73 2.94.61a2.5 2.5 0 0 0 1.65-1.16 2 2 0 0 0 .14-1.16c-.06-.1-.22-.16-.47-.28z"
          />
        </svg>
        <span>{{ t('documents.whatsapp') }}</span>
      </button>
    </div>
    <p v-if="paper && sharesFiles" class="text-sm text-slate-600" data-testid="document-send-hint">
      {{ t('documents.sendHint') }}
    </p>

    <!-- Customer link: Azaria Plus. -->
    <div
      v-if="paper && linksAvailable"
      class="rounded-2xl border border-slate-200 bg-white px-4 py-4 space-y-3"
    >
      <div class="flex items-center justify-between gap-3">
        <h2 class="font-semibold text-slate-900">{{ t('documents.linkTitle') }}</h2>
        <span
          class="text-xs font-bold rounded-full px-2 py-0.5 bg-amber-50 text-amber-900 border border-amber-300"
          >Plus</span
        >
      </div>

      <template v-if="hasPlus && link">
        <p class="text-sm text-slate-600">{{ t('documents.linkOn') }}</p>
        <p
          class="text-sm font-mono break-all rounded-lg bg-slate-50 border border-slate-200 px-3 py-2 text-slate-900"
        >
          {{ link }}
        </p>
        <div class="grid grid-cols-2 gap-3">
          <button
            type="button"
            class="min-h-12 rounded-xl border border-slate-300 bg-white hover:bg-slate-50 font-semibold text-slate-900"
            @click="copyLink"
          >
            {{ copied ? t('documents.linkCopied') : t('documents.copyLink') }}
          </button>
          <button
            type="button"
            class="min-h-12 rounded-xl border border-rose-300 bg-white hover:bg-rose-50 font-semibold text-rose-800 disabled:opacity-50"
            :disabled="linkBusy"
            @click="stopSharing"
          >
            {{ t('documents.stopSharing') }}
          </button>
        </div>
      </template>

      <template v-else-if="hasPlus">
        <p class="text-sm text-slate-600">{{ t('documents.linkIntro') }}</p>
        <button
          type="button"
          class="w-full min-h-12 rounded-xl border border-brand-500 bg-white hover:bg-brand-50 font-semibold text-brand-800 disabled:opacity-50"
          :disabled="linkBusy"
          @click="makeLink"
        >
          {{ t('documents.makeLink') }}
        </button>
      </template>

      <template v-else>
        <p class="text-sm text-slate-600">{{ t('documents.linkNeedsPlus') }}</p>
        <!-- An owner who has not used the free trial can start it here and get the link at once. -->
        <template v-if="canTryHere">
          <button
            type="button"
            data-testid="link-try"
            class="w-full min-h-12 rounded-xl bg-brand-700 hover:bg-brand-800 font-semibold text-white disabled:opacity-50"
            :disabled="linkBusy"
            @click="tryAndMakeLink"
          >
            {{ t('documents.linkTry') }}
          </button>
          <p class="text-sm text-slate-600 text-center">{{ t('documents.linkTryHint') }}</p>
        </template>
        <RouterLink
          :to="{ name: 'plus' }"
          class="block text-center min-h-12 leading-[3rem] rounded-xl border border-brand-500 bg-white hover:bg-brand-50 font-semibold text-brand-800"
        >
          {{ t('documents.seePlus') }}
        </RouterLink>
      </template>
    </div>
  </section>
</template>
