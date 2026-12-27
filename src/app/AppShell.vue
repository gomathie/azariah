<script setup lang="ts">
import { ref } from 'vue'
import { RouterLink, RouterView, useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import EmailConfirmReminder from '@/features/auth/EmailConfirmReminder.vue'
import InstallPrompt from '@/components/ui/InstallPrompt.vue'
import AddSheet from '@/features/daybook/AddSheet.vue'
import { useBusinessStore } from '@/stores/business'

const { t } = useI18n()
const business = useBusinessStore()
const router = useRouter()
const route = useRoute()

// A menu item stays marked on the screens under it (an entry under Daybook, a customer under Customers).
// RouterLink's own active class cannot do this: the screens are siblings, and Home's empty path would match them all.
function isOn(name: string): boolean {
  if (name === 'home') return route.name === 'home'
  return route.path === `/${name}` || route.path.startsWith(`/${name}/`)
}
const addSheet = ref<InstanceType<typeof AddSheet> | null>(null)

async function leaveSupport() {
  business.closeSupport()
  await router.push({ name: 'support-console' })
}

const tabs = [
  { name: 'home', labelKey: 'nav.home', icon: 'home', primary: false },
  { name: 'daybook', labelKey: 'nav.daybook', icon: 'book', primary: false },
  { name: 'add', labelKey: 'nav.add', icon: 'plus', primary: true },
  { name: 'customers', labelKey: 'nav.customers', icon: 'people', primary: false },
  { name: 'reports', labelKey: 'nav.reports', icon: 'report', primary: false },
] as const

// The phone's bar keeps its five primary destinations; Menu holds Games and other secondary pages.
const phoneTabs = [
  { name: 'home', labelKey: 'nav.home', icon: 'home', primary: false },
  { name: 'daybook', labelKey: 'nav.daybook', icon: 'book', primary: false },
  { name: 'add', labelKey: 'nav.add', icon: 'plus', primary: true },
  { name: 'reports', labelKey: 'nav.reports', icon: 'report', primary: false },
  { name: 'menu', labelKey: 'nav.menu', icon: 'menu', primary: false },
] as const

/** Screens reached from a phone tab keep that tab marked: customers from the Daybook, the rest from Menu. */
const UNDER: Record<string, string[]> = {
  daybook: ['customers'],
  menu: ['accounts', 'loans', 'tools', 'settings', 'profile', 'help', 'sync', 'games'],
}
function phoneIsOn(name: string): boolean {
  return isOn(name) || (UNDER[name] ?? []).some(isOn)
}
</script>

<template>
  <div class="min-h-dvh flex flex-col md:flex-row">
    <!-- Desktop side navigation -->
    <nav
      class="no-print hidden md:flex md:flex-col w-60 shrink-0 border-r border-slate-200 bg-white p-4 gap-1"
      :aria-label="t('nav.more')"
    >
      <div class="px-2 pb-4 flex items-center gap-3">
        <BrandMark class="size-10 shrink-0" />
        <div class="min-w-0">
          <div class="text-xl font-bold text-brand-800 leading-tight">Azaria</div>
          <div class="text-sm text-slate-600 truncate">{{ business.current?.name }}</div>
        </div>
      </div>
      <RouterLink
        v-for="tab in tabs"
        :key="tab.name"
        :to="{ name: tab.name }"
        class="rounded-xl px-3 py-2 min-h-11 flex items-center gap-2 hover:bg-slate-100"
        :class="isOn(tab.name) ? 'bg-brand-50 text-brand-800 font-semibold' : 'text-slate-700'"
        active-class=""
        exact-active-class=""
      >
        <AppIcon :name="tab.icon" class="size-5 shrink-0" />{{ t(tab.labelKey) }}
      </RouterLink>
      <RouterLink
        :to="{ name: 'menu' }"
        class="rounded-xl px-3 py-2 min-h-11 flex items-center gap-2 hover:bg-slate-100"
        :class="isOn('menu') || isOn('games') ? 'bg-brand-50 text-brand-800 font-semibold' : 'text-slate-700'"
        active-class=""
        exact-active-class=""
      >
        <AppIcon name="menu" class="size-5 shrink-0" />{{ t('nav.menu') }}
      </RouterLink>
      <RouterLink
        :to="{ name: 'settings' }"
        class="rounded-xl px-3 py-2 min-h-11 flex items-center gap-2 hover:bg-slate-100 mt-auto"
        :class="isOn('settings') ? 'bg-brand-50 text-brand-800 font-semibold' : 'text-slate-700'"
        active-class=""
        exact-active-class=""
      >
        <AppIcon name="settings" class="size-5 shrink-0" />{{ t('nav.settings') }}
      </RouterLink>
    </nav>

    <main class="app-main flex-1 pb-20 md:pb-0 min-w-0">
      <div
        v-if="business.supportBusiness"
        role="status"
        class="no-print bg-amber-100 text-amber-900 px-4 py-2 flex items-center justify-between gap-3 text-sm"
      >
        <span>{{
          t(business.supportBusiness.role === 'owner' ? 'support.editing' : 'support.viewing', {
            name: business.supportBusiness.name,
          })
        }}</span>
        <button type="button" class="underline font-semibold min-h-10 shrink-0" @click="leaveSupport">
          {{ t('support.leave') }}
        </button>
      </div>
      <RouterView />
    </main>

    <!-- Not while an admin has someone's shop open: the reminder is about the admin's own account. -->
    <EmailConfirmReminder v-if="!business.supportBusiness" />

    <!-- Offers to put Azaria on the home screen, on Home, to someone who has not installed it. -->
    <InstallPrompt v-if="!business.supportBusiness" />

    <!-- On a phone, + opens a panel from the bottom instead of a page at the top of the screen. -->
    <AddSheet ref="addSheet" />

    <!-- Mobile bottom navigation: Home · Daybook · Add · Reports · Menu -->
    <nav
      class="no-print md:hidden fixed bottom-0 inset-x-0 bg-white border-t border-slate-200 shadow-[0_-6px_20px_rgba(15,23,42,0.06)] grid grid-cols-5 pb-[env(safe-area-inset-bottom)]"
      :class="addSheet?.isOpen ? 'z-50' : ''"
      :aria-label="t('nav.more')"
    >
      <template v-for="tab in phoneTabs" :key="tab.name">
        <button
          v-if="tab.primary"
          type="button"
          class="flex flex-col items-center justify-center min-h-16 text-xs text-slate-600"
          :class="addSheet?.isOpen ? 'text-brand-800 font-semibold' : ''"
          :aria-expanded="addSheet?.isOpen ?? false"
          aria-haspopup="dialog"
          @click="addSheet?.toggle()"
        >
          <span
            class="mb-1 flex items-center justify-center bg-gradient-to-br from-brand-600 to-brand-800 text-white rounded-full size-14 -mt-8 shadow-lg shadow-brand-900/30 ring-4 ring-white motion-safe:transition-transform active:scale-95"
          >
            <AppIcon
              name="plus"
              class="size-7 motion-safe:transition-transform"
              :class="addSheet?.isOpen ? 'rotate-45' : ''"
            />
          </span>
          {{ addSheet?.isOpen ? t('app.close') : t(tab.labelKey) }}
        </button>
        <RouterLink
          v-else
          :to="{ name: tab.name }"
          class="flex flex-col items-center justify-center min-h-16 text-xs"
          :class="phoneIsOn(tab.name) ? 'is-active text-brand-800 font-semibold' : 'text-slate-600'"
          active-class=""
          exact-active-class=""
        >
          <!-- The open tab sits on a soft pill, so it is found without reading the words. -->
          <span class="mb-0.5 flex items-center justify-center rounded-full px-4 py-1 [.is-active_&]:bg-brand-100">
            <AppIcon :name="tab.icon" class="size-6" />
          </span>
          {{ t(tab.labelKey) }}
        </RouterLink>
      </template>
    </nav>
  </div>
</template>
