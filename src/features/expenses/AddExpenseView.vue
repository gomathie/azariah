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
import ListenButton from '@/components/ui/ListenButton.vue'
import NumberPad from '@/components/ui/NumberPad.vue'
import PictureChoices from '@/components/ui/PictureChoices.vue'
import type { IconName } from '@/components/ui/AppIcon.vue'
import { createExpense } from '@/features/expenses/api'
import { useEasyMode } from '@/features/easy/easyMode'
import { browserIsOffline, isSavedOnDevice } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import PaperAttach from '@/features/tools/PaperAttach.vue'
import { useFeatures } from '@/features/tools/features'
import { savePaperPhoto } from '@/features/tools/paperApi'
import type { ShrunkPaper } from '@/features/tools/paperImage'
import { parseMoney } from '@/utils/money'
import { moneyForSpeech } from '@/utils/moneySpeech'

const { t, locale } = useI18n()
const router = useRouter()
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
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const loading = ref(false)
const paper = ref<ShrunkPaper | null>(null)

/** Easy mode: number pad and pictures. Same save path as the full form. */
const simple = ref(easy.active.value)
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
const kindOptions = computed(() => [
  { value: 'operating', label: t('expense.operating'), hint: t('expense.operatingHint') },
  { value: 'stock', label: t('expense.stock'), hint: t('expense.stockHint') },
])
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
    error.value =
      catalog.accounts.length > 0 ? t('errors.required') : navigator.onLine ? t('errors.generic') : t('errors.network')
    return
  }
  try {
    if (paper.value && browserIsOffline()) {
      error.value = t('tools.paper.needConnection')
      loading.value = false
      return
    }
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

  <!-- Easy mode: number pad and pictures. No keyboard is needed for a spend paid from one account. -->
  <form v-if="simple" class="p-4 space-y-5 max-w-lg mx-auto" data-testid="easy-expense" @submit.prevent="submit">
    <div class="relative">
      <button
        type="button"
        class="w-full rounded-2xl border-2 border-brand-700 bg-white px-3 py-3 text-left"
        data-testid="easy-expense-amount"
      >
        <span class="block pr-10 text-sm font-medium text-slate-700">{{ t('expense.amount') }}</span>
        <span class="block text-4xl font-semibold tabular-nums break-all text-slate-900">{{ shownText(amountText) }}</span>
        <span class="block text-sm text-slate-600">{{ currency }}</span>
      </button>
      <ListenButton class="absolute top-1 right-1" :text="`${t('expense.amount')}. ${speakable(amount)}`" />
    </div>
    <NumberPad v-model="padText" :minor-unit="minorUnit" />
    <PictureChoices
      :model-value="kind"
      :legend="t('expense.kind')"
      name="easy-spend-kind"
      :options="kindPictureOptions"
      @update:model-value="kind = $event as 'operating' | 'stock'"
    />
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
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
      <button type="button" class="w-full text-sm text-brand-800 underline min-h-11" @click="simple = false">
        {{ t('easy.fullForm') }}
      </button>
    </div>
  </form>

  <form v-else class="p-4 space-y-5 max-w-lg" @submit.prevent="submit">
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
    <PaperAttach v-if="features.has('paper')" v-model="paper" />
    <!-- Save stays in reach of the thumb, just above the bottom bar, however long the form gets. -->
    <div
      class="sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] md:bottom-0 -mx-4 px-4 py-3 bg-slate-50/95 backdrop-blur border-t border-slate-200 space-y-2"
    >
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('app.save') }}</AppButton>
      <button
        v-if="easy.active.value"
        type="button"
        class="w-full text-sm text-brand-800 underline min-h-11"
        @click="simple = true"
      >
        {{ t('easy.simpleForm') }}
      </button>
    </div>
  </form>
</template>
