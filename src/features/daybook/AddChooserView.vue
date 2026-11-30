<script setup lang="ts">
import { computed } from 'vue'
import { RouterLink, type RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import { useBusinessStore } from '@/stores/business'

const { t } = useI18n()
const business = useBusinessStore()

interface Choice {
  to: RouteLocationRaw
  label: string
  hint: string
}

const role = computed(() => business.current?.role ?? 'viewer')

// The two things a trader does all day, as two big buttons.
const main = computed(() => [
  { to: { name: 'add-sale' }, label: t('add.moneyIn'), hint: t('add.moneyInHint'), tone: 'in' as const },
  { to: { name: 'add-expense' }, label: t('add.moneyOut'), hint: t('add.moneyOutHint'), tone: 'out' as const },
])
// Everything else, in one short list below.
const other = computed<Choice[]>(() => [
  { to: { name: 'customers', query: { pay: '1' } }, label: t('collection.record'), hint: t('add.paymentHint') },
  { to: { name: 'transfer' }, label: t('transfer.title'), hint: t('add.transferHint') },
  // The database lets only an owner or manager record owner money, so staff are not offered it.
  ...(role.value === 'owner' || role.value === 'manager'
    ? [{ to: { name: 'owner-money' }, label: t('owner.title'), hint: t('add.ownerHint') }]
    : []),
  { to: { name: 'add-invoice' }, label: t('documents.invoice'), hint: t('add.invoiceHint') },
  { to: { name: 'add-receipt' }, label: t('documents.receipt'), hint: t('add.receiptHint') },
])
</script>

<template>
  <PageHeader :title="t('nav.add')" />
  <section class="p-4 md:p-6 space-y-6 max-w-4xl mx-auto">
    <div class="grid grid-cols-2 gap-3">
      <RouterLink
        v-for="item in main"
        :key="item.label"
        :to="item.to"
        class="rounded-2xl px-4 py-5 min-h-32 flex flex-col justify-between text-white shadow-sm"
        :class="item.tone === 'in' ? 'bg-emerald-700 hover:bg-emerald-800' : 'bg-rose-700 hover:bg-rose-800'"
      >
        <span class="text-3xl font-bold leading-none" aria-hidden="true">{{ item.tone === 'in' ? '+' : '−' }}</span>
        <span>
          <span class="block text-lg font-bold">{{ item.label }}</span>
          <span class="block text-sm text-white/85">{{ item.hint }}</span>
        </span>
      </RouterLink>
    </div>
    <div class="space-y-2">
      <h2 class="text-sm font-semibold text-slate-600 px-1">{{ t('add.other') }}</h2>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li v-for="item in other" :key="item.label">
          <RouterLink :to="item.to" class="block px-4 py-3 min-h-14 hover:bg-slate-50">
            <span class="block font-semibold text-slate-900">{{ item.label }}</span>
            <span class="block text-sm text-slate-600">{{ item.hint }}</span>
          </RouterLink>
        </li>
      </ul>
    </div>
  </section>
</template>
