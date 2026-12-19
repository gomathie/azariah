<script setup lang="ts">
/** The shop's invoices or receipts, newest first, found by customer or number. */
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import StatusPill from '@/components/ui/StatusPill.vue'
import { listDocuments, type DocumentFilter, type DocumentRow } from '@/features/documents/api'
import { shopInitials } from '@/features/documents/documentText'
import { useBusinessStore } from '@/stores/business'
import { friendlyDate } from '@/utils/dates'
import { errorKey } from '@/utils/errorMessage'
import { formatMoney } from '@/utils/money'

const props = defineProps<{ kind: 'invoice' | 'receipt' }>()
const { t, locale } = useI18n()
const business = useBusinessStore()

const search = ref('')
const filter = ref<DocumentFilter>('all')
const rows = ref<DocumentRow[]>([])
const more = ref(false)
const loaded = ref(false)
const loading = ref(false)
const error = ref<string | null>(null)
const filters: { id: DocumentFilter; label: string }[] = [
  { id: 'all', label: 'documents.filterAll' },
  { id: 'unpaid', label: 'documents.filterUnpaid' },
  { id: 'paid', label: 'documents.filterPaid' },
]
const narrowed = computed(() => search.value.trim() !== '' || filter.value !== 'all')
const currency = computed(() => business.current?.currency_code ?? 'GHS')

/** Only the newest question counts: an answer to an older search must not replace a later one. */
let asked = 0

async function load(after?: DocumentRow) {
  const id = business.current?.id
  if (!id) return
  const mine = ++asked
  loading.value = true
  error.value = null
  try {
    const page = await listDocuments({ businessId: id, kind: props.kind, filter: filter.value, search: search.value, after })
    if (mine !== asked) return
    rows.value = after ? [...rows.value, ...page.rows] : page.rows
    more.value = page.more
    loaded.value = true
  } catch (e) {
    if (mine === asked) error.value = t(errorKey(e))
  } finally {
    if (mine === asked) loading.value = false
  }
}

let typing: ReturnType<typeof setTimeout> | undefined
watch(search, () => {
  clearTimeout(typing)
  typing = setTimeout(() => void load(), 300)
})
watch([() => business.current?.id, filter], () => void load(), { immediate: true })
onBeforeUnmount(() => clearTimeout(typing))

/** A receipt is for money received, so it only needs a label when it was cancelled. */
function state(row: DocumentRow): { tone: 'good' | 'warn' | 'bad' | 'quiet'; label: string } | null {
  if (row.status === 'void') return { tone: 'quiet', label: t('documents.cancelled') }
  if (props.kind === 'receipt') return null
  if (row.left_minor <= 0) return { tone: 'good', label: t('documents.stampPaid') }
  if (row.left_minor < row.total_minor) return { tone: 'warn', label: t('documents.stampPartPaid') }
  return { tone: 'bad', label: t('documents.filterUnpaid') }
}
const day = (iso: string) =>
  friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
</script>

<template>
  <div class="space-y-4">
    <input
      v-model="search"
      type="search"
      :aria-label="t('documents.findOne')"
      :placeholder="t('documents.findOne')"
      maxlength="80"
      autocomplete="off"
      class="block w-full min-h-12 rounded-xl border border-slate-300 bg-white px-4 text-base text-slate-900 placeholder:text-slate-500 focus:border-brand-600 focus:ring-2 focus:ring-brand-200"
    />
    <div v-if="kind === 'invoice'" class="flex flex-wrap gap-2">
      <button
        v-for="item in filters"
        :key="item.id"
        type="button"
        :aria-pressed="filter === item.id"
        class="min-h-11 rounded-full border px-4 text-sm font-semibold"
        :class="
          filter === item.id ? 'bg-brand-700 text-white border-brand-700' : 'bg-white text-slate-700 border-slate-300 hover:bg-slate-50'
        "
        @click="filter = item.id"
      >
        {{ t(item.label) }}
      </button>
    </div>
    <AppAlert v-if="error" kind="error">
      {{ error }}
      <button type="button" class="underline font-semibold ml-2 min-h-10" @click="load()">{{ t('app.retry') }}</button>
    </AppAlert>
    <p v-if="loading && !loaded" class="text-slate-600">{{ t('app.loading') }}</p>
    <template v-if="loaded">
      <ul
        v-if="rows.length"
        class="divide-y divide-slate-200 bg-white rounded-2xl border border-slate-200 overflow-hidden"
        :aria-busy="loading || undefined"
        data-testid="document-list"
      >
        <li v-for="row in rows" :key="row.id">
          <RouterLink
            :to="{ name: 'document', params: { documentId: row.id } }"
            class="flex items-center gap-3 px-4 py-3 min-h-16 hover:bg-slate-50"
          >
            <span
              class="size-11 shrink-0 rounded-full bg-brand-50 text-brand-800 flex items-center justify-center text-sm font-bold"
              aria-hidden="true"
            >
              <template v-if="row.contact_name">{{ shopInitials(row.contact_name) }}</template>
              <AppIcon v-else name="paper" class="size-5" />
            </span>
            <span class="flex-1 min-w-0">
              <span class="block font-semibold text-slate-900 truncate">{{ row.contact_name || t('documents.noCustomer') }}</span>
              <span class="block text-sm text-slate-600">{{ row.display_number }} · {{ day(row.business_date) }}</span>
            </span>
            <span class="shrink-0 text-right space-y-1">
              <span class="block font-semibold text-slate-900 tabular-nums" :class="row.status === 'void' ? 'line-through' : ''">{{
                money(row.total_minor)
              }}</span>
              <StatusPill v-if="state(row)" :tone="state(row)!.tone">{{ state(row)!.label }}</StatusPill>
            </span>
          </RouterLink>
        </li>
      </ul>
      <p v-else-if="narrowed" class="text-slate-600">{{ t('documents.noMatch') }}</p>
      <div v-else class="space-y-3">
        <p class="text-slate-600">{{ t(kind === 'invoice' ? 'documents.noInvoices' : 'documents.noReceipts') }}</p>
        <RouterLink :to="{ name: kind === 'invoice' ? 'add-invoice' : 'add-receipt' }" class="btn btn-primary">{{
          t(kind === 'invoice' ? 'documents.makeInvoice' : 'documents.makeReceipt')
        }}</RouterLink>
      </div>
      <AppButton v-if="more" type="button" variant="secondary" block :loading="loading" @click="load(rows.at(-1))">{{
        t('documents.more')
      }}</AppButton>
    </template>
  </div>
</template>
