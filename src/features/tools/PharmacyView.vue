<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { useFeatures } from '@/features/tools/features'
import {
  pharmacyDashboard,
  receivePharmacyBatch,
  savePharmacyItem,
  totalUnits,
  writeOffExpired,
  type ExpiryState,
  type PharmacyBatch,
} from '@/features/tools/pharmacyApi'
import { dayName, useToolData } from '@/features/tools/useToolData'

/**
 * Pharmacy management (ADR-016): batch numbers, expiry alerts (FEFO), pack-to-unit receiving,
 * and expired write-offs. Stays within bookkeeping; clinical/EMR features are excluded on purpose.
 */
const { t, locale } = useI18n()
const features = useFeatures()
onMounted(() => void features.ensure())

const { data, error, loading, load, run, manages, role } = useToolData(pharmacyDashboard)
const canReceive = () => role.value !== 'viewer'

const addingItem = ref(false)
const itemName = ref('')
const genericName = ref('')
const unitLabel = ref('Card')
const packSize = ref('10')
const lowAt = ref('5')

const receiving = ref(false)
const selectedItemId = ref('')
const batchNo = ref('')
const expiryDate = ref('')
const packs = ref('1')
const extraUnits = ref('0')

const saving = ref(false)
const notice = ref<string | null>(null)
const confirmingWriteOff = ref<string | null>(null)

const number = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(value)
const parsePositive = (text: string, allowZero = true): number | null => {
  const clean = text.trim().replace(',', '.')
  if (clean === '') return allowZero ? 0 : null
  if (!/^\d+(\.\d{1,2})?$/.test(clean)) return null
  const val = Number(clean)
  return val <= 1_000_000 ? val : null
}

const itemOptions = computed(() =>
  (data.value?.items ?? []).map((item) => ({
    value: item.id,
    label: item.generic_name ? `${item.name} (${item.generic_name})` : item.name,
  })),
)

const selectedItem = computed(() => (data.value?.items ?? []).find((i) => i.id === selectedItemId.value) ?? null)

const receivePreview = computed(() => {
  const item = selectedItem.value
  const p = parsePositive(packs.value) ?? 0
  const e = parsePositive(extraUnits.value) ?? 0
  if (!item) return 0
  return totalUnits(p, item.pack_size, e)
})

function startReceive() {
  receiving.value = true
  addingItem.value = false
  notice.value = null
  if (!selectedItemId.value && data.value?.items[0]) {
    selectedItemId.value = data.value.items[0].id
  }
}

async function submitItem() {
  const pSize = parsePositive(packSize.value, false)
  const low = parsePositive(lowAt.value)
  if (!itemName.value.trim() || pSize === null || pSize < 1 || pSize > 10000 || low === null) {
    error.value = t('errors.AZ_INVALID_INPUT')
    return
  }
  saving.value = true
  notice.value = null
  const ok = await run((id) =>
    savePharmacyItem(id, null, {
      name: itemName.value.trim(),
      genericName: genericName.value.trim() || null,
      unitLabel: unitLabel.value.trim() || 'unit',
      packSize: pSize,
      lowAt: low,
    }),
  )
  saving.value = false
  if (!ok) return
  itemName.value = ''
  genericName.value = ''
  unitLabel.value = 'Card'
  packSize.value = '10'
  lowAt.value = '5'
  addingItem.value = false
  notice.value = t('tools.pharmacy.itemSaved')
  await load()
}

async function submitBatch() {
  const p = parsePositive(packs.value)
  const e = parsePositive(extraUnits.value)
  if (!selectedItemId.value || !batchNo.value.trim() || p === null || e === null || receivePreview.value <= 0) {
    error.value = t('errors.AZ_INVALID_INPUT')
    return
  }
  saving.value = true
  notice.value = null
  const ok = await run((id) =>
    receivePharmacyBatch(id, {
      itemId: selectedItemId.value,
      batchNo: batchNo.value.trim(),
      expiryDate: expiryDate.value.trim() || null,
      packs: p,
      extraUnits: e,
    }),
  )
  saving.value = false
  if (!ok) return
  batchNo.value = ''
  expiryDate.value = ''
  packs.value = '1'
  extraUnits.value = '0'
  receiving.value = false
  notice.value = t('tools.pharmacy.batchSaved')
  await load()
}

async function confirmWriteOff(batch: PharmacyBatch) {
  saving.value = true
  notice.value = null
  const ok = await run((id) => writeOffExpired(id, batch.id))
  saving.value = false
  confirmingWriteOff.value = null
  if (ok) {
    notice.value = t('tools.pharmacy.writtenOff')
    await load()
  }
}

const badgeClass = (state: ExpiryState) => {
  if (state === 'expired') return 'bg-rose-50 text-rose-800 border-rose-200'
  if (state === 'soon_30') return 'bg-amber-50 text-amber-900 border-amber-200'
  if (state === 'soon_90') return 'bg-yellow-50 text-yellow-900 border-yellow-200'
  return 'bg-emerald-50 text-emerald-800 border-emerald-200'
}
useFeatureUsage('pharmacy')
</script>

<template>
  <PageHeader :title="t('tools.names.pharmacy')" back />
  <section class="p-4 md:p-6 space-y-5 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <!-- Expiry radar summary -->
      <div class="grid grid-cols-3 gap-2" data-testid="pharmacy-summary">
        <div
          class="rounded-xl border p-3 text-center"
          :class="data.expired_count > 0 ? 'border-rose-300 bg-rose-50' : 'border-slate-200 bg-white'"
        >
          <p class="text-xs font-medium text-slate-600">{{ t('tools.pharmacy.expired') }}</p>
          <p class="text-xl font-bold tabular-nums" :class="data.expired_count > 0 ? 'text-rose-800' : 'text-slate-900'" data-testid="pharmacy-expired-count">
            {{ data.expired_count }}
          </p>
        </div>
        <div
          class="rounded-xl border p-3 text-center"
          :class="data.expiring_30d_count > 0 ? 'border-amber-300 bg-amber-50' : 'border-slate-200 bg-white'"
        >
          <p class="text-xs font-medium text-slate-600">{{ t('tools.pharmacy.soon30') }}</p>
          <p class="text-xl font-bold tabular-nums" :class="data.expiring_30d_count > 0 ? 'text-amber-900' : 'text-slate-900'" data-testid="pharmacy-soon30-count">
            {{ data.expiring_30d_count }}
          </p>
        </div>
        <div class="rounded-xl border border-slate-200 bg-white p-3 text-center">
          <p class="text-xs font-medium text-slate-600">{{ t('tools.pharmacy.soon90') }}</p>
          <p class="text-xl font-bold tabular-nums text-slate-900">{{ data.expiring_90d_count }}</p>
        </div>
      </div>

      <!-- Actions -->
      <div class="flex flex-wrap gap-2">
        <AppButton v-if="manages && !addingItem" variant="secondary" data-testid="pharmacy-add-item" @click="addingItem = true; receiving = false">
          {{ t('tools.pharmacy.addItem') }}
        </AppButton>
        <AppButton v-if="canReceive() && data.items.length > 0 && !receiving" data-testid="pharmacy-receive-btn" @click="startReceive">
          {{ t('tools.pharmacy.receiveBatch') }}
        </AppButton>
      </div>

      <!-- Add medicine item form -->
      <form v-if="addingItem" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="pharmacy-item-form" @submit.prevent="submitItem">
        <h2 class="font-semibold text-slate-900">{{ t('tools.pharmacy.addItem') }}</h2>
        <AppInput v-model="itemName" :label="t('tools.pharmacy.itemName')" :placeholder="t('tools.pharmacy.itemNamePlaceholder')" :maxlength="80" required />
        <AppInput v-model="genericName" :label="t('tools.pharmacy.genericName')" :placeholder="t('tools.pharmacy.genericPlaceholder')" :maxlength="80" />
        <div class="grid grid-cols-2 gap-3">
          <AppInput v-model="unitLabel" :label="t('tools.pharmacy.unitLabel')" :placeholder="t('tools.pharmacy.unitPlaceholder')" :maxlength="24" required />
          <AppInput v-model="packSize" :label="t('tools.pharmacy.packSize')" inputmode="decimal" :maxlength="8" :hint="t('tools.pharmacy.packHint')" required />
        </div>
        <AppInput v-model="lowAt" :label="t('tools.stock.warnAt')" inputmode="decimal" :maxlength="10" />
        <div class="flex gap-2">
          <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
          <AppButton variant="ghost" @click="addingItem = false">{{ t('app.cancel') }}</AppButton>
        </div>
      </form>

      <!-- Receive batch form -->
      <form v-if="receiving" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="pharmacy-batch-form" @submit.prevent="submitBatch">
        <h2 class="font-semibold text-slate-900">{{ t('tools.pharmacy.receiveBatch') }}</h2>
        <AppSelect v-model="selectedItemId" :label="t('tools.pharmacy.selectItem')" :options="itemOptions" />
        <div class="grid grid-cols-2 gap-3">
          <AppInput v-model="batchNo" :label="t('tools.pharmacy.batchNo')" placeholder="BN-2026A" :maxlength="40" required />
          <AppInput v-model="expiryDate" :label="t('tools.pharmacy.expiryDate')" type="date" />
        </div>
        <div class="grid grid-cols-2 gap-3">
          <AppInput v-model="packs" :label="t('tools.pharmacy.packs')" inputmode="decimal" :maxlength="8" />
          <AppInput v-model="extraUnits" :label="t('tools.pharmacy.extraUnits')" inputmode="decimal" :maxlength="8" />
        </div>
        <p v-if="selectedItem" class="text-sm font-medium text-brand-800" data-testid="pharmacy-unit-preview">
          {{ t('tools.pharmacy.receivePreview', { total: number(receivePreview), unit: selectedItem.unit_label, packSize: number(selectedItem.pack_size) }) }}
        </p>
        <div class="flex gap-2">
          <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
          <AppButton variant="ghost" @click="receiving = false">{{ t('app.cancel') }}</AppButton>
        </div>
      </form>

      <!-- Active batches sorted by urgency (FEFO) -->
      <div class="space-y-2">
        <h2 class="font-semibold text-slate-900">{{ t('tools.pharmacy.batchesTitle') }}</h2>
        <p v-if="data.batches.length === 0" class="rounded-xl border border-slate-200 bg-white p-4 text-sm text-slate-600">
          {{ t('tools.pharmacy.noBatches') }}
        </p>
        <ul v-else class="space-y-3">
          <li
            v-for="batch in data.batches"
            :key="batch.id"
            class="rounded-xl border bg-white p-4 space-y-2"
            :class="batch.expiry_state === 'expired' ? 'border-rose-300' : batch.expiry_state === 'soon_30' ? 'border-amber-300' : 'border-slate-200'"
            data-testid="pharmacy-batch-row"
          >
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0 space-y-1">
                <p class="font-semibold text-slate-900 break-words">
                  {{ batch.item_name }}
                  <span v-if="batch.generic_name" class="text-sm font-normal text-slate-600">· {{ batch.generic_name }}</span>
                </p>
                <div class="flex flex-wrap items-center gap-2 text-xs">
                  <span class="font-mono rounded bg-slate-100 px-2 py-0.5 text-slate-800">{{ batch.batch_no }}</span>
                  <span class="rounded-full border px-2 py-0.5 font-medium" :class="badgeClass(batch.expiry_state)">
                    {{ batch.expiry_date ? dayName(batch.expiry_date, locale) : t('tools.pharmacy.noExpiry') }}
                  </span>
                </div>
              </div>
              <div class="shrink-0 text-right">
                <p class="text-xl font-bold tabular-nums text-slate-900">{{ number(batch.quantity) }}</p>
                <p class="text-xs text-slate-600">{{ batch.unit_label }}</p>
              </div>
            </div>

            <div v-if="manages && (batch.expiry_state === 'expired' || batch.expiry_state === 'soon_30')" class="pt-1">
              <div v-if="confirmingWriteOff === batch.id" class="flex flex-wrap items-center gap-2">
                <AppButton variant="danger" :loading="saving" data-testid="pharmacy-confirm-writeoff" @click="confirmWriteOff(batch)">
                  {{ t('tools.pharmacy.confirmWriteOff') }}
                </AppButton>
                <AppButton variant="ghost" @click="confirmingWriteOff = null">{{ t('app.cancel') }}</AppButton>
              </div>
              <button
                v-else
                type="button"
                class="text-sm underline text-rose-800 min-h-11"
                data-testid="pharmacy-writeoff-btn"
                @click="confirmingWriteOff = batch.id"
              >
                {{ t('tools.pharmacy.writeOff') }}
              </button>
            </div>
          </li>
        </ul>
      </div>

      <p v-if="features.has('paper')" class="text-sm text-slate-600">
        {{ t('tools.pharmacy.paperTip') }}
        <RouterLink :to="{ name: 'tool-paper' }" class="underline font-semibold text-brand-800">{{ t('tools.names.paper') }}</RouterLink>
      </p>
    </template>
  </section>
</template>
