<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { createExpense } from '@/features/expenses/api'
import { isSavedOnDevice } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'

const { t } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()

const kind = ref<'operating' | 'stock'>('operating')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const categoryId = ref('')
const description = ref('')
const note = ref('')
const when = ref(nowLocalInput())
const showMore = ref(false)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const categoryKind = computed(() => (kind.value === 'stock' ? 'stock_purchase' : 'operating_expense'))
const categories = computed(() => catalog.categories.filter((c) => c.kind === categoryKind.value))
const kindOptions = computed(() => [
  { value: 'operating', label: t('expense.operating'), hint: t('expense.operatingHint') },
  { value: 'stock', label: t('expense.stock'), hint: t('expense.stockHint') },
])

/** Settles when the shop's accounts have arrived, or could not be fetched. */
let accountsReady: Promise<void> = Promise.resolve()

watch(
  () => business.current?.id,
  (id) => {
    if (id) accountsReady = catalog.load(id).catch(() => undefined)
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
    if (!list.some((c) => c.id === categoryId.value)) categoryId.value = list[0]?.id ?? ''
  },
  { immediate: true },
)

async function submit() {
  error.value = null
  const current = business.current
  if (loading.value) return
  if (!current || amount.value === null) {
    error.value = t('errors.invalid_amount')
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
    error.value = catalog.accounts.length > 0 ? t('errors.required') : navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  try {
    const result = await createExpense(
      {
        clientOperationId: crypto.randomUUID(),
        businessId: current.id,
        occurredAt: new Date(when.value).toISOString(),
        amountMinor: amount.value,
        moneyAccountId: accountId.value,
        categoryId: categoryId.value,
        description: description.value.trim() || null,
        note: note.value.trim() || null,
      },
      kind.value,
    )
    const offline = isSavedOnDevice(result)
    if (offline) notice.value = t('sync.savedOnDevice')
    try {
      await router.push({ name: 'daybook', query: { saved: offline ? 'offline' : 'expense' } })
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
</script>

<template>
  <PageHeader :title="t('expense.add')" back />
  <form class="p-4 space-y-5 max-w-lg" @submit.prevent="submit">
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <MoneyInput v-model="amount" :label="t('expense.amount')" :currency="currency" :minor-unit="minorUnit" />
    <ChoiceButtons
      :model-value="kind"
      :legend="t('expense.kind')"
      name="spend-kind"
      :options="kindOptions"
      @update:model-value="kind = $event as 'operating' | 'stock'"
    />
    <ChoiceButtons
      v-if="categories.length > 1"
      v-model="categoryId"
      :legend="t('expense.category')"
      name="spend-category"
      :options="categories.map((c) => ({ value: c.id, label: c.name }))"
    />
    <ChoiceButtons
      v-model="accountId"
      :legend="t('expense.account')"
      name="paid-from"
      :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))"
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
      <AppInput v-model="description" :label="t('expense.description')" />
      <AppInput v-model="when" :label="t('expense.when')" type="datetime-local" />
      <AppInput v-model="note" :label="t('sale.note')" />
    </template>
    <!-- Save stays in reach of the thumb, just above the bottom bar, however long the form gets. -->
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
    </div>
  </form>
</template>
