<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import { addSupplier, boughtOnCredit, getSupplier, listSuppliers, recordSpendOnCredit, type SupplierRow } from '@/features/suppliers/api'
import ChargeField from '@/features/daybook/ChargeField.vue'
import { getCharge, recordWithCharge } from '@/features/daybook/charges'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import NumberPad from '@/components/ui/NumberPad.vue'
import PictureChoices from '@/components/ui/PictureChoices.vue'
import type { IconName } from '@/components/ui/AppIcon.vue'
import {
  createExpense,
  describeLines,
  MAX_DESCRIPTION,
  MIN_DESCRIPTION,
  possibleDouble,
  recentDescriptions,
  type RecentDescription,
} from '@/features/expenses/api'
import { defaultCategoryId } from '@/features/expenses/defaultCategory'
import SaleLines from '@/features/sales/SaleLines.vue'
import EasySaleLines from '@/features/sales/EasySaleLines.vue'
import { lineIsComplete, linesTotal, type SaleLine } from '@/features/sales/lines'
import { useEasyMode } from '@/features/easy/easyMode'
import { blockedKey, correctEntry, getEntryForChange, localInput } from '@/features/daybook/changeEntry'
import { browserIsOffline, isSavedOnDevice } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import PaperAttach from '@/features/tools/PaperAttach.vue'
import { useFeatures } from '@/features/tools/features'
import { savePaperPhoto } from '@/features/tools/paperApi'
import type { ShrunkPaper } from '@/features/tools/paperImage'
import { minorForRpc, parseMoney, toMajorString } from '@/utils/money'
import { moneyForSpeech } from '@/utils/moneySpeech'

const { t, locale } = useI18n()
const router = useRouter()
const route = useRoute()
/**
 * `?change=<entry id>`: fix a saved spending entry in one step (design 2026-12-18-change-entries-design.md). The full
 * form opens filled in; saving undoes the old entry and records this one together. Never queued.
 */
const changeId = typeof route.query.change === 'string' ? route.query.change : null
const changeReady = ref(changeId === null)
const changeBlocked = ref<string | null>(null)
/** One open change form keeps one operation id (rule 10). */
const changeOpId = crypto.randomUUID()
const business = useBusinessStore()
const catalog = useCatalogStore()
const features = useFeatures()
const easy = useEasyMode()

const kind = ref<'operating' | 'stock'>('operating')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const categoryId = ref('')
const description = ref('')
const note = ref('')
const when = ref(nowLocalInput())
const showMore = ref(false)
/** A fee paid on top; saved as spending with the same step. */
const charge = ref<bigint | null>(null)
/** Bought now and paid later, or partly: the rest is kept as owed to the supplier. */
const payWhen = ref<'now' | 'later' | 'part'>('now')
const paidPart = ref<bigint | null>(null)
const supplierName = ref('')
const supplierNames = ref<string[]>([])
const suppliers = ref<SupplierRow[]>([])
let suppliersReady: Promise<void> = Promise.resolve()
watch(() => business.current?.id, async (id) => {
  if (!id) return
  suppliersReady = listSuppliers(id).then((result) => {
    if (business.current?.id !== id) return
    suppliers.value = result.suppliers
    supplierNames.value = suppliers.value.map((s) => s.name)
  }).catch(() => {
    // Offline: a payee can still be typed; saving needs a connection.
  })
}, { immediate: true })
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)
const paper = ref<ShrunkPaper | null>(null)
const descriptionError = ref<string | null>(null)
/** The time of a possible double entry, while the form asks whether to save again. */
const doubleAt = ref<string | null>(null)
const recent = ref<RecentDescription[]>([])

/** What was bought, line by line (ADR-018). While there are lines the amount is their total. */
const buyLines = ref<SaleLine[]>([])
const fromItems = computed(() => buyLines.value.length > 0)
/** The description the lines last filled in, so a typed one is never overwritten. */
let filledFromLines = ''
watch(
  buyLines,
  (now, before) => {
    if (now.length > 0) amount.value = linesTotal(now)
    else if (before.length > 0) amount.value = null
    if (now.length > 0 || before.length > 0) amountText.value = ''
    const words = describeLines(now)
    if (description.value.trim() === '' || description.value === filledFromLines) {
      description.value = words
      filledFromLines = words
    }
  },
  { deep: true },
)
// Day-to-day spending never adds to the shelf: its lines keep their words but lose the stock link.
watch(
  () => kind.value,
  (now) => {
    if (now === 'operating' && buyLines.value.some((l) => l.stockItemId)) {
      buyLines.value = buyLines.value.map((l) => ({ name: l.name, quantity: l.quantity, unitPriceMinor: l.unitPriceMinor }))
    }
  },
)

/** Easy mode: number pad and pictures. Same save path as the full form. */
const simple = ref(easy.active.value && changeId === null)
const amountText = ref('')
const padText = computed({
  get: () => amountText.value,
  set: (text: string) => {
    amountText.value = text
    amount.value = parseMoney(text, minorUnit.value)
  },
})

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const categoryKind = computed(() => (kind.value === 'stock' ? 'stock_purchase' : 'operating_expense'))
const categories = computed(() => catalog.categories.filter((c) => c.kind === categoryKind.value))
const categoryOptions = computed(() => categories.value.map((c) => ({ value: c.id, label: c.name })))
const boughtStock = computed({
  get: () => kind.value === 'stock',
  set: (on: boolean) => (kind.value = on ? 'stock' : 'operating'),
})
const kindPictureOptions = computed<{ value: string; label: string; icon: IconName }[]>(() => [
  { value: 'operating', label: t('expense.operating'), icon: 'expense' },
  { value: 'stock', label: t('expense.stock'), icon: 'stock' },
])
const accountIcon = (type: string): IconName =>
  type === 'cash' ? 'cash' : type === 'mobile_money' ? 'phone' : 'payment'
const accountOptions = computed(() =>
  catalog.accounts.map((a) => ({ value: a.id, label: a.name, icon: accountIcon(a.type) })),
)
const shownText = (text: string) => (text === '' ? '0' : text)
const speakable = (minor: bigint | null) =>
  minor === null ? '' : moneyForSpeech(minor, currency.value, minorUnit.value, locale.value)

/** Settles when the shop's accounts have arrived, or could not be fetched. */
let accountsReady: Promise<void> = Promise.resolve()

watch(
  () => business.current?.id,
  (id) => {
    if (id) {
      accountsReady = catalog.load(id).catch(() => undefined)
      void features.ensure()
      void loadRecent(id)
    }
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
  categories,
  (list) => {
    if (!list.some((c) => c.id === categoryId.value)) categoryId.value = defaultCategoryId(list)
  },
  { immediate: true },
)

async function loadChange(businessId: string, transactionId: string) {
  try {
    await suppliersReady
    const entry = await getEntryForChange(businessId, transactionId)
    if (entry.blocked || (entry.kind !== 'expense' && entry.kind !== 'stock_purchase')) {
      changeBlocked.value = t(entry.blocked ? blockedKey(entry.blocked) : 'errors.generic')
      return
    }
    kind.value = entry.kind === 'stock_purchase' ? 'stock' : 'operating'
    await accountsReady
    await nextTick()
    buyLines.value = entry.lines.map((l) => ({
      name: l.name,
      quantity: Number(l.quantity),
      unitPriceMinor: BigInt(l.unit_price_minor),
      ...(l.stock_item_id ? { stockItemId: l.stock_item_id } : {}),
    }))
    await nextTick()
    amount.value = BigInt(entry.amount_minor)
    if (entry.money_account_id) accountId.value = entry.money_account_id
    if (entry.contact_id) {
      const known = suppliers.value.find((supplier) => supplier.id === entry.contact_id)
      if (known) supplierName.value = known.name
      else {
        try {
          supplierName.value = (await getSupplier(businessId, entry.contact_id)).name
        } catch {
          supplierName.value = ''
        }
      }
    } else supplierName.value = ''
    if (entry.category_id) categoryId.value = entry.category_id
    description.value = entry.description ?? ''
    filledFromLines = description.value
    note.value = entry.note ?? ''
    when.value = localInput(new Date(entry.occurred_at))
    charge.value = await getCharge(businessId, transactionId)
    if (await boughtOnCredit(businessId, transactionId)) {
      changeBlocked.value = t('errors.AZ_CREDIT_PURCHASE')
      return
    }
    showMore.value = !!entry.note
    changeReady.value = true
  } catch (e) {
    changeBlocked.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  }
}

watch(
  () => business.current?.id,
  (id) => {
    if (id && changeId && !changeReady.value && !changeBlocked.value) void loadChange(id, changeId)
  },
  { immediate: true },
)

async function loadRecent(id: string) {
  recent.value = []
  try {
    const found = await recentDescriptions(id)
    if (business.current?.id === id) recent.value = found
  } catch {
    // Offline or not yet there: the field still works without suggestions.
  }
}

/** Tapping a recent description fills it, and what was chosen with it last time when that still exists. */
function useRecent(item: RecentDescription) {
  description.value = item.description
  descriptionError.value = null
  kind.value = item.kind === 'stock_purchase' ? 'stock' : 'operating'
  void nextTick(() => {
    if (item.category_id && categories.value.some((c) => c.id === item.category_id)) categoryId.value = item.category_id
    if (item.money_account_id && catalog.accounts.some((a) => a.id === item.money_account_id)) {
      accountId.value = item.money_account_id
    }
  })
}

const atTime = (iso: string) => new Intl.DateTimeFormat(locale.value, { hour: '2-digit', minute: '2-digit' }).format(new Date(iso))

async function submit(again = false) {
  error.value = null
  descriptionError.value = null
  if (!again) doubleAt.value = null
  const current = business.current
  if (loading.value) return
  if (!current || amount.value === null) {
    error.value = t('errors.invalid_amount')
    return
  }
  if (buyLines.value.length > 0 && !buyLines.value.every(lineIsComplete)) {
    error.value = t('sale.lines.incomplete')
    return
  }
  const words = description.value.trim()
  // The full form needs a few words about what the money was for; easy mode does not (owner, 2026-12-17).
  if (!simple.value && words.length < MIN_DESCRIPTION) {
    descriptionError.value = t('expense.whatForNeeded')
    return
  }
  // A person on a slow phone can tap Save before the shop's accounts have arrived. Save waits for them instead
  // of answering with an error that marks no field.
  loading.value = true
  if (!accountId.value || !categoryId.value) {
    await accountsReady
    await nextTick()
  }
  if (!accountId.value || !categoryId.value) {
    loading.value = false
    error.value =
      catalog.accounts.length > 0 ? t('errors.required') : navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  try {
    await suppliersReady
    let supplierId = suppliers.value.find((supplier) => supplier.name.trim().toLocaleLowerCase() === supplierName.value.trim().toLocaleLowerCase())?.id ?? null
    if (supplierName.value.trim() && !supplierId && (payWhen.value === 'now' || changeId)) {
      if (browserIsOffline()) {
        error.value = t('suppliers.needConnection')
        return
      }
      const created = await addSupplier(current.id, supplierName.value)
      suppliers.value = [...suppliers.value, created]
      supplierNames.value = suppliers.value.map((supplier) => supplier.name)
      supplierId = created.id
    }
    if (changeId) {
      // Changing is never queued: it must see the entry as the database has it now.
      if (browserIsOffline()) {
        error.value = t('change.needConnection')
        return
      }
      const fixed = await correctEntry(
        current.id,
        changeId,
        t('change.reason'),
        {
          kind: kind.value === 'stock' ? 'stock_purchase' : 'expense',
          occurred_at: new Date(when.value).toISOString(),
          amount_minor: minorForRpc(amount.value),
          money_account_id: accountId.value,
          category_id: categoryId.value,
          description: words || null,
          note: note.value.trim() || null,
          supplier_id: supplierId,
          charge_minor: minorForRpc(charge.value ?? 0n),
          lines: buyLines.value.map((line) => ({
            name: line.name,
            quantity: line.quantity,
            unit_price_minor: minorForRpc(line.unitPriceMinor),
            ...(kind.value === 'stock' && line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
          })),
        },
        changeOpId,
      )
      try {
        await router.push({ name: 'daybook', query: { saved: 'expense', tx: fixed.transaction_id } })
      } catch {
        notice.value = t('change.expenseDone')
      }
      return
    }
    // The same amount for the same thing within the hour is asked about once before it is saved again.
    if (!again && words && !browserIsOffline()) {
      try {
        const twin = await possibleDouble(current.id, amount.value, words)
        if (twin.found && twin.at) {
          doubleAt.value = twin.at
          loading.value = false
          return
        }
      } catch {
        // No answer: save as before rather than block the entry.
      }
    }
    doubleAt.value = null
    if (paper.value && browserIsOffline()) {
      error.value = t('tools.paper.needConnection')
      loading.value = false
      return
    }
    const lines = buyLines.value.map((line) => ({
      name: line.name,
      quantity: line.quantity,
      unit_price_minor: minorForRpc(line.unitPriceMinor),
      ...(kind.value === 'stock' && line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
    }))
    if (!simple.value && payWhen.value !== 'now') {
      const paid = payWhen.value === 'part' ? (paidPart.value ?? 0n) : 0n
      const missing = !supplierName.value.trim()
        ? t('errors.AZ_CONTACT_REQUIRED')
        : paid >= amount.value || (payWhen.value === 'part' && paid <= 0n)
          ? t('errors.invalid_amount')
          : browserIsOffline()
            ? t('suppliers.needConnection')
            : null
      if (missing) {
        error.value = missing
        loading.value = false
        return
      }
      const bought = await recordSpendOnCredit(current.id, kind.value === 'stock' ? 'stock_purchase' : 'expense', {
        occurred_at: new Date(when.value).toISOString(),
        amount_minor: minorForRpc(amount.value),
        paid_minor: minorForRpc(paid),
        supplier_name: supplierName.value.trim(),
        money_account_id: accountId.value,
        category_id: categoryId.value,
        description: words || null,
        note: note.value.trim() || null,
        lines,
      })
      if (paper.value) {
        try {
          await savePaperPhoto(current.id, paper.value.blob, paper.value.mimeType, bought.transaction_id)
        } catch {
          notice.value = t('tools.paper.attachFailed')
        }
      }
      await router.push({ name: 'daybook', query: { saved: 'expense', tx: bought.transaction_id } })
      return
    }
    const fee = simple.value ? 0n : (charge.value ?? 0n)
    if (fee > 0n && browserIsOffline()) {
      error.value = t('charges.needConnection')
      loading.value = false
      return
    }
    const result = fee > 0n
      ? await recordWithCharge(
          current.id,
          kind.value === 'stock' ? 'stock_purchase' : 'expense',
          {
            occurred_at: new Date(when.value).toISOString(),
            amount_minor: minorForRpc(amount.value),
            money_account_id: accountId.value,
            category_id: categoryId.value,
            description: words || null,
            note: note.value.trim() || null,
            supplier_id: supplierId,
            lines: buyLines.value.map((line) => ({
              name: line.name,
              quantity: line.quantity,
              unit_price_minor: minorForRpc(line.unitPriceMinor),
              ...(kind.value === 'stock' && line.stockItemId ? { stock_item_id: line.stockItemId } : {}),
            })),
          },
          fee,
        )
      : await createExpense(
      {
        clientOperationId: crypto.randomUUID(),
        businessId: current.id,
        occurredAt: new Date(when.value).toISOString(),
        amountMinor: amount.value,
        moneyAccountId: accountId.value,
        categoryId: categoryId.value,
        description: words || null,
        note: note.value.trim() || null,
        lines: buyLines.value.length > 0 ? buyLines.value : undefined,
        supplierId,
      },
      kind.value,
    )
    const offline = isSavedOnDevice(result)
    if (paper.value && !offline) {
      try {
        await savePaperPhoto(current.id, paper.value.blob, paper.value.mimeType, result.transaction_id)
      } catch {
        // The spend is already saved; the photo is optional and must not undo it.
        notice.value = t('tools.paper.attachFailed')
      }
    }
    if (offline) notice.value = t('sync.savedOnDevice')
    try {
      await router.push({
        name: 'daybook',
        query: offline ? { saved: 'offline' } : { saved: 'expense', tx: result.transaction_id },
      })
    } catch {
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
useFeatureUsage('expense')
</script>

<template>
  <PageHeader :title="changeId ? t('change.expenseTitle') : t('expense.add')" back />

  <section v-if="changeId && (!changeReady || changeBlocked)" class="p-4 max-w-lg" data-testid="change-wait">
    <AppAlert v-if="changeBlocked" kind="warning">{{ changeBlocked }}</AppAlert>
    <p v-else class="text-slate-600">{{ t('app.loading') }}</p>
  </section>

  <!-- Easy mode: number pad and pictures. No keyboard is needed for a spend paid from one account. -->
  <form v-else-if="simple" class="p-4 space-y-5 max-w-lg mx-auto" data-testid="easy-expense" @submit.prevent="submit()">
    <div class="relative">
      <button
        type="button"
        class="w-full rounded-2xl border-2 bg-white px-3 py-3 text-left"
        :class="fromItems ? 'border-slate-200' : 'border-brand-700'"
        :disabled="fromItems"
        data-testid="easy-expense-amount"
      >
        <span class="block pr-10 text-sm font-medium text-slate-700">{{ t('expense.amount') }}</span>
        <span class="block text-4xl font-semibold tabular-nums break-all text-slate-900">{{
          fromItems && amount !== null ? toMajorString(amount, minorUnit) : shownText(amountText)
        }}</span>
        <span class="block text-sm text-slate-600">{{ fromItems ? `${currency} · ${t('easy.lines.fromItems')}` : currency }}</span>
      </button>
      <ListenButton class="absolute top-1 right-1" :text="`${t('expense.amount')}. ${speakable(amount)}`" />
    </div>
    <NumberPad v-if="!fromItems" v-model="padText" :minor-unit="minorUnit" />
    <PictureChoices
      :model-value="kind"
      :legend="t('expense.kind')"
      name="easy-spend-kind"
      :options="kindPictureOptions"
      @update:model-value="kind = $event as 'operating' | 'stock'"
    />
    <EasySaleLines
      v-model="buyLines"
      mode="buy"
      :pick-stock="kind === 'stock'"
      :business-id="business.current?.id"
      :currency="currency"
      :minor-unit="minorUnit"
    />
    <AppInput v-model="supplierName" :label="t('suppliers.name')" :hint="t('suppliers.optional')" :maxlength="120" list="supplier-names-easy" data-testid="supplier-name" />
    <datalist id="supplier-names-easy">
      <option v-for="supplier in supplierNames" :key="supplier" :value="supplier" />
    </datalist>
    <div v-if="recent.length > 0" class="space-y-2">
      <p class="text-sm font-medium text-slate-700">{{ t('expense.recent') }}</p>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="item in recent"
          :key="item.description"
          type="button"
          class="min-h-11 rounded-full border px-4 text-sm"
          :class="description === item.description ? 'border-brand-700 bg-brand-50 text-brand-900' : 'border-slate-300 bg-white text-slate-900'"
          :aria-pressed="description === item.description"
          data-testid="expense-recent"
          @click="useRecent(item)"
        >
          {{ item.description }}
        </button>
      </div>
    </div>
    <PictureChoices
      v-if="accountOptions.length > 1"
      v-model="accountId"
      :legend="t('expense.account')"
      name="easy-paid-from"
      :options="accountOptions"
    />
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <div v-if="doubleAt" class="rounded-xl border border-amber-300 bg-amber-50 p-3 space-y-2" role="alert" data-testid="expense-double">
        <p class="text-sm text-amber-950">{{ t('expense.double.question', { time: atTime(doubleAt) }) }}</p>
        <div class="flex gap-2">
          <AppButton type="button" variant="secondary" @click="doubleAt = null">{{ t('app.cancel') }}</AppButton>
          <AppButton type="button" :loading="loading" data-testid="expense-double-save" @click="submit(true)">{{ t('expense.double.again') }}</AppButton>
        </div>
      </div>
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton v-if="!doubleAt" type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
      <button type="button" class="w-full text-sm text-brand-800 underline min-h-11" @click="simple = false">
        {{ t('easy.fullForm') }}
      </button>
    </div>
  </form>

  <form v-else class="p-4 space-y-5 max-w-lg" novalidate @submit.prevent="submit()">
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <MoneyInput v-if="!fromItems" v-model="amount" :label="t('expense.amount')" :currency="currency" :minor-unit="minorUnit" />
    <div class="space-y-2">
      <AppInput
        v-model="description"
        :label="t('expense.description')"
        :hint="t('expense.whatForHint')"
        :error="descriptionError"
        :maxlength="MAX_DESCRIPTION"
        required
        data-testid="expense-description"
        @update:model-value="descriptionError = null"
      />
      <div v-if="recent.length > 0" class="flex flex-wrap gap-2" :aria-label="t('expense.recent')" role="group">
        <button
          v-for="item in recent"
          :key="item.description"
          type="button"
          class="min-h-10 rounded-full border px-3 text-sm"
          :class="description === item.description ? 'border-brand-700 bg-brand-50 text-brand-900' : 'border-slate-300 bg-white text-slate-900'"
          :aria-pressed="description === item.description"
          data-testid="expense-recent"
          @click="useRecent(item)"
        >
          {{ item.description }}
        </button>
      </div>
    </div>
    <label class="flex items-start gap-3 min-h-11 cursor-pointer" data-testid="expense-bought-stock">
      <input v-model="boughtStock" type="checkbox" class="mt-1 size-5 rounded border-slate-400 text-brand-700" />
      <span>
        <span class="block text-slate-900">{{ t('expense.stockCheck') }}</span>
        <span class="block text-sm text-slate-600">{{ t('expense.stockHint') }}</span>
      </span>
    </label>
    <SaleLines
      v-model="buyLines"
      mode="buy"
      :pick-stock="kind === 'stock'"
      :business-id="business.current?.id"
      :currency="currency"
      :minor-unit="minorUnit"
    />
    <AppSelect
      v-if="categories.length > 1"
      v-model="categoryId"
      :label="t('expense.category')"
      :options="categoryOptions"
      data-testid="expense-category"
    />
    <AppInput v-model="supplierName" :label="t('suppliers.name')" :hint="t('suppliers.optional')" :maxlength="120" list="supplier-names" data-testid="supplier-name" />
    <datalist id="supplier-names">
      <option v-for="supplier in supplierNames" :key="supplier" :value="supplier" />
    </datalist>
    <template v-if="!changeId">
      <ChoiceButtons
        v-model="payWhen"
        :legend="t('suppliers.payWhen')"
        name="pay-when"
        :options="[
          { value: 'now', label: t('suppliers.now') },
          { value: 'later', label: t('suppliers.later') },
          { value: 'part', label: t('suppliers.part') },
        ]"
      />
      <template v-if="payWhen !== 'now'">
        <MoneyInput v-if="payWhen === 'part'" v-model="paidPart" :label="t('suppliers.paidNow')" :currency="currency" :minor-unit="minorUnit" />
      </template>
    </template>
    <ChoiceButtons
      v-if="payWhen !== 'later'"
      v-model="accountId"
      :legend="t('expense.account')"
      name="paid-from"
      :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))"
    />
    <ChargeField v-if="payWhen === 'now'" v-model="charge" :currency="currency" :minor-unit="minorUnit" />
    <EntryDate v-model="when" />
    <button
      type="button"
      class="text-sm text-brand-800 underline min-h-10"
      :aria-expanded="showMore"
      @click="showMore = !showMore"
    >
      {{ t('sale.more') }}
    </button>
    <template v-if="showMore">
      <AppInput v-model="note" :label="t('sale.note')" />
    </template>
    <PaperAttach v-if="features.has('paper') && !changeId" v-model="paper" />
    <!-- Save stays in reach of the thumb, just above the bottom bar, however long the form gets. -->
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <div v-if="doubleAt" class="rounded-xl border border-amber-300 bg-amber-50 p-3 space-y-2" role="alert" data-testid="expense-double">
        <p class="text-sm text-amber-950">{{ t('expense.double.question', { time: atTime(doubleAt) }) }}</p>
        <div class="flex gap-2">
          <AppButton type="button" variant="secondary" @click="doubleAt = null">{{ t('app.cancel') }}</AppButton>
          <AppButton type="button" :loading="loading" data-testid="expense-double-save" @click="submit(true)">{{ t('expense.double.again') }}</AppButton>
        </div>
      </div>
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton v-if="!doubleAt" type="submit" block size="lg" :loading="loading" data-testid="expense-save">{{
        changeId ? t('change.save') : t('app.save')
      }}</AppButton>
      <button
        v-if="easy.active.value && !changeId"
        type="button"
        class="w-full text-sm text-brand-800 underline min-h-11"
        @click="simple = true"
      >
        {{ t('easy.simpleForm') }}
      </button>
    </div>
  </form>
</template>
