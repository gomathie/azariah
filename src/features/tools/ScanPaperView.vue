<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
/**
 * Scan a paper (early feature `paper`): take or choose a photo, read it on this phone, and if no
 * amount is found ask the cloud reader (handwriting). Show a draft. Post only when the person
 * confirms. Never silent posting.
 */
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import { defaultCategoryId } from '@/features/expenses/defaultCategory'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { createExpense } from '@/features/expenses/api'
import { createSale } from '@/features/sales/api'
import { isSavedOnDevice } from '@/lib/offline/save'
import { browserIsOffline } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { useFeatures } from '@/features/tools/features'
import { shrinkPaper, type ShrunkPaper } from '@/features/tools/paperImage'
import { draftFromPaper } from '@/features/tools/paperOcr'
import { savePaperPhoto, linkAttachment, readPaperInCloud } from '@/features/tools/paperApi'
import { guessFromOcr, type PaperDraftGuess, type PaperDraftKind } from '@/features/tools/paperParse'
import { errorKey } from '@/utils/errorMessage'

const { t } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()
const features = useFeatures()

const step = ref<'pick' | 'reading' | 'review'>('pick')
const shrunk = ref<ShrunkPaper | null>(null)
const attachmentId = ref<string | null>(null)
const kind = ref<PaperDraftKind>('expense')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const categoryId = ref('')
const description = ref('')
const when = ref(nowLocalInput())
const notice = ref<string | null>(null)
const error = ref<string | null>(null)
const loading = ref(false)
const readText = ref('')
const fileInput = ref<HTMLInputElement | null>(null)

const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const kindOptions = computed(() => [
  { value: 'sale', label: t('tools.paper.kindSale') },
  { value: 'expense', label: t('tools.paper.kindExpense') },
])
const categories = computed(() =>
  catalog.categories.filter((c) => c.kind === (kind.value === 'sale' ? 'sale' : 'operating_expense')),
)

onMounted(async () => {
  await features.ensure()
  if (business.current?.id) await catalog.load(business.current.id).catch(() => undefined)
})

onBeforeUnmount(() => {
  if (shrunk.value?.objectUrl) URL.revokeObjectURL(shrunk.value.objectUrl)
})

function nowLocalInput(): string {
  const date = new Date()
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}

function openPicker() {
  fileInput.value?.click()
}

function applyGuess(guess: PaperDraftGuess, fromCloud: boolean) {
  kind.value = guess.kind
  amount.value = guess.amountMinor
  description.value = guess.description ?? ''
  if (guess.confidence === 'none') {
    notice.value = t('tools.paper.readNothing')
  } else if (fromCloud) {
    notice.value = t('tools.paper.readCloud')
  } else {
    notice.value = t('tools.paper.readSome')
  }
}

async function onFile(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = null
  notice.value = null
  readText.value = ''
  if (browserIsOffline()) {
    error.value = t('tools.paper.needConnection')
    return
  }
  const current = business.current
  if (!current) return

  const next = await shrinkPaper(file)
  if (!next) {
    error.value = t('tools.paper.badImage')
    return
  }
  if (shrunk.value?.objectUrl) URL.revokeObjectURL(shrunk.value.objectUrl)
  shrunk.value = next
  step.value = 'reading'
  loading.value = true
  try {
    const meta = await savePaperPhoto(current.id, next.blob, next.mimeType, null)
    attachmentId.value = meta.attachment_id
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t(errorKey(e))
    step.value = 'pick'
    loading.value = false
    return
  }
  // Printed slips: on-phone OCR. Handwriting or a miss: cloud reader, if the owner has set the key.
  let guess: PaperDraftGuess = { kind: 'expense', amountMinor: null, description: null, confidence: 'none' }
  let fromCloud = false
  try {
    const draft = await Promise.race([
      draftFromPaper(next.objectUrl, minorUnit.value),
      new Promise<never>((_, reject) => setTimeout(() => reject(new Error('ocr-timeout')), 60_000)),
    ])
    guess = draft.guess
    readText.value = draft.text.slice(0, 800)
  } catch {
    guess = { kind: 'expense', amountMinor: null, description: null, confidence: 'none' }
  }
  // Handwriting can invent a stray digit. Ask the cloud reader unless the phone
  // already found one clear amount with sale or spending words.
  const phoneIsSure = guess.amountMinor !== null && guess.confidence === 'some'
  if (!phoneIsSure && !browserIsOffline()) {
    try {
      const cloud = await Promise.race([
        readPaperInCloud(current.id, next.blob, next.mimeType),
        new Promise<string>((_, reject) => setTimeout(() => reject(new Error('cloud-timeout')), 25_000)),
      ])
      if (cloud) {
        const cloudGuess = guessFromOcr(cloud, minorUnit.value)
        if (cloudGuess.amountMinor !== null) {
          guess = cloudGuess
          readText.value = cloud.slice(0, 800)
          fromCloud = true
        } else if (guess.amountMinor === null && (cloudGuess.confidence !== 'none' || cloud.length > readText.value.length)) {
          if (cloudGuess.confidence !== 'none') guess = cloudGuess
          readText.value = cloud.slice(0, 800)
        }
      }
    } catch {
      /* The person still types the figures. Cloud failure must not block Save. */
    }
  }
  applyGuess(guess, fromCloud)
  if (!accountId.value && catalog.accounts[0]) accountId.value = catalog.accounts[0].id
  categoryId.value = defaultCategoryId(categories.value)
  step.value = 'review'
  loading.value = false
}

async function save() {
  error.value = null
  const current = business.current
  if (loading.value || !current || !attachmentId.value) return
  if (amount.value === null || amount.value <= 0n) {
    error.value = t('errors.invalid_amount')
    return
  }
  if (!accountId.value) {
    if (catalog.accounts[0]) accountId.value = catalog.accounts[0].id
  }
  if (!accountId.value) {
    error.value = t('errors.required')
    return
  }
  if (browserIsOffline()) {
    error.value = t('tools.paper.needConnection')
    return
  }
  loading.value = true
  try {
    let transactionId: string
    if (kind.value === 'sale') {
      const result = await createSale({
        clientOperationId: crypto.randomUUID(),
        businessId: current.id,
        occurredAt: new Date(when.value).toISOString(),
        amountMinor: amount.value,
        receivedMinor: amount.value,
        moneyAccountId: accountId.value,
        contactId: null,
        categoryId: categoryId.value || null,
        description: description.value.trim() || null,
        note: null,
      })
      if (isSavedOnDevice(result)) {
        error.value = t('tools.paper.needConnection')
        return
      }
      transactionId = result.transaction_id
    } else {
      if (!categoryId.value) categoryId.value = defaultCategoryId(categories.value)
      if (!categoryId.value) {
        error.value = t('errors.required')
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
          note: null,
        },
        'operating',
      )
      if (isSavedOnDevice(result)) {
        error.value = t('tools.paper.needConnection')
        return
      }
      transactionId = result.transaction_id
    }
    await linkAttachment(current.id, attachmentId.value, transactionId)
    await router.push({ name: 'transaction', params: { transactionId } })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t(errorKey(e))
  } finally {
    loading.value = false
  }
}
useFeatureUsage('paper')
</script>

<template>
  <PageHeader :title="t('tools.names.paper')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <p class="text-sm text-slate-700">{{ t('tools.paper.intro') }}</p>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>

    <input
      ref="fileInput"
      type="file"
      accept="image/jpeg,image/png"
      capture="environment"
      class="sr-only"
      data-testid="paper-file"
      :aria-label="t('tools.paper.takePhoto')"
      tabindex="-1"
      @change="onFile"
    />

    <template v-if="step === 'pick' || step === 'reading'">
      <AppButton type="button" block size="lg" class="md:w-auto" :loading="loading" data-testid="paper-pick" @click="openPicker">
        {{ t('tools.paper.takePhoto') }}
      </AppButton>
      <p v-if="step === 'reading'" class="text-sm text-slate-600">{{ t('tools.paper.reading') }}</p>
      <p class="text-sm text-slate-600">{{ t('tools.paper.honest') }}</p>
    </template>

    <template v-else>
      <img
        v-if="shrunk"
        :src="shrunk.objectUrl"
        alt=""
        class="w-full max-h-56 object-contain rounded-xl border border-slate-200 bg-white"
      />
      <p v-if="readText" class="text-sm text-slate-600 whitespace-pre-wrap" data-testid="paper-read-text">
        {{ t('tools.paper.whatWeRead') }}
        {{ readText }}
      </p>
      <ChoiceButtons
        :model-value="kind"
        name="paper-kind"
        :legend="t('tools.paper.kind')"
        :options="kindOptions"
        @update:model-value="kind = $event as PaperDraftKind"
      />
      <MoneyInput v-model="amount" :label="t('tools.paper.amount')" :currency="currency" :minor-unit="minorUnit" />
      <AppSelect
        v-model="accountId"
        :label="kind === 'sale' ? t('sale.account') : t('expense.account')"
        :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))"
      />
      <AppSelect
        v-if="kind === 'expense' || categories.length"
        v-model="categoryId"
        :label="t('expense.category')"
        :options="categories.map((c) => ({ value: c.id, label: c.name }))"
      />
      <AppInput v-model="description" :label="t('tools.paper.what')" />
      <AppInput v-model="when" :label="t('sale.when')" type="datetime-local" />
      <AppButton type="button" block size="lg" :loading="loading" data-testid="paper-save" @click="save">
        {{ t('tools.paper.save') }}
      </AppButton>
      <AppButton type="button" block variant="secondary" :disabled="loading" @click="openPicker">
        {{ t('tools.paper.another') }}
      </AppButton>
    </template>
  </section>
</template>
