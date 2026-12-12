<script setup lang="ts">
/**
 * Optional photo on a sale or expense form when the `paper` early feature is on.
 * Needs a connection (same honesty as collections). Emits the shrunk blob for the parent to upload after save.
 */
import { onBeforeUnmount, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { browserIsOffline } from '@/lib/offline/save'
import { shrinkPaper, type ShrunkPaper } from '@/features/tools/paperImage'

const model = defineModel<ShrunkPaper | null>({ default: null })
const { t } = useI18n()
const error = ref<string | null>(null)
const fileInput = ref<HTMLInputElement | null>(null)

onBeforeUnmount(() => {
  if (model.value?.objectUrl) URL.revokeObjectURL(model.value.objectUrl)
})

function openPicker() {
  fileInput.value?.click()
}

async function onFile(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file) return
  error.value = null
  if (browserIsOffline()) {
    error.value = t('tools.paper.needConnection')
    return
  }
  const next = await shrinkPaper(file)
  if (!next) {
    error.value = t('tools.paper.badImage')
    return
  }
  if (model.value?.objectUrl) URL.revokeObjectURL(model.value.objectUrl)
  model.value = next
}

function clear() {
  if (model.value?.objectUrl) URL.revokeObjectURL(model.value.objectUrl)
  model.value = null
}
</script>

<template>
  <div class="space-y-2" data-testid="paper-attach">
    <input
      ref="fileInput"
      type="file"
      accept="image/jpeg,image/png"
      capture="environment"
      class="sr-only"
      data-testid="paper-attach-file"
      :aria-label="t('tools.paper.attachPhoto')"
      tabindex="-1"
      @change="onFile"
    />
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <img
      v-if="model"
      :src="model.objectUrl"
      alt=""
      class="w-full max-h-40 object-contain rounded-xl border border-slate-200 bg-white"
    />
    <div class="flex flex-wrap gap-2">
      <AppButton type="button" variant="secondary" @click="openPicker">
        {{ model ? t('tools.paper.changePhoto') : t('tools.paper.attachPhoto') }}
      </AppButton>
      <AppButton v-if="model" type="button" variant="ghost" @click="clear">{{ t('tools.paper.removePhoto') }}</AppButton>
    </div>
    <p class="text-sm text-slate-600">{{ t('tools.paper.attachHint') }}</p>
  </div>
</template>
