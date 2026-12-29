<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import SettingsRow from '@/components/ui/SettingsRow.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import { useEasyMode } from '@/features/easy/easyMode'
import { usePlus } from '@/features/easy/plus'
import { useFeatures } from '@/features/tools/features'
import { canReadAdminGuide } from '@/features/guide/access'
import { exportBusiness } from '@/features/settings/api'
import { LOCALE_NAMES, type Locale } from '@/i18n'
import { RpcError } from '@/lib/supabase/rpc'
import { useAuthStore } from '@/stores/auth'
import { useBillingStore } from '@/stores/billing'
import { useBusinessStore } from '@/stores/business'
import { useSyncStore } from '@/stores/sync'
import { dateLocale } from '@/utils/dates'
import { installMode, promptInstall } from '@/lib/pwa/install'

const { t, locale } = useI18n()
const router = useRouter()
const auth = useAuthStore()
const business = useBusinessStore()
const billing = useBillingStore()
const sync = useSyncStore()
const easy = useEasyMode()
const { plusOffered } = usePlus()
/** What Plus does, in short lines, for a shop that does not have it and cannot buy it yet. */
const PLUS_CAN = ['collect', 'links', 'easy', 'listen', 'day', 'stock', 'lender', 'tax', 'paper', 'footer'] as const
const features = useFeatures()
onMounted(() => void features.ensure())
const error = ref<string | null>(null)
const loading = ref(false)

const isOwner = computed(() => business.current?.role === 'owner')
const showAdminGuide = computed(() => canReadAdminGuide(business.current?.role, business.platformAdmin))

/** What the Plus row says on the right. Empty until the database has answered. */
const plusState = computed(() => {
  const s = billing.businessId === business.current?.id ? billing.status : null
  if (!s) return ''
  if (s.plus_set) return t(s.plus_set === 'on' ? 'settings.plusByTeamOn' : 'settings.plusByTeamOff')
  if (!s.payments_on) return t('settings.plusFree')
  if (s.has_plus && s.plus_until) {
    const date = new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'long' }).format(new Date(s.plus_until))
    return t('settings.plusUntil', { date })
  }
  return s.trial_available && s.can_pay ? t('settings.plusTry') : t('settings.plusOff')
})

/** How this phone can install Azaria; null when it is installed already or cannot be. */
const install = computed(() => installMode())
const installing = ref(false)
async function installNow() {
  installing.value = true
  try {
    await promptInstall()
  } finally {
    installing.value = false
  }
}

const waiting = computed(() => (sync.pending > 0 ? t('sync.pending', { count: sync.pending }) : t('settings.savedNone')))

onMounted(async () => {
  const id = business.current?.id
  if (!id) return
  // Both are extras on this page: if either fails the rows still work, with no value on the right.
  void sync.refresh().catch(() => undefined)
  void billing.load(id).catch(() => undefined)
})

async function download() {
  const id = business.current?.id
  if (!id) return
  error.value = null
  loading.value = true
  try {
    const data = await exportBusiness(id)
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const link = document.createElement('a')
    link.href = url
    link.download = 'azaria-business.json'
    link.click()
    URL.revokeObjectURL(url)
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    loading.value = false
  }
}

async function signOut() {
  const left = await sync.sendBeforeLeaving(navigator.onLine)
  if (left > 0 && !window.confirm(t('sync.signOutWarn', { count: left }, left))) return
  await auth.signOut()
  await router.replace({ name: 'welcome' })
}

const group = 'divide-y divide-slate-200 bg-white rounded-xl border border-slate-200 overflow-hidden'
const heading = 'text-sm font-semibold text-slate-600 px-1 pb-2'
useFeatureUsage('settings')
</script>

<template>
  <PageHeader :title="t('settings.title')" />
  <div class="p-4 md:p-6 space-y-6 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <section data-testid="group-shop">
      <h2 :class="heading">{{ t('settings.groups.shop') }}</h2>
      <div :class="group">
        <SettingsRow icon="home" :title="t('settings.shopDetails')" :hint="t('settings.shopDetailsHint')" :to="{ name: 'business-settings' }" />
        <SettingsRow icon="payment" :title="t('nav.accounts')" :hint="t('settings.accountsHint')" :to="{ name: 'accounts' }" />
        <SettingsRow v-if="isOwner" icon="check" :title="t('closeBooks.title')" :hint="t('closeBooks.settingsHint')" :to="{ name: 'close-books' }" data-testid="settings-close-books" />
      </div>
    </section>

    <!-- The free plan while payments are off has nothing to buy: who to ask, and what Plus does. -->
    <section v-if="!plusOffered" data-testid="group-plus-ask">
      <h2 :class="heading">{{ t('settings.groups.plus') }}</h2>
      <div class="bg-white rounded-xl border border-slate-200 px-4 py-4 space-y-3">
        <p class="font-medium text-slate-900">{{ t('settings.plusAsk') }}</p>
        <ul class="space-y-2 text-sm text-slate-700">
          <li v-for="key in PLUS_CAN" :key="key" class="flex gap-2">
            <svg class="size-4 mt-0.5 shrink-0 text-brand-700" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="20 6 9 17 4 12" /></svg>
            <span>{{ t(`settings.plusCan.${key}`) }}</span>
          </li>
        </ul>
      </div>
    </section>
    <section v-else data-testid="group-plus">
      <h2 :class="heading">{{ t('settings.groups.plus') }}</h2>
      <div :class="group">
        <SettingsRow icon="flag" :title="t('settings.plus')" :value="plusState" :to="{ name: 'plus' }" />
        <SettingsRow v-if="features.features.value.length > 0" icon="flag" :title="t('tools.title')" :hint="t('tools.settingsHint')" :to="{ name: 'tools' }" data-testid="settings-tools" />
        <!-- Reading aloud is an aid of Azaria Plus, so its switch sits with Plus. Kept per person on the phone. -->
        <div class="px-4 py-3 flex items-center justify-between gap-3" data-testid="listen-row">
          <span class="min-w-0">
            <span class="block font-medium text-slate-900">{{ t('listen.title') }}</span>
            <span class="block text-sm text-slate-600">{{ easy.hasPlus.value ? t('listen.hint') : t('easy.needsPlus') }}</span>
          </span>
          <AppSwitch
            :model-value="easy.listening.value"
            :label="t('listen.title')"
            :state-text="easy.listening.value ? t('payMethods.on') : t('payMethods.off')"
            :disabled="!easy.hasPlus.value"
            @toggle="easy.setListening($event)"
          />
        </div>
      </div>
    </section>

    <section data-testid="group-phone">
      <h2 :class="heading">{{ t('settings.groups.phone') }}</h2>
      <div :class="group">
        <SettingsRow icon="book" :title="t('settings.language')" :value="LOCALE_NAMES[locale as Locale]" :to="{ name: 'profile' }" />
        <SettingsRow icon="transfer" :title="t('settings.saved')" :hint="waiting" :to="{ name: 'sync' }" />
        <!-- Install: one tap where the browser offers it, otherwise the steps to follow. Gone once installed. -->
        <SettingsRow
          v-if="install === 'offer'"
          icon="phone"
          :title="t('install.settingsTitle')"
          :hint="t('install.settingsHint')"
          :busy="installing"
          data-testid="settings-install"
          @press="installNow"
        />
        <div v-else-if="install" class="px-4 py-3 min-h-14" data-testid="settings-install">
          <span class="block font-medium text-slate-900">{{ t('install.settingsTitle') }}</span>
          <span class="block text-sm text-slate-600">{{ install === 'ios' ? t('install.ios') : t('install.browser') }}</span>
        </div>
        <!-- Easy mode is an aid of Azaria Plus, chosen by each person on their own phone. -->
        <div v-if="plusOffered" class="px-4 py-3 flex items-center justify-between gap-3" data-testid="easy-row">
          <span class="min-w-0">
            <span class="block font-medium text-slate-900">{{ t('easy.title') }}</span>
            <span class="block text-sm text-slate-600">{{ easy.hasPlus.value ? t('easy.hint') : t('easy.needsPlus') }}</span>
          </span>
          <AppSwitch
            :model-value="easy.active.value"
            :label="t('easy.title')"
            :state-text="easy.active.value ? t('payMethods.on') : t('payMethods.off')"
            :disabled="!easy.hasPlus.value"
            @toggle="easy.setOn($event)"
          />
        </div>
      </div>
    </section>

    <section data-testid="group-you">
      <h2 :class="heading">{{ t('settings.groups.you') }}</h2>
      <div :class="group">
        <SettingsRow icon="owner" :title="t('nav.profile')" :hint="auth.user?.email ?? ''" :to="{ name: 'profile' }" />
        <SettingsRow icon="logout" tone="danger" :title="t('nav.signOut')" @press="signOut" />
      </div>
    </section>

    <section data-testid="group-help">
      <h2 :class="heading">{{ t('settings.groups.help') }}</h2>
      <div :class="group">
        <SettingsRow icon="book" :title="t('guide.user')" :hint="t('guide.userHint')" :to="{ name: 'guide', params: { which: 'user' } }" />
        <SettingsRow v-if="showAdminGuide" icon="book" :title="t('guide.admin')" :hint="t('guide.adminHint')" :to="{ name: 'guide', params: { which: 'admin' } }" />
        <SettingsRow icon="speaker" :title="t('tour.title')" :hint="t('tour.hint')" :to="{ name: 'tour' }" />
        <SettingsRow icon="flag" :title="t('nav.help')" :to="{ name: 'help' }" />
        <SettingsRow icon="paper" :title="t('about.title')" :hint="t('about.hint')" :to="{ name: 'about' }" />
      </div>
    </section>

    <section v-if="isOwner" data-testid="group-records">
      <h2 :class="heading">{{ t('settings.groups.records') }}</h2>
      <div :class="group">
        <SettingsRow icon="paper" :title="t('settings.export')" :hint="t('settings.exportHint')" :busy="loading" @press="download" />
      </div>
    </section>
  </div>
</template>
