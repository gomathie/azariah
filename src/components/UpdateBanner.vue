<script setup lang="ts">
/** "A new version of Azaria is ready" with Update and Later. Shown only when one has downloaded. */
import { useI18n } from 'vue-i18n'
import { updateLater, updateNow, updateReady } from '@/lib/pwa/update'

const { t } = useI18n()
</script>

<template>
  <div
    v-if="updateReady"
    role="status"
    class="no-print bg-brand-800 text-white text-sm px-4 py-2 flex flex-wrap items-center justify-center gap-x-3 gap-y-1"
  >
    <span>{{ t('app.updateReady') }}</span>
    <span class="flex gap-2">
      <button type="button" class="min-h-10 px-3 rounded-lg bg-white text-brand-800 font-semibold" @click="updateNow">
        {{ t('app.updateNow') }}
      </button>
      <button type="button" class="min-h-10 px-3 rounded-lg underline" @click="updateLater">
        {{ t('app.updateLater') }}
      </button>
    </span>
  </div>
</template>
