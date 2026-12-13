<script setup lang="ts">
/** The person, not the shop: their name, email, password and language. */
import { errorKey } from '@/utils/errorMessage'
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import { getMyName, setMyName } from '@/features/settings/api'
import { passwordProblem } from '@/features/settings/password'
import { LOCALE_NAMES, persistLocale, SUPPORTED_LOCALES, type Locale } from '@/i18n'
import { useAuthStore } from '@/stores/auth'
import { useSyncStore } from '@/stores/sync'

const { t, locale } = useI18n()
const auth = useAuthStore()
const router = useRouter()

const languageOptions = SUPPORTED_LOCALES.map((code) => ({ value: code, label: LOCALE_NAMES[code] }))

function setLanguage(value: string) {
  const next = value as Locale
  locale.value = next
  persistLocale(next)
}

const offlineOr = (key: string) => (navigator.onLine ? t(key) : t('errors.network'))

// Name
const name = ref('')
const nameLoaded = ref(false)
const nameSaving = ref(false)
const nameSaved = ref(false)
const nameError = ref<string | null>(null)

onMounted(async () => {
  const id = auth.user?.id
  if (!id) return
  try {
    name.value = await getMyName(id)
    nameLoaded.value = true
  } catch {
    // Without the name the rest of the page still works; the field stays hidden.
  }
})

async function saveName() {
  const id = auth.user?.id
  if (!id || nameSaving.value) return
  nameError.value = null
  nameSaved.value = false
  nameSaving.value = true
  try {
    name.value = await setMyName(id, name.value.trim())
    nameSaved.value = true
  } catch {
    nameError.value = offlineOr('errors.generic')
  } finally {
    nameSaving.value = false
  }
}

// Password
const currentPassword = ref('')
const password = ref('')
const again = ref('')
const passwordSaving = ref(false)
const passwordSaved = ref(false)
const passwordError = ref<string | null>(null)

async function savePassword() {
  if (passwordSaving.value) return
  passwordSaved.value = false
  const problem = passwordProblem(password.value, again.value)
  passwordError.value = !currentPassword.value
    ? t('profile.currentNeeded')
    : problem === 'short'
      ? t('auth.passwordHint')
      : problem === 'mismatch'
        ? t('profile.passwordMismatch')
        : null
  if (passwordError.value) return
  passwordSaving.value = true
  try {
    await auth.changePassword(currentPassword.value, password.value)
    currentPassword.value = ''
    password.value = ''
    again.value = ''
    passwordSaved.value = true
  } catch (e) {
    passwordError.value = t(errorKey(e))
  } finally {
    passwordSaving.value = false
  }
}

async function signOut() {
  const waiting = await useSyncStore().sendBeforeLeaving(navigator.onLine)
  if (waiting > 0 && !window.confirm(t('sync.signOutWarn', { count: waiting }, waiting))) return
  await auth.signOut()
  await router.push({ name: 'welcome' })
}
</script>

<template>
  <PageHeader :title="t('profile.title')" back />
  <div class="p-4 md:p-6 space-y-8 max-w-2xl mx-auto md:*:max-w-[40rem]">
    <section class="space-y-4">
      <p><span class="text-slate-600">{{ t('profile.email') }}</span><br />{{ auth.user?.email }}</p>
      <form v-if="nameLoaded" class="space-y-3" novalidate @submit.prevent="saveName">
        <AppInput v-model="name" :label="t('profile.name')" autocomplete="name" :maxlength="120" />
        <AppAlert v-if="nameSaved" kind="success">{{ t('profile.nameSaved') }}</AppAlert>
        <AppAlert v-if="nameError" kind="error">{{ nameError }}</AppAlert>
        <AppButton type="submit" variant="secondary" :loading="nameSaving">{{ t('profile.saveName') }}</AppButton>
      </form>
    </section>

    <section>
      <AppSelect :model-value="locale" :label="t('profile.language')" :options="languageOptions" @update:model-value="setLanguage" />
    </section>

    <section class="space-y-3">
      <h2 class="text-lg font-semibold text-slate-900">{{ t('profile.password') }}</h2>
      <form class="space-y-3" novalidate @submit.prevent="savePassword">
        <AppInput v-model="currentPassword" :label="t('profile.currentPassword')" :hint="t('profile.currentHint')" type="password" autocomplete="current-password" />
        <AppInput v-model="password" :label="t('auth.newPassword')" :hint="t('auth.passwordHint')" type="password" autocomplete="new-password" />
        <AppInput v-model="again" :label="t('profile.passwordAgain')" type="password" autocomplete="new-password" />
        <AppAlert v-if="passwordSaved" kind="success">{{ t('profile.passwordSaved') }}</AppAlert>
        <AppAlert v-if="passwordError" kind="error">{{ passwordError }}</AppAlert>
        <AppButton type="submit" variant="secondary" :loading="passwordSaving">{{ t('auth.updatePassword') }}</AppButton>
      </form>
    </section>

    <AppButton type="button" variant="secondary" @click="signOut">{{ t('nav.signOut') }}</AppButton>
  </div>
</template>
