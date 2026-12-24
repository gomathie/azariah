<script setup lang="ts">
/**
 * Count the money. Free for every shop. Anyone who works in the shop counts; the owner or a manager also sees
 * what the books expected and can write a difference into the books. Staff are not shown it, so the count is real.
 */
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { listAccountBalances, type AccountBalance } from '@/features/accounts/api'
import { adjustCount, closeDay, listCounts, type CountRow } from '@/features/tools/api'
import { useBusinessStore } from '@/stores/business'
import { friendlyDate } from '@/utils/dates'
import { errorKey } from '@/utils/errorMessage'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const business = useBusinessStore()
const accounts = ref<AccountBalance[]>([])
const accountId = ref('')
const counted = ref<bigint | null>(null)
const note = ref('')
const counts = ref<CountRow[]>([])
const result = ref<{ difference_minor: number } | null>(null)
const saving = ref(false)
const error = ref<string | null>(null)
const manages = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
const day = (iso: string) =>
  friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }, business.current?.timezone)

async function loadCounts(id: string) {
  counts.value = manages.value ? await listCounts(id) : []
}

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    error.value = null
    try {
      accounts.value = await listAccountBalances(id)
      accountId.value = (accounts.value.find((a) => a.type === 'cash') ?? accounts.value[0])?.id ?? ''
      await loadCounts(id)
    } catch (e) {
      error.value = t(errorKey(e))
    }
  },
  { immediate: true },
)

async function act(work: (id: string) => Promise<void>) {
  const id = business.current?.id
  if (!id || saving.value) return
  saving.value = true
  error.value = null
  try {
    await work(id)
    await loadCounts(id)
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}

function save() {
  const amount = counted.value
  if (amount === null || !accountId.value) return
  result.value = null
  void act(async (id) => {
    result.value = await closeDay(id, accountId.value, amount, note.value.trim() || null)
    counted.value = null
    note.value = ''
  })
}

function writeDown(countId: string) {
  const reason = window.prompt(t('tools.day.reason'))?.trim()
  if (reason) void act(async (id) => void (await adjustCount(id, countId, reason.slice(0, 200))))
}
</script>

<template>
  <PageHeader :title="t('tools.day.countTitle')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <form class="space-y-3" data-testid="count-form" @submit.prevent="save">
      <p class="text-slate-700">{{ t('tools.day.countHint') }}</p>
      <AppSelect v-if="accounts.length > 1" v-model="accountId" :label="t('tools.day.account')" :options="accounts.map((a) => ({ value: a.id, label: a.name }))" />
      <MoneyInput v-model="counted" :label="t('tools.day.counted')" :currency="currency" :minor-unit="minorUnit" />
      <AppInput v-model="note" :label="t('tools.day.note')" :maxlength="200" />
      <AppButton type="submit" block :loading="saving" :disabled="counted === null || !accountId">{{ t('tools.day.saveCount') }}</AppButton>
    </form>
    <template v-if="result">
      <AppAlert v-if="!manages" kind="success">{{ t('tools.day.countSaved') }}</AppAlert>
      <AppAlert v-else-if="result.difference_minor === 0" kind="success">{{ t('tools.day.matches') }}</AppAlert>
      <AppAlert v-else-if="result.difference_minor < 0" kind="warning">{{ t('tools.day.short', { amount: money(-result.difference_minor) }) }}</AppAlert>
      <AppAlert v-else kind="warning">{{ t('tools.day.over', { amount: money(result.difference_minor) }) }}</AppAlert>
    </template>
    <template v-if="manages && counts.length > 0">
      <h2 class="font-semibold text-slate-900">{{ t('tools.day.counts') }}</h2>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="c in counts" :key="c.id" class="px-4 py-3 text-sm space-y-1" data-testid="count-line">
          <p class="font-medium">{{ c.account }} · {{ c.by }} · {{ day(c.date) }}</p>
          <p class="text-slate-600">{{ t('tools.day.countLine', { counted: money(c.counted_minor), expected: money(c.expected_minor) }) }}</p>
          <p v-if="c.difference_minor < 0" class="font-semibold text-amber-800">{{ t('tools.day.short', { amount: money(-c.difference_minor) }) }}</p>
          <p v-else-if="c.difference_minor > 0" class="font-semibold text-amber-800">{{ t('tools.day.over', { amount: money(c.difference_minor) }) }}</p>
          <p v-if="c.note" class="text-slate-600 break-words">{{ c.note }}</p>
          <p v-if="c.adjusted" class="text-slate-600">{{ t('tools.day.writtenDown') }}</p>
          <AppButton v-else-if="c.difference_minor !== 0" type="button" variant="secondary" :disabled="saving" data-testid="write-down" @click="writeDown(c.id)">
            {{ t('tools.day.writeDown') }}
          </AppButton>
        </li>
      </ul>
    </template>
  </section>
</template>
