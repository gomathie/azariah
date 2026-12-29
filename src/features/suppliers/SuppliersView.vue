<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
/** Who the shop owes. A debt is made by choosing "Pay later" when recording spending. */
import { computed, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { localInput } from '@/features/daybook/changeEntry'
import { listSuppliers, paySupplier, type SupplierRow } from '@/features/suppliers/api'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { errorKey } from '@/utils/errorMessage'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const business = useBusinessStore()
const rows = ref<SupplierRow[]>([])
const total = ref(0)
const loaded = ref(false)
const error = ref<string | null>(null)
// Paying someone ahead who is not on the list yet.
const router = useRouter()
const catalog = useCatalogStore()
const adding = ref(false)
const newName = ref('')
const amount = ref<bigint | null>(null)
const accountId = ref('')
const saving = ref(false)
/** Set once when the form opens, so a retry sends the same entry. */
const when = ref('')
const canWrite = computed(() => business.current?.role !== 'viewer')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)

async function openForm() {
  const id = business.current?.id
  if (!id) return
  adding.value = true
  when.value = localInput(new Date())
  await catalog.load(id)
  accountId.value ||= catalog.accounts[0]?.id ?? ''
}

async function payNew() {
  const id = business.current?.id
  if (!id || saving.value) return
  error.value = null
  if (!newName.value.trim() || amount.value === null || amount.value <= 0n || !accountId.value) {
    error.value = t(!newName.value.trim() ? 'errors.AZ_CONTACT_REQUIRED' : 'errors.invalid_amount')
    return
  }
  saving.value = true
  try {
    const paid = await paySupplier({
      businessId: id,
      supplierId: null,
      supplierName: newName.value.trim(),
      occurredAt: new Date(when.value).toISOString(),
      amountMinor: amount.value,
      accountId: accountId.value,
      note: null,
    })
    await router.push({ name: 'supplier', params: { supplierId: (paid as { supplier_id?: string }).supplier_id } })
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}

const currency = computed(() => business.current?.currency_code ?? 'GHS')
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    error.value = null
    try {
      const found = await listSuppliers(id)
      rows.value = found.suppliers
      total.value = found.total_minor
      loaded.value = true
    } catch (e) {
      error.value = t(errorKey(e))
    }
  },
  { immediate: true },
)
useFeatureUsage('suppliers')
</script>

<template>
  <PageHeader :title="t('suppliers.title')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <template v-if="loaded">
      <div class="rounded-2xl bg-brand-900 text-white p-5" data-testid="suppliers-total">
        <p class="text-sm text-brand-100">{{ t('suppliers.youOwe') }}</p>
        <p class="text-3xl font-bold tabular-nums">{{ money(total) }}</p>
      </div>
      <p v-if="rows.length === 0" class="text-slate-600">{{ t('suppliers.empty') }}</p>
      <ul v-else class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="row in rows" :key="row.id">
          <RouterLink :to="{ name: 'supplier', params: { supplierId: row.id } }" class="px-4 py-3 min-h-14 flex items-center justify-between gap-3 hover:bg-slate-50">
            <span class="font-medium break-words min-w-0">{{ row.name }}</span>
            <span v-if="(row.ahead_minor ?? 0) > 0" class="tabular-nums shrink-0 text-emerald-800">{{ t('suppliers.ahead', { amount: money(row.ahead_minor ?? 0) }) }}</span>
            <span v-else class="tabular-nums shrink-0">{{ money(row.owed_minor) }}</span>
          </RouterLink>
        </li>
      </ul>
      <AppButton v-if="canWrite && !adding" type="button" variant="secondary" block data-testid="pay-ahead" @click="openForm">{{ t('suppliers.payNew') }}</AppButton>
      <form v-if="adding" class="space-y-3" novalidate @submit.prevent="payNew">
        <AppInput v-model="newName" :label="t('suppliers.name')" :maxlength="120" />
        <MoneyInput v-model="amount" :label="t('suppliers.amount')" :currency="currency" :minor-unit="minorUnit" />
        <AppSelect v-model="accountId" :label="t('suppliers.paidFrom')" :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))" />
        <AppButton type="submit" block :loading="saving">{{ t('suppliers.pay') }}</AppButton>
      </form>
    </template>
  </section>
</template>
