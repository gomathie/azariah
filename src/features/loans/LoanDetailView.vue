<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { getLoan, type LoanDetail } from '@/features/loans/api'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { friendlyDate } from '@/utils/dates'
import { formatMoney } from '@/utils/money'

/** One loan: who lent, what was borrowed, each payment back and what is left. */
const { t, locale } = useI18n()
const route = useRoute()
const business = useBusinessStore()
const loan = ref<LoanDetail | null>(null)
const error = ref<string | null>(null)

const loanId = computed(() => String(route.params.loanId ?? ''))
const currency = computed(() => business.current?.currency_code ?? 'GHS')
const canRecord = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')
const money = (minor: number) => formatMoney(BigInt(minor), currency.value, locale.value)
const day = (iso: string) => friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') })

async function load() {
  const id = business.current?.id
  if (!id || !loanId.value) return
  error.value = null
  try {
    loan.value = await getLoan(id, loanId.value)
  } catch (e) {
    loan.value = null
    error.value = e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
  }
}

watch([() => business.current?.id, loanId], () => void load(), { immediate: true })
</script>

<template>
  <PageHeader :title="loan?.lender_name ?? t('loans.one')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="route.query.saved === 'payment'" kind="success">{{ t('loans.paymentSaved') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="!loan && !error" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="loan">
      <div class="rounded-2xl bg-brand-900 text-white p-5 space-y-3">
        <div>
          <p class="text-sm text-brand-50">{{ t('loans.stillToPay') }}</p>
          <p class="text-3xl font-semibold tabular-nums" data-testid="loan-outstanding">{{ money(loan.outstanding_minor) }}</p>
        </div>
        <dl class="grid grid-cols-2 gap-3 text-sm border-t border-white/20 pt-3">
          <div>
            <dt class="text-brand-50">{{ t('loans.borrowed') }}</dt>
            <dd class="font-semibold tabular-nums">{{ money(loan.principal_minor) }}</dd>
          </div>
          <div>
            <dt class="text-brand-50">{{ t('loans.paidBack') }}</dt>
            <dd class="font-semibold tabular-nums">{{ money(loan.repaid_minor) }}</dd>
          </div>
        </dl>
      </div>

      <p class="text-slate-700">
        {{ t('loans.takenOn', { date: day(loan.taken_on) }) }}
        <span v-if="loan.note"> · {{ loan.note }}</span>
      </p>

      <RouterLink
        v-if="canRecord && loan.outstanding_minor > 0"
        :to="{ name: 'loan-repay', params: { loanId: loan.id } }"
        class="flex items-center justify-center min-h-12 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4"
      >
        {{ t('loans.payBack') }}
      </RouterLink>
      <AppAlert v-if="loan.outstanding_minor === 0" kind="success">{{ t('loans.paidOffLong') }}</AppAlert>

      <div class="space-y-2">
        <h2 class="text-base font-semibold text-slate-900">{{ t('loans.payments') }}</h2>
        <p v-if="loan.payments.length === 0" class="text-slate-600">{{ t('loans.noPayments') }}</p>
        <ul v-else class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
          <li v-for="payment in loan.payments" :key="payment.transaction_id">
            <RouterLink
              :to="{ name: 'transaction', params: { transactionId: payment.transaction_id } }"
              class="px-4 py-3 min-h-14 flex items-center justify-between gap-3"
            >
              <span>
                <span class="block text-slate-900">{{ day(payment.business_date) }}</span>
                <span v-if="payment.status === 'reversed'" class="block text-sm text-slate-600">{{ t('daybook.reversed') }}</span>
              </span>
              <span
                class="font-semibold tabular-nums text-slate-900"
                :class="payment.status === 'reversed' ? 'line-through decoration-slate-400' : ''"
                >{{ money(payment.principal_minor) }}</span
              >
            </RouterLink>
          </li>
        </ul>
      </div>

      <RouterLink
        :to="{ name: 'transaction', params: { transactionId: loan.transaction_id } }"
        class="inline-flex items-center min-h-12 text-sm font-medium text-brand-800 underline"
      >
        {{ t('loans.seeEntry') }}
      </RouterLink>
    </template>
  </section>
</template>
