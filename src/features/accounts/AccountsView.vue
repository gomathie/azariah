<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { listAccountBalances, type AccountBalance } from '@/features/accounts/api'
import { useBusinessStore } from '@/stores/business'
import { formatMoney } from '@/utils/money'

const { t, locale } = useI18n()
const business = useBusinessStore()
const route = useRoute()
const canOwnerMoney = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')
const rows = ref<AccountBalance[]>([])
const error = ref<string | null>(null)
const currency = computed(() => business.current?.currency_code ?? 'GHS')

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    error.value = null
    try {
      rows.value = await listAccountBalances(id)
    } catch {
      error.value = t('errors.generic')
    }
  },
  { immediate: true },
)
useFeatureUsage('accounts')
</script>

<template>
  <PageHeader :title="t('accounts.title')" back />
  <section class="p-4 space-y-3 max-w-lg">
    <div class="flex flex-col md:flex-row gap-3">
    <RouterLink
      :to="{ name: 'transfer' }"
      class="btn btn-primary w-full md:w-auto"
      >{{ t('accounts.transfer') }}</RouterLink
    >
    <RouterLink
      v-if="canOwnerMoney"
      :to="{ name: 'owner-money' }"
      class="btn btn-secondary w-full md:w-auto"
      >{{ t('owner.title') }}</RouterLink
    >
    </div>
    <AppAlert v-if="route.query.saved === 'owner'" kind="success">{{ t('owner.saved') }}</AppAlert>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <li v-for="row in rows" :key="row.id">
        <RouterLink
          :to="{ name: 'account-statement', params: { accountId: row.id } }"
          class="px-4 py-3 min-h-14 flex items-center justify-between"
        >
          <span class="font-medium">{{ row.name }}</span>
          <span>{{ formatMoney(BigInt(row.balance_minor), currency, locale) }}</span>
        </RouterLink>
      </li>
    </ul>
  </section>
</template>
