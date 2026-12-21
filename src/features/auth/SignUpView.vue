<script setup lang="ts">
import { errorKey } from '@/utils/errorMessage'
import { ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AuthLayout from './AuthLayout.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { useAuthStore } from '@/stores/auth'
import { setMyUsername } from '@/features/settings/api'
import { normalizeUsername, usernameLooksValid } from './username'

const { t } = useI18n()
const auth = useAuthStore()
const router = useRouter()

const email = ref('')
const password = ref('')
const username = ref('')
const error = ref<string | null>(null)
const info = ref<string | null>(null)
const loading = ref(false)
/** When the account was made but the username could not be saved: the account still stands. */
const usernameNotice = ref<string | null>(null)
/** One operation id for this open form, so a retry of the claim cannot save a second name. */
const usernameOperationId = crypto.randomUUID()

async function submit() {
  if (loading.value) return
  error.value = null
  const wanted = normalizeUsername(username.value)
  if (wanted && !usernameLooksValid(wanted)) {
    error.value = t('errors.AZ_USERNAME_INVALID')
    return
  }
  if (password.value.length < 8) {
    error.value = t('auth.passwordHint')
    return
  }
  loading.value = true
  try {
    const { needsEmailConfirmation, alreadyRegistered } = await auth.signUp(email.value.trim(), password.value)
    if (alreadyRegistered) {
      error.value = t('auth.alreadyRegistered')
    } else if (needsEmailConfirmation) {
      info.value = t('auth.checkEmailUsername')
    } else {
      if (wanted) {
        try {
          await setMyUsername(wanted, usernameOperationId)
        } catch (e) {
          usernameNotice.value = `${t('auth.usernameNotSaved')} ${t(errorKey(e))}`
          return
        }
      }
      await router.replace({ name: 'onboarding' })
    }
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <AuthLayout>
    <h1 class="text-xl font-semibold text-slate-900">{{ t('auth.signUp') }}</h1>
    <AppAlert v-if="info" kind="success">{{ info }}</AppAlert>
    <div v-else-if="usernameNotice" class="space-y-4">
      <AppAlert kind="warning">{{ usernameNotice }}</AppAlert>
      <RouterLink :to="{ name: 'onboarding' }" class="btn btn-primary w-full">
        {{ t('auth.continue') }}
      </RouterLink>
    </div>
    <form v-else class="space-y-4" novalidate @submit.prevent="submit">
      <AppInput v-model="email" :label="t('auth.email')" type="email" autocomplete="email" inputmode="email" required />
      <AppInput
        v-model="password"
        :label="t('auth.password')"
        type="password"
        autocomplete="new-password"
        :hint="t('auth.passwordHint')"
        required
      />
      <AppInput
        v-model="username"
        :label="t('auth.username')"
        :hint="t('auth.usernameHint')"
        autocomplete="username"
        inputmode="text"
        :maxlength="20"
      />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block :loading="loading">{{ t('auth.signUp') }}</AppButton>
    </form>
    <p class="text-sm text-center text-slate-600">
      {{ t('auth.haveAccount') }}
      <RouterLink :to="{ name: 'login' }" class="inline-block py-3 text-brand-700 underline">{{ t('auth.signIn') }}</RouterLink>
    </p>
  </AuthLayout>
</template>
