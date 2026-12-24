<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import EntryDate from '@/components/ui/EntryDate.vue'
import ChargeField from '@/features/daybook/ChargeField.vue'
import { getCharge, recordWithCharge } from '@/features/daybook/charges'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import MoneyInput from '@/components/ui/MoneyInput.vue'
import { getCustomerMoney, recordCollection, recordDeposit, splitPayment } from '@/features/customers/api'
import { localInput } from '@/features/daybook/changeEntry'
import { useChangeEntry } from '@/features/daybook/useChangeEntry'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'
import { formatMoney, minorForRpc } from '@/utils/money'

const { t, locale } = useI18n()
const route = useRoute()
const router = useRouter()
const business = useBusinessStore()
const catalog = useCatalogStore()

const contactId = computed(() => String(route.params.contactId))
const amount = ref<bigint | null>(null)
const accountId = ref('')
const note = ref('')
const when = ref(nowLocalInput())
/** A fee paid on top; saved as spending with the same step. */
const charge = ref<bigint | null>(null)
const outstanding = ref(0n)
/** What this customer has already paid ahead. */
const deposit = ref(0n)
const debtReady = ref<Promise<void> | null>(null)
const error = ref<string | null>(null)
const loading = ref(false)
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const minorUnit = computed(() => business.current?.minor_unit ?? 2)

watch(
  () => business.current?.id,
  (id) => {
    if (!id) return
    debtReady.value = (async () => {
      await catalog.load(id)
      if (!accountId.value && catalog.accounts[0]) accountId.value = catalog.accounts[0].id
      const money = await getCustomerMoney(id, contactId.value)
      outstanding.value = money.owedMinor
      deposit.value = money.depositMinor
    })().catch(() => {
      error.value = t('errors.generic')
    })
  },
  { immediate: true },
)

/**
 * `?change=<entry id>`: fix a saved payment in one step. The old payment is taken back first, so what the customer
 * owes is shown with it added back; a new amount above that is refused (no deposit is made while changing).
 */
const { changeId, ready: changeReady, blocked: changeBlocked, save: saveChange } = useChangeEntry(['collection'], async (entry) => {
  if (business.current && changeId) void getCharge(business.current.id, changeId).then((found) => (charge.value = found))
  await debtReady.value
  amount.value = BigInt(entry.amount_minor)
  if (entry.money_account_id) accountId.value = entry.money_account_id
  note.value = entry.note ?? ''
  when.value = localInput(new Date(entry.occurred_at))
  outstanding.value += BigInt(entry.amount_minor)
})

/**
 * A payment above the debt is never saved as a payment; the database refuses it too (AZ_EXCEEDS_DEBT).
 * Two questions, not a bare error, so the person sees what they typed against what is owed
 * and picks what they meant: fix the amount, keep the extra as a deposit for the customer,
 * record only the debt, or add the sale they forgot.
 */
const overStep = ref<0 | 1 | 2>(0)
const overPanel = ref<HTMLElement | null>(null)
const customerName = computed(
  () => catalog.contacts.find((c) => c.id === contactId.value)?.name ?? t('collection.theCustomer'),
)
const money = (minor: bigint) => formatMoney(minor, currency.value, locale.value)
const overWords = computed(() => ({
  name: customerName.value,
  owed: money(outstanding.value),
  typed: money(amount.value ?? 0n),
  extra: money((amount.value ?? 0n) - outstanding.value),
}))

async function showOver(step: 1 | 2) {
  overStep.value = step
  await nextTick()
  overPanel.value?.focus()
}

async function submit() {
  if (loading.value) return
  error.value = null
  const current = business.current
  if (!current || amount.value === null) {
    error.value = t('errors.invalid_amount')
    return
  }
  if (debtReady.value) {
    // Busy while waiting for the accounts and the debt, so a second tap cannot save the payment twice.
    loading.value = true
    await debtReady.value
    loading.value = false
  }
  if (!accountId.value && catalog.accounts[0]) accountId.value = catalog.accounts[0].id
  if (!accountId.value) {
    error.value = t('errors.required')
    return
  }
  if (changeId) {
    if (amount.value <= 0n) {
      error.value = t('errors.invalid_amount')
      return
    }
    if (amount.value > outstanding.value) {
      error.value = t('errors.AZ_EXCEEDS_DEBT')
      return
    }
    loading.value = true
    try {
      await saveChange(current.id, {
        occurred_at: new Date(when.value).toISOString(),
        amount_minor: minorForRpc(amount.value),
        money_account_id: accountId.value,
        contact_id: contactId.value,
        note: note.value.trim() || null,
        charge_minor: minorForRpc(charge.value ?? 0n),
      })
      await router.push({ name: 'customer-detail', params: { contactId: contactId.value }, query: { saved: 'payment' } })
    } catch (e) {
      error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
    } finally {
      loading.value = false
    }
    return
  }
  if (amount.value > outstanding.value) {
    await showOver(1)
    return
  }
  await save(amount.value)
}

/**
 * Saves what goes to the debt as a payment and, when asked, the rest as a deposit. These are two
 * entries. If the first is saved and the second fails, the screen is left showing only what is
 * still to save (nothing owed, the extra as the amount), so trying again cannot save the payment twice.
 */
async function save(amountMinor: bigint, keepExtra = false) {
  const current = business.current
  if (!current || loading.value) return
  overStep.value = 0
  loading.value = true
  const entry = {
    businessId: current.id,
    occurredAt: new Date(when.value).toISOString(),
    contactId: contactId.value,
    moneyAccountId: accountId.value,
    note: note.value.trim() || null,
  }
  const { payMinor, depositMinor } = keepExtra
    ? splitPayment(amountMinor, outstanding.value)
    : { payMinor: amountMinor, depositMinor: 0n }
  try {
    if (payMinor > 0n) {
      if (charge.value !== null && charge.value > 0n) {
        await recordWithCharge(
          current.id,
          'collection',
          {
            occurred_at: entry.occurredAt,
            amount_minor: minorForRpc(payMinor),
            contact_id: entry.contactId,
            money_account_id: entry.moneyAccountId,
            note: entry.note,
          },
          charge.value,
        )
        // Saved with this payment; a second try for the rest must not add it again.
        charge.value = null
      } else {
        await recordCollection({ ...entry, clientOperationId: crypto.randomUUID(), amountMinor: payMinor })
      }
      outstanding.value -= payMinor
      amount.value = depositMinor > 0n ? depositMinor : amount.value
    }
    if (depositMinor > 0n) {
      await recordDeposit({ ...entry, clientOperationId: crypto.randomUUID(), amountMinor: depositMinor })
    }
    await router.push({
      name: 'customer-detail',
      params: { contactId: contactId.value },
      query: { saved: depositMinor > 0n ? 'deposit' : 'payment' },
    })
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
  <PageHeader :title="changeId ? t('change.title') : t('collection.record')" back />

  <section v-if="changeId && (!changeReady || changeBlocked)" class="p-4 max-w-lg" data-testid="change-wait">
    <AppAlert v-if="changeBlocked" kind="warning">{{ changeBlocked }}</AppAlert>
    <p v-else class="text-slate-600">{{ t('app.loading') }}</p>
  </section>
  <form v-else class="p-4 space-y-4 max-w-lg" @submit.prevent="submit">
    <p class="text-slate-700">
      {{ t('collection.outstanding') }}: {{ formatMoney(outstanding, currency, locale) }}
    </p>
    <p v-if="deposit > 0n" class="text-slate-700" data-testid="paid-ahead">
      {{ t('customers.paidAhead') }}: {{ formatMoney(deposit, currency, locale) }}
    </p>
    <MoneyInput v-model="amount" :label="t('collection.amount')" :currency="currency" :minor-unit="minorUnit" />
    <AppSelect
      v-model="accountId"
      :label="t('collection.account')"
      :options="catalog.accounts.map((a) => ({ value: a.id, label: a.name }))"
    />
    <ChargeField v-if="changeId || outstanding > 0n" v-model="charge" :currency="currency" :minor-unit="minorUnit" />
    <EntryDate v-model="when" />
    <AppInput v-model="note" :label="t('collection.note')" />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppButton type="submit" block size="lg" :loading="loading" data-testid="payment-save">{{ changeId ? t('change.save') : t('app.save') }}</AppButton>
  </form>

  <div
    v-if="overStep"
    class="no-print fixed inset-0 z-50 flex items-end sm:items-center justify-center bg-slate-900/50 p-0 sm:p-4"
    @keydown.esc="overStep = 0"
  >
    <div
      ref="overPanel"
      role="dialog"
      aria-modal="true"
      aria-labelledby="over-title"
      tabindex="-1"
      class="w-full sm:max-w-md bg-white rounded-t-2xl sm:rounded-2xl p-5 pb-[calc(1.25rem+env(safe-area-inset-bottom))] space-y-4 shadow-xl outline-none"
    >
      <p class="text-sm text-slate-600">{{ t('collection.overStep', { n: overStep }) }}</p>
      <template v-if="overStep === 1">
        <h2 id="over-title" class="text-lg font-semibold text-slate-900">{{ t('collection.overQ1', overWords) }}</h2>
        <p class="text-slate-700">
          {{ outstanding > 0n ? t('collection.overOwes', overWords) : t('collection.overOwesNothing', overWords) }}
          {{ t('collection.overTyped', overWords) }}
        </p>
        <AppButton block @click="overStep = 0">{{ t('collection.overFix') }}</AppButton>
        <AppButton block variant="secondary" @click="showOver(2)">{{ t('collection.overYes', overWords) }}</AppButton>
      </template>
      <template v-else>
        <h2 id="over-title" class="text-lg font-semibold text-slate-900">{{ t('collection.overQ2', overWords) }}</h2>
        <p class="text-slate-700">{{ t('collection.overWhy') }}</p>
        <AppButton block data-testid="keep-deposit" @click="save(amount ?? 0n, true)">
          {{ t('collection.overKeep', overWords) }}
        </AppButton>
        <AppButton v-if="outstanding > 0n" block variant="secondary" @click="save(outstanding)">
          {{ t('collection.overOnlyOwed', overWords) }}
        </AppButton>
        <AppButton block variant="secondary" @click="router.push({ name: 'add-sale' })">
          {{ t('collection.overNewSale') }}
        </AppButton>
        <AppButton block variant="ghost" @click="overStep = 0">{{ t('collection.overBack') }}</AppButton>
      </template>
    </div>
  </div>
</template>
