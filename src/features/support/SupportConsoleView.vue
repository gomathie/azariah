<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { RouterLink, useRoute, type RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import AccountManagersPanel from '@/features/support/AccountManagersPanel.vue'
import AccountsPanel from '@/features/support/AccountsPanel.vue'
import AdminsPanel from '@/features/support/AdminsPanel.vue'
import DiscountCodesPanel from '@/features/support/DiscountCodesPanel.vue'
import DashboardPanel from '@/features/support/DashboardPanel.vue'
import IntegrationsPanel from '@/features/support/IntegrationsPanel.vue'
import PaymentsPanel from '@/features/support/PaymentsPanel.vue'
import ShopsPanel from '@/features/support/ShopsPanel.vue'
import { useBusinessStore } from '@/stores/business'

/**
 * The admin console: an overview, then one section each for shops, accounts, discount codes,
 * payments, account managers, the team and integrations. Sections follow the admin's rights; the database refuses anything a
 * hidden section would have done. An admin who is also an account manager gets the shops tagged to them and
 * nothing that covers the whole platform.
 */
type Section = 'overview' | 'shops' | 'accounts' | 'discounts' | 'payments' | 'managers' | 'admins' | 'integrations'
const ICONS = {
  overview: 'home',
  shops: 'book',
  accounts: 'people',
  discounts: 'sale',
  payments: 'payment',
  managers: 'people',
  admins: 'owner',
  integrations: 'settings',
} as const satisfies Record<Section, string>

const { t } = useI18n()
const route = useRoute()
const business = useBusinessStore()

const sections = computed<Section[]>(() => [
  ...(business.ownShopsOnly ? ([] as const) : (['overview'] as const)),
  'shops',
  ...(business.ownShopsOnly ? ([] as const) : (['accounts'] as const)),
  ...(business.can('billing') ? (['discounts', 'payments'] as const) : []),
  ...(business.superAdmin ? (['managers', 'admins', 'integrations'] as const) : []),
])

/** The open section lives in the address, so Back and reload keep the admin where they were. */
const section = computed<Section>(() => {
  const wanted = route.query.section
  return typeof wanted === 'string' && (sections.value as string[]).includes(wanted) ? (wanted as Section) : (sections.value[0] ?? 'shops')
})

/** Sections are places, not tabs: each is a link with its own address. */
const link = (next: Section): RouteLocationRaw => ({
  name: 'support-console',
  query: next === sections.value[0] ? {} : { section: next },
})

const mobileNav = ref<HTMLElement | null>(null)
watch(
  section,
  async () => {
    await nextTick()
    const active = mobileNav.value?.querySelector<HTMLElement>('[aria-current="page"]')
    active?.scrollIntoView?.({ behavior: 'smooth', block: 'nearest', inline: 'nearest' })
  },
  { immediate: true },
)
</script>

<template>
  <div class="min-h-dvh bg-slate-50 md:flex">
    <!-- Computer: navigation at the side -->
    <aside class="no-print hidden md:flex w-60 shrink-0 flex-col gap-1 bg-brand-900 text-white p-4 sticky top-0 h-dvh">
      <div class="flex items-center gap-3 px-2 pb-4">
        <BrandMark class="size-9 shrink-0" />
        <span class="font-semibold leading-tight">{{ t('support.console') }}</span>
      </div>
      <nav class="flex flex-col gap-1" :aria-label="t('support.console')">
        <RouterLink
          v-for="name in sections"
          :key="name"
          :to="link(name)"
          :aria-current="section === name ? 'page' : undefined"
          class="flex items-center gap-3 rounded-xl px-3 min-h-11 text-left"
          :class="section === name ? 'bg-white text-brand-900 font-semibold' : 'text-brand-50 hover:bg-brand-800'"
        >
          <AppIcon :name="ICONS[name]" class="size-5 shrink-0" />{{ t(`support.${name}`) }}
        </RouterLink>
      </nav>
      <div class="mt-auto flex flex-col gap-1 text-sm">
        <RouterLink
          :to="{ name: 'guide', params: { which: 'admin' } }"
          class="rounded-xl px-3 min-h-11 flex items-center text-brand-50 hover:bg-brand-800"
          >{{ t('guide.admin') }}</RouterLink
        >
        <RouterLink
          v-if="business.businesses.length"
          :to="{ name: 'home' }"
          class="rounded-xl px-3 min-h-11 flex items-center text-brand-50 hover:bg-brand-800"
          >{{ t('support.myShop') }}</RouterLink
        >
      </div>
    </aside>

    <div class="flex-1 min-w-0">
      <PageHeader :title="t('support.console')" wide />

      <!-- Phone: the same navigation as a row that scrolls sideways inside itself -->
      <nav
        ref="mobileNav"
        class="no-print no-scrollbar md:hidden sticky top-[61px] z-10 bg-white border-b border-slate-200 overflow-x-auto scroll-px-4"
        :aria-label="t('support.console')"
      >
        <div class="flex gap-2 px-4 py-2 w-max">
          <RouterLink
            v-for="name in sections"
            :key="name"
            :to="link(name)"
            :aria-current="section === name ? 'page' : undefined"
            class="flex items-center gap-2 rounded-full border px-4 min-h-11 whitespace-nowrap font-medium"
            :class="
              section === name ? 'bg-brand-700 text-white border-brand-700' : 'bg-white text-slate-700 border-slate-200'
            "
          >
            <AppIcon :name="ICONS[name]" class="size-4 shrink-0" />{{ t(`support.${name}`) }}
          </RouterLink>
        </div>
      </nav>

      <main class="p-4 md:p-6 max-w-6xl mx-auto space-y-4">
        <header class="space-y-1">
          <p class="text-2xl font-semibold text-slate-900">{{ t(`support.${section}`) }}</p>
          <p class="text-slate-600">{{ t(`support.about.${section}`) }}</p>
          <p v-if="business.ownShopsOnly" class="text-slate-600" data-testid="own-shops-only">{{ t('support.ownShopsOnly') }}</p>
        </header>

        <DashboardPanel v-if="section === 'overview'" />
        <ShopsPanel v-else-if="section === 'shops'" />
        <AccountsPanel v-else-if="section === 'accounts'" />
        <DiscountCodesPanel v-else-if="section === 'discounts'" />
        <PaymentsPanel v-else-if="section === 'payments'" />
        <AccountManagersPanel v-else-if="section === 'managers'" />
        <AdminsPanel v-else-if="section === 'admins'" />
        <IntegrationsPanel v-else-if="section === 'integrations'" />

        <p class="md:hidden text-sm pt-2">
          <RouterLink :to="{ name: 'guide', params: { which: 'admin' } }" class="underline font-semibold text-brand-800">{{
            t('guide.admin')
          }}</RouterLink>
        </p>
      </main>
    </div>
  </div>
</template>
