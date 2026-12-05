<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { listLoans, type LoanList } from '@/features/loans/api'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { friendlyDate } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

/** Money the shop borrowed: what is still to pay, and each loan. */
const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const data = ref<LoanList | null>(null)
const error = ref<string | null>(null)
const loading = ref(false)

const currency = computed(() => business.current?.currency_code ?? 'GHS')
// The database lets only an owner or manager record a loan, so others are not offered the button.
const canRecord = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
const day = (iso: string) => friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') })

async function load() {
  const id = business.current?.id
  if (!id) return
  loading.value = true
  error.value = null
  try {
    data.value = await listLoans(id)
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
  } finally {
    loading.value = false
  }
}

watch(() => business.current?.id, () => void load(), { immediate: true })
</script>

<template>
  <PageHeader :title="t('loans.title')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="route.query.saved === 'loan'" kind="success">{{ t('loans.saved') }}</AppAlert>
    <AppAlert v-if="route.query.saved === 'payment'" kind="success">{{ t('loans.paymentSaved') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <div class="rounded-2xl bg-brand-900 text-white p-5">
        <p class="text-sm text-brand-50">{{ t('loans.stillToPay') }}</p>
        <p class="text-3xl font-semibold tabular-nums" data-testid="loans-total">{{ money(data.total_outstanding_minor) }}</p>
      </div>

      <RouterLink
        v-if="canRecord"
        :to="{ name: 'loan-new' }"
        class="flex items-center justify-center min-h-12 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4"
      >
        {{ t('loans.add') }}
      </RouterLink>

      <div v-if="data.loans.length === 0" class="rounded-xl border border-slate-200 bg-white p-4 space-y-1">
        <p class="font-medium text-slate-900">{{ t('loans.emptyTitle') }}</p>
        <p class="text-slate-600">{{ t('loans.emptyBody') }}</p>
      </div>

      <ul v-else class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="loan in data.loans" :key="loan.id">
          <RouterLink :to="{ name: 'loan', params: { loanId: loan.id } }" class="px-4 py-3 min-h-14 flex items-center gap-3">
            <span class="min-w-0 flex-1">
              <span class="block font-medium text-slate-900 truncate">{{ loan.lender_name }}</span>
              <span class="block text-sm text-slate-600">
                {{ t('loans.borrowedOn', { amount: money(loan.principal_minor), date: day(loan.taken_on) }) }}
              </span>
            </span>
            <span class="text-right shrink-0">
              <span v-if="loan.outstanding_minor > 0" class="block font-semibold tabular-nums text-slate-900">{{
                money(loan.outstanding_minor)
              }}</span>
              <span
                v-else
                class="inline-block text-xs font-medium rounded-full bg-emerald-50 text-emerald-800 px-2 py-1"
                >{{ t('loans.paidOff') }}</span
              >
              <span v-if="loan.outstanding_minor > 0" class="block text-xs text-slate-600">{{ t('loans.stillToPay') }}</span>
            </span>
            <span aria-hidden="true" class="text-slate-400 text-xl leading-none">›</span>
          </RouterLink>
        </li>
      </ul>
    </template>
  </section>
</template>
