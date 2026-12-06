<script setup lang="ts">
/**
 * A small pop-up on Home that offers to put Azaria on the home screen, for someone who has not
 * installed it. It covers nothing a person needs: it sits above the bottom bar, the page behind
 * stays usable, and "Later" puts it away for a week.
 *
 * - Where the browser offers an install (Chrome, Edge, Samsung Internet), one tap installs.
 * - On an iPhone, and on a phone browser that offers nothing, it says where to tap instead.
 * - On a computer whose browser offers nothing, it does not show: there is nothing to do there.
 */
import { computed, ref } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import { appInstalled, installPrompt, installSnoozed, isIosBrowser, promptInstall, snoozeInstall } from '@/lib/pwa/install'

const { t } = useI18n()
const route = useRoute()
const putAway = ref(installSnoozed())
const busy = ref(false)

/** A phone or tablet whose browser never offers an install by itself (Firefox, for one). */
function phoneWithoutOffer(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  return !('onbeforeinstallprompt' in window) && window.matchMedia('(pointer: coarse)').matches
}

const mode = computed<'offer' | 'ios' | 'browser' | null>(() => {
  if (appInstalled.value || putAway.value || route.name !== 'home') return null
  if (installPrompt.value) return 'offer'
  if (isIosBrowser()) return 'ios'
  return phoneWithoutOffer() ? 'browser' : null
})

function later() {
  snoozeInstall()
  putAway.value = true
}

async function install() {
  busy.value = true
  try {
    // Saying no to the phone's own question counts as "Later": do not ask again on the next screen.
    if ((await promptInstall()) !== 'accepted') later()
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <section
    v-if="mode"
    class="no-print fixed z-30 inset-x-3 bottom-[calc(6rem+env(safe-area-inset-bottom))] md:inset-x-auto md:right-6 md:bottom-6 md:w-96 rounded-2xl border border-slate-200 bg-white shadow-xl p-4 space-y-3"
    aria-labelledby="install-prompt-title"
    data-testid="install-prompt"
  >
    <div class="flex items-start gap-3">
      <img src="/icons/icon-192.png" alt="" class="size-11 shrink-0 rounded-xl" />
      <div class="min-w-0">
        <h2 id="install-prompt-title" class="font-semibold text-slate-900">{{ t('install.popupTitle') }}</h2>
        <p class="text-sm text-slate-700">
          {{ mode === 'ios' ? t('install.ios') : mode === 'browser' ? t('install.browser') : t('install.popupHint') }}
        </p>
      </div>
    </div>
    <div class="flex gap-2">
      <AppButton v-if="mode === 'offer'" class="flex-1" :loading="busy" data-testid="install-now" @click="install">
        {{ t('install.action') }}
      </AppButton>
      <AppButton :variant="mode === 'offer' ? 'ghost' : 'secondary'" :class="mode === 'offer' ? '' : 'flex-1'" data-testid="install-later" @click="later">
        {{ mode === 'offer' ? t('install.later') : t('install.gotIt') }}
      </AppButton>
    </div>
  </section>
</template>
