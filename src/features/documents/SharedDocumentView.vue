<script setup lang="ts">
/**
 * What a customer sees through a share link (/r/:token): one invoice or receipt, read-only,
 * without signing in. The database returns it only for an active link, as it stands in the books
 * now. Anything else (a wrong, stopped or broken link, or no network) is said plainly: this page
 * never shows a stand-in document.
 */
import { onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import DocumentCard from '@/features/documents/DocumentCard.vue'
import { getSharedDocument } from '@/features/documents/api'
import { useDocumentDisplay, type DisplayDocument } from '@/features/documents/useDocumentDisplay'
import { RpcError } from '@/lib/supabase/rpc'

const { t } = useI18n()
const route = useRoute()
const paper = ref<DisplayDocument | null>(null)
const loading = ref(true)
const problem = ref<'missing' | 'network' | null>(null)
const failedDownload = ref(false)
const { downloading, download } = useDocumentDisplay(paper)

watch(
  () => route.params.token,
  async (token) => {
    if (typeof token !== 'string') return
    loading.value = true
    problem.value = null
    try {
      paper.value = await getSharedDocument(token)
      if (!paper.value) problem.value = 'missing'
    } catch (e) {
      paper.value = null
      problem.value = e instanceof RpcError && e.code === 'network' ? 'network' : 'missing'
    } finally {
      loading.value = false
    }
  },
  { immediate: true },
)

// A customer's receipt is nobody else's business: ask search engines not to list it.
let robots: HTMLMetaElement | null = null
onMounted(() => {
  robots = document.createElement('meta')
  robots.name = 'robots'
  robots.content = 'noindex, nofollow'
  document.head.appendChild(robots)
})
onBeforeUnmount(() => robots?.remove())

async function onDownload() {
  failedDownload.value = false
  try {
    await download()
  } catch {
    failedDownload.value = true
  }
}
</script>

<template>
  <main class="min-h-dvh bg-slate-100 px-4 py-6">
    <div class="max-w-lg mx-auto space-y-4">
      <p v-if="loading" class="text-center text-slate-600 py-16" role="status">{{ t('documents.sharedLoading') }}</p>

      <div v-else-if="problem" class="rounded-2xl bg-white border border-slate-200 px-6 py-10 text-center space-y-2" role="alert">
        <p class="text-lg font-semibold text-slate-900">
          {{ problem === 'network' ? t('documents.sharedOffline') : t('documents.sharedMissing') }}
        </p>
        <p class="text-sm text-slate-600">
          {{ problem === 'network' ? t('documents.sharedOfflineHint') : t('documents.sharedMissingHint') }}
        </p>
      </div>

      <template v-else-if="paper">
        <DocumentCard :paper="paper" />
        <button
          type="button"
          class="w-full min-h-12 inline-flex items-center justify-center gap-2 rounded-2xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4 disabled:opacity-50"
          :disabled="downloading"
          @click="onDownload"
        >
          <svg class="size-5 shrink-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
            <polyline points="7 10 12 15 17 10"></polyline>
            <line x1="12" y1="15" x2="12" y2="3"></line>
          </svg>
          <span>{{ downloading ? t('documents.making') : t('documents.downloadPdf') }}</span>
        </button>
        <p v-if="failedDownload" class="text-sm text-rose-800 text-center" role="alert">{{ t('errors.generic') }}</p>
      </template>

      <footer class="flex items-center justify-center gap-2 pt-2 text-xs text-slate-600">
        <BrandMark class="size-5" />
        <span>{{ t('documents.sharedFooter') }}</span>
      </footer>
    </div>
  </main>
</template>
