<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import {
  listIntegrations,
  setIntegration,
  type AdminIntegration,
} from '@/features/support/api'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'

/**
 * Third-party API integrations managed by superadmins (starting with Google Cloud Vision).
 * Only a superadmin reaches this panel; the database re-checks and keeps keys out of browser reads.
 */
const { t } = useI18n()

const DEFAULT_GOOGLE: AdminIntegration = {
  provider: 'google_vision',
  enabled: false,
  has_key: false,
  key_hint: null,
  updated_at: null,
}

const loaded = ref(false)
const google = ref<AdminIntegration>({ ...DEFAULT_GOOGLE })
const draftEnabled = ref(false)
const apiKeyInput = ref('')
const error = ref<string | null>(null)
const formError = ref<string | null>(null)
const notice = ref<string | null>(null)
const busy = ref(false)

const message = (e: unknown) =>
  e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')

async function load() {
  error.value = null
  try {
    const list = await listIntegrations()
    const row = list.find((item) => item.provider === 'google_vision') ?? { ...DEFAULT_GOOGLE }
    google.value = row
    draftEnabled.value = row.enabled
    loaded.value = true
  } catch (e) {
    error.value = message(e)
  }
}

async function onToggle(next: boolean) {
  formError.value = null
  error.value = null
  notice.value = null
  draftEnabled.value = next

  if (next && !google.value.has_key) {
    return
  }

  busy.value = true
  try {
    const saved = await setIntegration('google_vision', next, null, false)
    google.value = saved
    draftEnabled.value = saved.enabled
    notice.value = saved.enabled ? t('support.integrationEnabled') : t('support.integrationDisabled')
  } catch (e) {
    draftEnabled.value = google.value.enabled
    error.value = message(e)
  } finally {
    busy.value = false
  }
}

async function save() {
  formError.value = null
  error.value = null
  notice.value = null
  const cleanKey = apiKeyInput.value.trim()

  if (draftEnabled.value && !cleanKey && !google.value.has_key) {
    formError.value = t('support.integrationKeyRequired')
    return
  }

  busy.value = true
  try {
    const saved = await setIntegration('google_vision', draftEnabled.value, cleanKey || null, false)
    google.value = saved
    draftEnabled.value = saved.enabled
    apiKeyInput.value = ''
    notice.value = t('support.integrationSaved')
  } catch (e) {
    formError.value = message(e)
  } finally {
    busy.value = false
  }
}

async function clearKey() {
  formError.value = null
  error.value = null
  notice.value = null
  busy.value = true
  try {
    const cleared = await setIntegration('google_vision', false, null, true)
    google.value = cleared
    draftEnabled.value = false
    apiKeyInput.value = ''
    notice.value = t('support.integrationCleared')
  } catch (e) {
    error.value = message(e)
  } finally {
    busy.value = false
  }
}

onMounted(() => void load())
</script>

<template>
  <section class="space-y-4" aria-labelledby="integrations-title">
    <h2 id="integrations-title" class="sr-only">{{ t('support.integrations') }}</h2>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <p v-if="!loaded && !error" class="text-slate-600">{{ t('app.loading') }}</p>

    <div v-if="loaded" class="rounded-xl border border-slate-200 bg-white p-4 space-y-4">
      <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1 max-w-xl">
          <div class="flex items-center gap-2">
            <h3 class="text-lg font-semibold text-slate-900">{{ t('support.googleVisionTitle') }}</h3>
            <StatusPill :tone="google.enabled ? 'good' : 'quiet'">
              {{ google.enabled ? t('support.stats.on') : t('support.stats.off') }}
            </StatusPill>
          </div>
          <p class="text-sm text-slate-600">{{ t('support.googleVisionAbout') }}</p>
          <p v-if="google.has_key && google.key_hint" class="text-xs text-slate-500">
            {{ t('support.integrationKeyStored', { hint: google.key_hint }) }}
          </p>
        </div>

        <AppSwitch
          :model-value="draftEnabled"
          :label="t('support.googleVisionTitle')"
          :state-text="draftEnabled ? t('support.stats.on') : t('support.stats.off')"
          :disabled="busy"
          @toggle="onToggle"
        />
      </div>

      <form v-if="draftEnabled" class="border-t border-slate-100 pt-4 space-y-3" @submit.prevent="save">
        <AppAlert v-if="formError" kind="error">{{ formError }}</AppAlert>
        <AppInput
          v-model="apiKeyInput"
          type="password"
          autocomplete="off"
          :label="t('support.integrationKeyLabel')"
          :placeholder="google.has_key ? t('support.integrationKeyKeep') : 'AIza...'"
          :hint="t('support.integrationKeyHint')"
          :disabled="busy"
        />
        <div class="flex flex-wrap gap-2">
          <AppButton type="submit" :loading="busy" data-testid="integration-save">
            {{ t('app.save') }}
          </AppButton>
          <AppButton
            v-if="google.has_key"
            type="button"
            variant="secondary"
            :disabled="busy"
            data-testid="integration-clear"
            @click="clearKey"
          >
            {{ t('support.integrationClear') }}
          </AppButton>
        </div>
      </form>
    </div>
  </section>
</template>
