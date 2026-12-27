<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import { getTransaction, reverseTransaction, type DaybookRow } from '@/features/daybook/api'
import { changeRoute, mayOfferChange } from '@/features/daybook/changeEntry'
import { issueDocument } from '@/features/documents/api'
import { expenseLines, type ExpenseLine } from '@/features/expenses/api'
import { listAttachments, signedPaperUrl, type PaperAttachment } from '@/features/tools/paperApi'
import { useFeatures } from '@/features/tools/features'
import { getClosedBooks, type ClosedBooks } from '@/features/settings/closedBooks'
import { RpcError } from '@/lib/supabase/rpc'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const business = useBusinessStore()
const auth = useAuthStore()
const features = useFeatures()
const row = ref<DaybookRow | null>(null)
const reason = ref('')
const error = ref<string | null>(null)
const loading = ref(false)
const paperLoading = ref(false)
const papers = ref<{ meta: PaperAttachment; url: string }[]>([])
/** Closed days. Unknown (offline, or an older database) behaves as open: the database refuses anyway. */
const books = ref<ClosedBooks | null>(null)
watch(
  () => business.current?.id,
  async (id) => {
    books.value = null
    if (!id) return
    try {
      books.value = await getClosedBooks(id)
    } catch {
      books.value = null
    }
  },
  { immediate: true },
)
const closed = computed(() => !!books.value?.closed_on && !!row.value && row.value.business_date <= books.value.closed_on)

const canReverse = computed(() => {
  if (row.value?.status !== 'posted') return false
  if (closed.value) return books.value?.may_change === true
  return business.current?.role === 'owner' || business.current?.role === 'manager'
})

/** Change this entry: the owner or a manager, or staff for their own entry of today (design 2026-12-18). */
const changeTo = computed(() => {
  const r = row.value
  if (!r || r.status !== 'posted') return null
  if (closed.value) return books.value?.may_change ? changeRoute(r) : null
  if (!mayOfferChange(r, business.current?.role, auth.user?.id, business.current?.timezone)) return null
  return changeRoute(r)
})

/** Edit this sale, Edit this expense, or Edit this entry for the other kinds. */
const changeLabel = computed(() => {
  const kind = row.value?.kind
  if (kind === 'sale') return t('sale.change.open')
  if (kind === 'expense' || kind === 'stock_purchase') return t('change.expenseOpen')
  return t('change.open')
})

/** What was bought, for a spending entry that listed it (ADR-018). */
const boughtLines = ref<ExpenseLine[]>([])
async function loadBought(businessId: string, transactionId: string, kind: string) {
  boughtLines.value = []
  if (kind !== 'expense' && kind !== 'stock_purchase') return
  try {
    boughtLines.value = await expenseLines(businessId, transactionId)
  } catch {
    // The lines are extra detail; the entry still shows without them.
  }
}
const money = (minor: number) => formatMoney(BigInt(minor), business.current?.currency_code ?? 'GHS', locale.value)
const count = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(value)

async function loadPapers(businessId: string, transactionId: string) {
  papers.value = []
  await features.ensure()
  if (!features.has('paper')) return
  try {
    const list = await listAttachments(businessId, transactionId)
    const withUrls: { meta: PaperAttachment; url: string }[] = []
    for (const meta of list) {
      const url = await signedPaperUrl(meta.storage_path)
      if (url) withUrls.push({ meta, url })
    }
    papers.value = withUrls
  } catch {
    // A missing photo must not block the entry screen.
  }
}

watch(
  [() => business.current?.id, () => route.params.transactionId],
  async ([id, transactionId]) => {
    if (!id || typeof transactionId !== 'string') return
    error.value = null
    try {
      const found = await getTransaction(id, transactionId)
      row.value = found
      await Promise.all([loadPapers(id, transactionId), found ? loadBought(id, transactionId, found.kind) : undefined])
    } catch {
      error.value = t('errors.generic')
    }
  },
  { immediate: true },
)

async function makePaper(kind: 'invoice' | 'receipt') {
  const current = business.current
  const transactionId = route.params.transactionId
  if (!current || typeof transactionId !== 'string') return
  paperLoading.value = true
  error.value = null
  try {
    const paper = await issueDocument(current.id, transactionId, kind, row.value?.contact_id ?? null)
    await router.push({ name: 'document', params: { documentId: paper.document_id } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    paperLoading.value = false
  }
}

async function reverse() {
  const current = business.current
  const transactionId = route.params.transactionId
  if (!current || typeof transactionId !== 'string' || reason.value.trim().length === 0) {
    error.value = t('errors.required')
    return
  }
  loading.value = true
  error.value = null
  try {
    await reverseTransaction(current.id, transactionId, reason.value.trim())
    row.value = await getTransaction(current.id, transactionId)
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <PageHeader :title="row ? t(`daybook.kinds.${row.kind}`) : t('daybook.title')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <template v-if="row">
      <p class="text-2xl font-semibold">
        {{ formatMoney(BigInt(row.amount_minor), business.current?.currency_code ?? 'GHS', locale) }}
      </p>
      <p>{{ row.business_date }}</p>
      <p v-if="row.description">{{ row.description }}</p>
      <section v-if="boughtLines.length" class="rounded-xl border border-slate-200 bg-white" data-testid="tx-bought-lines">
        <h2 class="px-4 pt-3 text-sm font-medium text-slate-700">{{ t('expense.lines.title') }}</h2>
        <ul class="divide-y divide-slate-200">
          <li v-for="(line, i) in boughtLines" :key="i" class="px-4 py-2 flex items-baseline justify-between gap-3">
            <span class="min-w-0">
              <span class="block text-slate-900 break-words">{{ line.name }}</span>
              <span class="block text-sm text-slate-600 tabular-nums">{{ count(line.quantity) }} × {{ money(line.unit_price_minor) }}</span>
            </span>
            <span class="shrink-0 font-semibold tabular-nums text-slate-900">{{ money(line.line_minor) }}</span>
          </li>
        </ul>
      </section>
      <p v-if="row.prescription_ref" class="text-sm font-medium text-brand-800" data-testid="tx-rx-ref">
        {{ t('tools.pharmacy.rxRef') }}: {{ row.prescription_ref }}
      </p>
      <div v-if="papers.length" class="space-y-2" data-testid="paper-thumbs">
        <p class="text-sm font-medium text-slate-700">{{ t('tools.paper.attached') }}</p>
        <a
          v-for="item in papers"
          :key="item.meta.attachment_id"
          :href="item.url"
          target="_blank"
          rel="noopener noreferrer"
          class="block"
        >
          <img
            :src="item.url"
            alt=""
            class="w-full max-h-56 object-contain rounded-xl border border-slate-200 bg-white"
          />
        </a>
      </div>
      <AppAlert v-if="row.status === 'reversed'" kind="warning">{{ t('daybook.reversed') }}</AppAlert>
      <div v-if="row.status === 'posted' && (row.kind === 'sale' || row.kind === 'collection')" class="flex flex-col md:flex-row gap-2">
        <AppButton
          v-if="row.kind === 'sale'"
          type="button"
          block
          class="md:w-auto"
          :loading="paperLoading"
          @click="makePaper('invoice')"
          >{{ t('documents.makeInvoice') }}</AppButton
        >
        <AppButton
          type="button"
          block
          class="md:w-auto"
          variant="secondary"
          :loading="paperLoading"
          @click="makePaper('receipt')"
          >{{ t('documents.makeReceipt') }}</AppButton
        >
      </div>
      <!-- Fix a saved entry in one step (designs 2026-12-14-change-sale and 2026-12-18-change-entries). -->
      <p v-if="closed && row.status === 'posted'" class="text-sm text-slate-600" data-testid="closed-day">
        {{ t(books?.may_change ? 'closeBooks.entryYours' : 'closeBooks.entryClosed') }}
      </p>
      <RouterLink
        v-if="changeTo"
        :to="changeTo"
        class="btn btn-secondary w-full md:w-auto"
        :data-testid="row.kind === 'sale' ? 'change-sale' : 'change-entry'"
        >{{ changeLabel }}</RouterLink
      >
      <form v-if="canReverse" class="space-y-3 md:max-w-[40rem]" @submit.prevent="reverse">
        <AppInput v-model="reason" :label="t('daybook.reverseReason')" />
        <AppButton type="submit" variant="danger" :loading="loading">{{ t('daybook.reverse') }}</AppButton>
      </form>
    </template>
  </section>
</template>
