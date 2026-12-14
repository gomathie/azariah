<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import NumberPad from '@/components/ui/NumberPad.vue'
import PictureChoices from '@/components/ui/PictureChoices.vue'
import type { IconName } from '@/components/ui/AppIcon.vue'
import EasySaleLines from '@/features/sales/EasySaleLines.vue'
import SaleLines from '@/features/sales/SaleLines.vue'
import { lineIsComplete, linesTotal, type SaleLine } from '@/features/sales/lines'
import SavedSheet from '@/features/sales/SavedSheet.vue'
import SaleDiscount from '@/features/sales/SaleDiscount.vue'
import { discountForSale, discountMinor, discountProblem, type DiscountEntry } from '@/features/sales/discount'
import { usePlus } from '@/features/easy/plus'
import { canUndo, type UndoTarget } from '@/features/sales/undo'
import { useEasyMode } from '@/features/easy/easyMode'
import { moneyForSpeech } from '@/utils/moneySpeech'
import CustomerPicker from '@/features/customers/CustomerPicker.vue'
import { createSale } from '@/features/sales/api'
import { isSavedOnDevice, browserIsOffline } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { formatMoney, parseMoney, toMajorString } from '@/utils/money'
import PaperAttach from '@/features/tools/PaperAttach.vue'
import { useFeatures } from '@/features/tools/features'
import { savePaperPhoto } from '@/features/tools/paperApi'
import type { ShrunkPaper } from '@/features/tools/paperImage'

const { t, locale } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const features = useFeatures()
const paper = ref<ShrunkPaper | null>(null)

const amount = ref<bigint | null>(null)
const received = ref<bigint | null>(null)
/** How the customer paid: one of the shop's money accounts, or 'later' when nothing was paid yet. */
const payWith = ref('')
/** Paid into an account, but only part of the amount (the rest is owed). */
const partPaid = ref(false)
const mode = computed<'all' | 'part' | 'none'>(() =>
  payWith.value === 'later' ? 'none' : partPaid.value ? 'part' : 'all',
)
const accountId = computed(() => (payWith.value === 'later' ? '' : payWith.value))
const payOptions = computed(() => [
  ...catalog.accounts.map((a) => ({ value: a.id, label: a.name })),
  { value: 'later', label: t('sale.receivedNone'), hint: t('sale.onCredit') },
])
const contactId = ref<string | null>(null)
const categoryId = ref('')
const description = ref('')
const note = ref('')
const prescriptionRef = ref('')
/**
 * What was sold, line by line: typed on the full form, tapped from stock in easy mode (EasySaleLines).
 * While there is a line the amount is their total; removing the last line gives back an empty amount.
 */
const saleLines = ref<SaleLine[]>([])
watch(saleLines, (now, before) => {
  if (now.length > 0) amount.value = linesTotal(now)
  else if (before.length > 0) amount.value = null
  if (now.length > 0 || before.length > 0) amountText.value = ''
})
/** One discount on the whole sale (Azaria Premium, full form only). `amount` stays the subtotal. */
const { hasPlus } = usePlus()
const discount = ref<DiscountEntry | null>(null)
/** What the customer pays: the subtotal less a usable discount. */
const toPay = computed(() => {
  if (amount.value === null) return null
  const off = discountMinor(amount.value, discount.value)
  return off !== null && off > 0n && off < amount.value ? amount.value - off : amount.value
})
const when = ref(nowLocalInput())
const showMore = ref(false)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)

// Easy mode (Azaria Plus): the same sale, entered with a number pad and pictures. It fills the
// same fields and saves through the same function as the full form.
const easy = useEasyMode()
const simple = ref(easy.active.value)
const amountText = ref('')
const receivedText = ref('')
/** Which figure the number pad is typing into. */
const typing = ref<'amount' | 'received'>('amount')
const padText = computed({
  get: () => (typing.value === 'amount' ? amountText.value : receivedText.value),
  set: (text: string) => {
    if (typing.value === 'amount') {
      amountText.value = text
      amount.value = parseMoney(text, minorUnit.value)
    } else {
      receivedText.value = text
      received.value = parseMoney(text, minorUnit.value)
    }
  },
})
const paidState = computed({
  get: () => mode.value,
  set: (next: string) => {
    if (next === 'none') payWith.value = 'later'
    else {
      if (payWith.value === 'later' || !payWith.value) payWith.value = catalog.accounts[0]?.id ?? ''
      partPaid.value = next === 'part'
    }
    typing.value = next === 'part' ? 'received' : 'amount'
  },
})
const paidOptions = computed<{ value: string; label: string; icon: IconName }[]>(() => [
  { value: 'all', label: t('sale.receivedAll'), icon: 'check' },
  { value: 'part', label: t('sale.receivedPart'), icon: 'half' },
  { value: 'none', label: t('sale.receivedNone'), icon: 'clock' },
])
const accountIcon = (type: string): IconName => (type === 'cash' ? 'cash' : type === 'mobile_money' ? 'phone' : 'payment')
const accountOptions = computed(() => catalog.accounts.map((a) => ({ value: a.id, label: a.name, icon: accountIcon(a.type) })))
/** In easy mode the amount comes from the items while there are any; the pad then types only "Paid now". */
const fromItems = computed(() => saleLines.value.length > 0)
const shownText = (text: string) => (text === '' ? '0' : text)
const speakable = (minor: bigint | null) => (minor === null ? '' : moneyForSpeech(minor, currency.value, minorUnit.value, locale.value))

/** Set once a sale is saved in the simple layout; shows the tick, the amount and Undo. */
const saved = ref<{ amountMinor: bigint; offline: boolean; target: UndoTarget } | null>(null)
function startAgain() {
  saved.value = null
  amount.value = null
  received.value = null
  amountText.value = ''
  receivedText.value = ''
  typing.value = 'amount'
  partPaid.value = false
  contactId.value = null
  saleLines.value = []
  discount.value = null
  prescriptionRef.value = ''
  payWith.value = catalog.accounts[0]?.id ?? ''
  when.value = nowLocalInput()
  error.value = null
}

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const receivedMinor = computed(() => {
  if (toPay.value === null) return null
  if (mode.value === 'all') return toPay.value
  if (mode.value === 'none') return 0n
  return received.value
})
const credit = computed(() => {
  if (toPay.value === null || receivedMinor.value === null) return null
  return toPay.value - receivedMinor.value
})
const saleCategories = computed(() => catalog.categories.filter((c) => c.kind === 'sale'))

watch(
  () => business.current?.id,
  (id) => {
    if (id) {
      void catalog.load(id)
      void features.ensure()
    }
  },
  { immediate: true },
)

watch(
  () => catalog.accounts,
  (accounts) => {
    if (!payWith.value && accounts[0]) payWith.value = accounts[0].id
  },
  { immediate: true },
)

async function submit() {
  if (loading.value) return
  error.value = null
  const current = business.current
  if (saleLines.value.length > 0 && !saleLines.value.every(lineIsComplete)) {
    error.value = t('sale.lines.incomplete')
    return
  }
  if (!current || amount.value === null || amount.value <= 0n || toPay.value === null || receivedMinor.value === null) {
    error.value = t('errors.invalid_amount')
    return
  }
  const discountIssue = discountProblem(amount.value, discount.value)
  if (discountIssue) {
    error.value = t(discountIssue)
    return
  }
  if (receivedMinor.value > toPay.value) {
    error.value = t('errors.AZ_INVALID_AMOUNT')
    return
  }
  if (credit.value !== null && credit.value > 0n && !contactId.value) {
    error.value = t('sale.customerRequired')
    return
  }
  if (receivedMinor.value > 0n && !accountId.value) {
    if (current.id) {
      // Busy while waiting, so a second tap cannot save the sale twice.
      loading.value = true
      try {
        await catalog.load(current.id)
      } catch {
        // A failed refresh must not block a sale when the accounts are already loaded.
      }
      loading.value = false
    }
    if (!accountId.value && catalog.accounts[0]) payWith.value = catalog.accounts[0].id
  }
  if (receivedMinor.value > 0n && !accountId.value) {
    error.value = t('errors.required')
    return
  }
  loading.value = true
  try {
    if (paper.value && browserIsOffline()) {
      error.value = t('tools.paper.needConnection')
      return
    }
    const result = await createSale({
      clientOperationId: crypto.randomUUID(),
      businessId: current.id,
      occurredAt: new Date(when.value).toISOString(),
      amountMinor: toPay.value,
      receivedMinor: receivedMinor.value,
      moneyAccountId: receivedMinor.value > 0n ? accountId.value : null,
      contactId: contactId.value,
      categoryId: categoryId.value || null,
      description: description.value.trim() || null,
      note: note.value.trim() || null,
      lines: saleLines.value.length > 0 ? saleLines.value : undefined,
      prescriptionRef: prescriptionRef.value.trim() || null,
      discount: discountForSale(amount.value, discount.value),
    })
    const offline = isSavedOnDevice(result)
    if (paper.value && !offline) {
      try {
        await savePaperPhoto(current.id, paper.value.blob, paper.value.mimeType, result.transaction_id)
      } catch {
        notice.value = t('tools.paper.attachFailed')
      }
    }
    const target: UndoTarget = isSavedOnDevice(result)
      ? { clientOperationId: result.clientOperationId }
      : { transactionId: result.transaction_id }
    if (simple.value) {
      saved.value = { amountMinor: toPay.value, offline, target }
      return
    }
    if (offline) notice.value = t('sync.savedOnDevice')
    try {
      // The daybook's "saved" note offers Undo, so it is told which entry this was.
      const which = 'transactionId' in target ? { tx: target.transactionId } : { op: target.clientOperationId }
      await router.push({ name: 'daybook', query: { saved: offline ? 'offline' : 'sale', ...which } })
    } catch {
      // Offline, the next screen may not be downloaded yet. The note stays on this page.
      if (!offline) error.value = t('errors.generic')
    }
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
</script>

<template>
  <PageHeader :title="t('sale.add')" back />

  <!-- Easy mode: number pad and pictures. No keyboard is needed for a sale paid in full. -->
  <form v-if="simple" class="p-4 space-y-5 max-w-lg mx-auto" data-testid="easy-sale" @submit.prevent="submit">
    <!-- Each figure is a button that says where the pad types; its speaker sits beside it, not inside. -->
    <div class="grid gap-2" :class="mode === 'part' ? 'grid-cols-2' : 'grid-cols-1'">
      <div class="relative">
        <button
          type="button"
          class="w-full rounded-2xl border-2 bg-white px-3 py-3 text-left"
          :class="typing === 'amount' && !fromItems ? 'border-brand-700' : 'border-slate-200'"
          :aria-pressed="typing === 'amount' && !fromItems"
          :disabled="fromItems"
          data-testid="easy-amount"
          @click="typing = 'amount'"
        >
          <span class="block pr-10 text-sm font-medium text-slate-700">{{ t('sale.amount') }}</span>
          <span class="block text-4xl font-semibold tabular-nums break-all text-slate-900">{{
            fromItems && amount !== null ? toMajorString(amount, minorUnit) : shownText(amountText)
          }}</span>
          <span class="block text-sm text-slate-600">{{ fromItems ? `${currency} · ${t('easy.lines.fromItems')}` : currency }}</span>
        </button>
        <ListenButton class="absolute top-1 right-1" :text="`${t('sale.amount')}. ${speakable(amount)}`" />
      </div>
      <div v-if="mode === 'part'" class="relative">
        <button
          type="button"
          class="w-full rounded-2xl border-2 bg-white px-3 py-3 text-left"
          :class="typing === 'received' ? 'border-brand-700' : 'border-slate-200'"
          :aria-pressed="typing === 'received'"
          data-testid="easy-received"
          @click="typing = 'received'"
        >
          <span class="block pr-10 text-sm font-medium text-slate-700">{{ t('easy.paidNow') }}</span>
          <span class="block text-4xl font-semibold tabular-nums break-all text-slate-900">{{ shownText(receivedText) }}</span>
          <span class="block text-sm text-slate-600">{{ currency }}</span>
        </button>
        <ListenButton class="absolute top-1 right-1" :text="`${t('easy.paidNow')}. ${speakable(received)}`" />
      </div>
    </div>
    <EasySaleLines v-model="saleLines" :business-id="business.current?.id" :currency="currency" :minor-unit="minorUnit" />
    <NumberPad v-if="!(fromItems && typing === 'amount')" v-model="padText" :minor-unit="minorUnit" />
    <PictureChoices v-model="paidState" :legend="t('easy.didTheyPay')" name="easy-paid" :options="paidOptions" />
    <PictureChoices
      v-if="mode !== 'none' && accountOptions.length > 1"
      v-model="payWith"
      :legend="t('sale.paidHow')"
      name="easy-account"
      :options="accountOptions"
    />
    <p v-if="credit !== null && credit > 0n" class="text-lg font-semibold text-slate-900">
      {{ t('sale.onCredit') }}: {{ formatMoney(credit, currency, locale) }}
    </p>
    <CustomerPicker v-if="mode !== 'all'" v-model="contactId" />
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
      <button type="button" class="w-full text-sm text-brand-800 underline min-h-11" @click="simple = false">{{ t('easy.fullForm') }}</button>
    </div>
    <SavedSheet
      v-if="saved && business.current"
      :business-id="business.current.id"
      :amount-minor="saved.amountMinor"
      :currency="currency"
      :minor-unit="minorUnit"
      :offline="saved.offline"
      :target="saved.target"
      :may-undo="canUndo(business.current.role)"
      @again="startAgain"
      @done="router.replace({ name: 'home' })"
    />
  </form>

  <form v-else class="p-4 space-y-5 max-w-lg" @submit.prevent="submit">
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <MoneyInput v-if="saleLines.length === 0" v-model="amount" :label="t('sale.amount')" :currency="currency" :minor-unit="minorUnit" />
    <SaleLines v-model="saleLines" :business-id="business.current?.id" :currency="currency" :minor-unit="minorUnit" />
    <SaleDiscount v-if="hasPlus" v-model="discount" :subtotal="amount" :currency="currency" :minor-unit="minorUnit" />
    <ChoiceButtons v-model="payWith" :legend="t('sale.paidHow')" name="pay-with" :options="payOptions" />
    <label v-if="payWith !== 'later'" class="flex items-center gap-3 min-h-12">
      <input v-model="partPaid" type="checkbox" class="size-5" />
      <span>{{ t('sale.partPaid') }}</span>
    </label>
    <MoneyInput
      v-if="mode === 'part'"
      v-model="received"
      :label="t('sale.received')"
      :currency="currency"
      :minor-unit="minorUnit"
    />
    <p v-if="credit !== null && credit > 0n" class="text-sm text-slate-700">
      {{ t('sale.onCredit') }}: {{ formatMoney(credit, currency, locale) }}
    </p>
    <CustomerPicker v-if="mode !== 'all'" v-model="contactId" />
    <AppInput
      v-if="features.has('pharmacy')"
      v-model="prescriptionRef"
      :label="t('tools.pharmacy.rxRef')"
      :placeholder="t('tools.pharmacy.rxRefPlaceholder')"
      :maxlength="60"
      data-testid="sale-rx-ref"
    />
    <button
      type="button"
      class="text-sm text-brand-800 underline min-h-10"
      :aria-expanded="showMore"
      @click="showMore = !showMore"
    >
      {{ t('sale.more') }}
    </button>
    <template v-if="showMore">
      <AppInput v-model="description" :label="t('sale.description')" />
      <AppInput v-model="when" :label="t('sale.when')" type="datetime-local" />
      <AppSelect
        v-model="categoryId"
        :label="t('sale.category')"
        :options="saleCategories.map((c) => ({ value: c.id, label: c.name }))"
        :placeholder="t('app.optional')"
      />
      <AppInput v-model="note" :label="t('sale.note')" />
    </template>
    <PaperAttach v-if="features.has('paper')" v-model="paper" />
    <!-- Save stays in reach of the thumb, just above the bottom bar, however long the form gets. -->
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
      <button v-if="easy.active.value" type="button" class="w-full text-sm text-brand-800 underline min-h-11" @click="simple = true">
        {{ t('easy.simpleForm') }}
      </button>
    </div>
  </form>
</template>
