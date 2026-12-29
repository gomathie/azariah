<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import CustomerPicker from '@/features/customers/CustomerPicker.vue'
import { issueDocument } from '@/features/documents/api'
import { getDaybook, type DaybookRow } from '@/features/daybook/api'
import { dropProvisionalReceipt, keepProvisionalReceipt } from '@/features/documents/provisional'
import { useAuthStore } from '@/stores/auth'
import { createSale } from '@/features/sales/api'
import SaleLines from '@/features/sales/SaleLines.vue'
import SaleDiscount from '@/features/sales/SaleDiscount.vue'
import { discountForSale, discountMinor, discountProblem, type DiscountEntry } from '@/features/sales/discount'
import { usePlus } from '@/features/easy/plus'
import { lineIsComplete, linesTotal, type SaleLine } from '@/features/sales/lines'
import { isSavedOnDevice } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const auth = useAuthStore()

const source = ref<'now' | 'daybook'>('now')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const contactId = ref<string | null>(null)
const description = ref('')
const when = ref(nowLocalInput())
const rows = ref<DaybookRow[]>([])
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)
const transactionId = ref<string | null>(null)
/** What was sold, line by line (ADR-018). While there is a line the amount is their total. */
const saleLines = ref<SaleLine[]>([])
watch(saleLines, (now, before) => {
  if (now.length > 0) amount.value = linesTotal(now)
  else if (before.length > 0) amount.value = null
})
/** One discount on the whole sale (Azaria Premium). `amount` stays the subtotal. */
const { hasPlus } = usePlus()
const discount = ref<DiscountEntry | null>(null)
/** What the customer pays: the subtotal less a usable discount. */
const toPay = computed(() => {
  if (amount.value === null) return null
  const off = discountMinor(amount.value, discount.value)
  return off !== null && off > 0n && off < amount.value ? amount.value - off : amount.value
})

// Load the provisional receipt page while the network is still here, so it can open offline.
onMounted(() => {
  void import('@/features/documents/ProvisionalReceiptView.vue').catch(() => undefined)
})

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')

watch(
  () => business.current?.id,
  (id) => {
    if (id) void catalog.load(id)
  },
  { immediate: true },
)

watch(
  () => catalog.accounts,
  (accounts) => {
    if (!accountId.value && accounts[0]) accountId.value = accounts[0].id
  },
  { immediate: true },
)

watch(
  [() => business.current?.id, source],
  async ([id, which]) => {
    if (!id || which !== 'daybook') return
    error.value = null
    try {
      const page = await getDaybook({ businessId: id, kinds: ['sale', 'collection'], limit: 30 })
      rows.value = page.rows.filter((row) => row.status === 'posted')
    } catch {
      error.value = t('errors.generic')
    }
  },
  { immediate: true },
)

async function submitNow() {
  if (loading.value) return
  error.value = null
  notice.value = null
  if (saleLines.value.length > 0 && !saleLines.value.every(lineIsComplete)) {
    error.value = t('sale.lines.incomplete')
    return
  }
  const current = business.current
  if (!current || amount.value === null || amount.value <= 0n || toPay.value === null) {
    error.value = t('errors.invalid_amount')
    return
  }
  const discountIssue = discountProblem(amount.value, discount.value)
  if (discountIssue) {
    error.value = t(discountIssue)
    return
  }
  if (!accountId.value) {
    // Busy while waiting, so a second tap cannot save the sale twice.
    loading.value = true
    try {
      await catalog.load(current.id)
    } catch {
      // Keep going when the accounts are already on screen.
    }
    loading.value = false
    if (!accountId.value && catalog.accounts[0]) accountId.value = catalog.accounts[0].id
  }
  if (!accountId.value) {
    error.value = t('errors.required')
    return
  }
  loading.value = true
  try {
    if (!transactionId.value) {
      // If the network is down the sale waits on this phone, and the trader still needs something to
      // hand over: a provisional receipt, with no number, kept before the sale so a sync cannot miss it.
      const saleId = crypto.randomUUID()
      const provisionalKept = await keepProvisionalReceipt({
        id: saleId,
        businessId: current.id,
        userId: auth.user?.id ?? '',
        businessName: current.name,
        contactName: catalog.contacts.find((c) => c.id === contactId.value)?.name ?? null,
        description: description.value.trim() || saleLines.value.map((l) => l.name).join(', ').slice(0, 240) || null,
        totalMinor: Number(toPay.value),
        currencyCode: current.currency_code,
        businessDate: when.value.slice(0, 10),
        paidInto: catalog.accounts.find((a) => a.id === accountId.value)?.name ?? null,
      })
      let result
      try {
        result = await createSale({
          clientOperationId: saleId,
          businessId: current.id,
          occurredAt: new Date(when.value).toISOString(),
          amountMinor: toPay.value,
          receivedMinor: toPay.value,
          moneyAccountId: accountId.value,
          contactId: contactId.value,
          categoryId: null,
          description: description.value.trim() || null,
          note: null,
          lines: saleLines.value.length > 0 ? saleLines.value : undefined,
          discount: discountForSale(amount.value, discount.value),
        })
      } catch (e) {
        await dropProvisionalReceipt(saleId)
        throw e
      }
      if (isSavedOnDevice(result)) {
        try {
          if (!provisionalKept) throw new Error('no provisional receipt')
          await router.push({ name: 'provisional-receipt', params: { saleId } })
        } catch {
          // The sale is safe on this phone either way; say so rather than show an error.
          notice.value = t('documents.savedOffline')
        }
        return
      }
      await dropProvisionalReceipt(saleId)
      transactionId.value = result.transaction_id
    }
    const paper = await issueDocument(current.id, transactionId.value, 'receipt', contactId.value)
    await router.push({ name: 'document', params: { documentId: paper.document_id } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}

async function fromEntry(row: DaybookRow) {
  const current = business.current
  if (!current || loading.value) return
  error.value = null
  loading.value = true
  try {
    const paper = await issueDocument(current.id, row.id, 'receipt', row.contact_id ?? null)
    await router.push({ name: 'document', params: { documentId: paper.document_id } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}

function nowLocalInput(): string {
  const date = new Date()
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}
useFeatureUsage('receipt')
</script>

<template>
  <PageHeader :title="t('documents.receipt')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-4xl mx-auto">
    <p class="text-sm text-slate-700">{{ t('documents.receiptIntro') }}</p>
    <fieldset class="space-y-2">
      <legend class="sr-only">{{ t('documents.receipt') }}</legend>
      <label class="flex items-center gap-2 min-h-12">
        <input v-model="source" type="radio" value="now" name="receipt-source" /> {{ t('documents.paidNow') }}
      </label>
      <label class="flex items-center gap-2 min-h-12">
        <input v-model="source" type="radio" value="daybook" name="receipt-source" />
        {{ t('documents.fromDaybook') }}
      </label>
    </fieldset>

    <form v-if="source === 'now'" class="space-y-4" @submit.prevent="submitNow">
      <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
      <MoneyInput v-if="saleLines.length === 0" v-model="amount" :label="t('collection.amount')" :currency="currency" :minor-unit="minorUnit" />
      <SaleLines v-model="saleLines" :business-id="business.current?.id" :currency="currency" :minor-unit="minorUnit" />
      <SaleDiscount v-if="hasPlus" v-model="discount" :subtotal="amount" :currency="currency" :minor-unit="minorUnit" />
      <AppSelect
        v-model="accountId"
        :label="t('sale.account')"
        :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))"
      />
      <CustomerPicker v-model="contactId" />
      <AppInput v-model="description" :label="t('sale.description')" />
      <EntryDate v-model="when" />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('documents.makeReceipt') }}</AppButton>
    </form>

    <div v-else class="space-y-3">
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <p v-if="rows.length === 0" class="text-slate-600">{{ t('documents.noneToReceipt') }}</p>
      <ul v-else class="space-y-2">
        <li v-for="row in rows" :key="row.id">
          <button
            type="button"
            class="w-full rounded-xl border border-slate-200 bg-white p-3 text-left min-h-14 disabled:opacity-50"
            :disabled="loading"
            @click="fromEntry(row)"
          >
            <span class="block font-medium">{{ t(`daybook.kinds.${row.kind}`) }}</span>
            <span class="text-sm text-slate-600">
              {{ row.description || row.business_date }} ·
              {{ formatMoney(BigInt(row.amount_minor), currency, locale) }}
            </span>
          </button>
        </li>
      </ul>
    </div>
  </section>
</template>
