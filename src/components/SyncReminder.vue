<script setup lang="ts">
/**
 * One bar at the top of the app about the internet and about entries saved on this phone only.
 * It sends waiting entries by itself when the app opens, when the internet comes back and when
 * the person returns to the app, and asks them to press Send only if that did not work.
 */
import { computed, onMounted, watch } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { useDocumentVisibility, useOnline } from '@vueuse/core'
import { syncReminder } from '@/lib/offline/reminder'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import { useSyncStore } from '@/stores/sync'

const { t } = useI18n()
const online = useOnline()
const visibility = useDocumentVisibility()
const auth = useAuthStore()
const business = useBusinessStore()
const sync = useSyncStore()

const state = computed(() =>
  auth.isSignedIn
    ? syncReminder({ pending: sync.pending, needsAttention: sync.needsAttention, online: online.value, syncing: sync.syncing })
    : 'none',
)

async function check() {
  if (!auth.isSignedIn || !business.current) return
  try {
    await sync.refresh()
    if (online.value && sync.pending > sync.needsAttention) await sync.syncNow()
  } catch {
    // The bar keeps showing what is waiting; the person can press Send.
  }
}

async function send() {
  try {
    await sync.syncNow()
  } catch {
    // Still waiting; the bar stays.
  }
}

onMounted(check)
watch(online, (now) => now && check())
watch(visibility, (now) => now === 'visible' && check())
watch(() => [auth.isSignedIn, business.current?.id], check)
</script>

<template>
  <div
    v-if="state !== 'none'"
    role="status"
    data-testid="sync-reminder"
    class="no-print bg-amber-100 text-amber-900 text-sm px-4 py-2 flex flex-wrap items-center justify-center gap-x-3 gap-y-1 text-center"
  >
    <span v-if="state === 'offline'">{{ t('sync.remindOffline', { count: sync.pending }, sync.pending) }}</span>
    <span v-else-if="state === 'sending'">{{ t('sync.remindSending') }}</span>
    <template v-else-if="state === 'send'">
      <span>{{ t('sync.remindSend', { count: sync.pending }, sync.pending) }}</span>
      <button type="button" class="min-h-10 px-3 rounded-lg bg-amber-900 text-white font-semibold" @click="send">
        {{ t('sync.remindSendNow') }}
      </button>
    </template>
    <template v-else>
      <span>{{ t('sync.remindLook', { count: sync.pending }, sync.pending) }}</span>
      <RouterLink :to="{ name: 'sync' }" class="min-h-10 px-3 rounded-lg bg-amber-900 text-white font-semibold inline-flex items-center">
        {{ t('sync.remindSeeWhy') }}
      </RouterLink>
    </template>
  </div>
  <div v-else-if="!online" role="status" class="no-print bg-amber-100 text-amber-900 text-sm px-4 py-2 text-center">
    {{ t('app.offline') }}
  </div>
</template>
