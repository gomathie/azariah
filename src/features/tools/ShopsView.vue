<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { myShopsSummary, type ShopSummary } from '@/features/tools/api'
import { useBusinessStore } from '@/stores/business'
import { errorKey } from '@/utils/errorMessage'
import { formatMoney } from '@/utils/money'

/**
 * Every shop this person owns or manages, side by side. Each shop keeps its own books and its own currency,
 * so the figures are shown per shop and never added together.
 */
const { t, locale } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const shops = ref<ShopSummary[] | null>(null)
const error = ref<string | null>(null)

onMounted(async () => {
  try {
    shops.value = await myShopsSummary()
  } catch (e) {
    error.value = t(errorKey(e))
  }
})

const money = (minor: number, currency: string) => formatMoney(BigInt(minor), currency, locale.value)

async function open(id: string) {
  business.select(id)
  await router.push({ name: 'home' })
}
</script>

<template>
  <PageHeader :title="t('tools.names.branches')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p v-if="!shops && !error" class="text-slate-600">{{ t('app.loading') }}</p>

    <ul v-if="shops" class="space-y-3">
      <li v-for="shop in shops" :key="shop.id" class="rounded-xl border bg-white p-4 space-y-3" :class="shop.id === business.current?.id ? 'border-brand-600' : 'border-slate-200'" data-testid="shop-card">
        <div class="flex items-center justify-between gap-3">
          <p class="font-semibold text-slate-900 text-lg break-words min-w-0">{{ shop.name }}</p>
          <span v-if="shop.id === business.current?.id" class="shrink-0 text-xs font-medium rounded-full bg-brand-50 text-brand-900 px-2 py-1">{{ t('tools.shops.open') }}</span>
        </div>
        <dl class="grid grid-cols-2 gap-3 text-sm">
          <div>
            <dt class="text-slate-600">{{ t('tools.shops.today') }}</dt>
            <dd class="font-semibold tabular-nums text-slate-900">{{ money(shop.sales_today_minor, shop.currency_code) }}</dd>
          </div>
          <div>
            <dt class="text-slate-600">{{ t('tools.shops.week') }}</dt>
            <dd class="font-semibold tabular-nums text-slate-900">{{ money(shop.sales_week_minor, shop.currency_code) }}</dd>
          </div>
          <div>
            <dt class="text-slate-600">{{ t('tools.shops.money') }}</dt>
            <dd class="font-semibold tabular-nums text-slate-900">{{ money(shop.money_available_minor, shop.currency_code) }}</dd>
          </div>
          <div>
            <dt class="text-slate-600">{{ t('tools.shops.owed') }}</dt>
            <dd class="font-semibold tabular-nums text-slate-900">{{ money(shop.customers_owe_minor, shop.currency_code) }}</dd>
          </div>
        </dl>
        <AppButton v-if="shop.id !== business.current?.id" variant="secondary" block @click="open(shop.id)">{{ t('tools.shops.go') }}</AppButton>
      </li>
    </ul>

    <RouterLink :to="{ name: 'onboarding' }" class="flex items-center justify-center min-h-12 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4" data-testid="shop-add">
      {{ t('tools.shops.add') }}
    </RouterLink>
    <p class="text-sm text-slate-600">{{ t('tools.shops.note') }}</p>
  </section>
</template>
