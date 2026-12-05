<script setup lang="ts">
/**
 * Where an account manager's link lands: azariabooks.com/join/KOFI7.
 * It keeps the code on this phone, says who sent the invitation, and leads to sign-up. A wrong
 * or old code never shows an error: the person can still start.
 */
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AuthLayout from '@/features/auth/AuthLayout.vue'
import AppButton from '@/components/ui/AppButton.vue'
import { getInviter } from '@/features/referrals/api'
import { rememberCode } from '@/features/referrals/referral'
import { useAuthStore } from '@/stores/auth'

const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const inviter = ref<string | null>(null)

onMounted(async () => {
  const code = String(route.params.code ?? '')
  rememberCode(code)
  // Someone already signed in goes on: to set-up if they have no shop yet, otherwise home.
  if (auth.isSignedIn) {
    await router.replace({ name: 'home' })
    return
  }
  inviter.value = (await getInviter(code)).name
})
</script>

<template>
  <AuthLayout>
    <h1 class="text-xl font-semibold text-slate-900">
      {{ inviter ? t('join.invitedBy', { name: inviter }) : t('join.title') }}
    </h1>
    <p class="text-slate-600">{{ t('join.intro') }}</p>
    <AppButton block size="lg" data-testid="join-start" @click="router.push({ name: 'signup' })">{{ t('join.start') }}</AppButton>
    <p class="text-sm text-slate-600 text-center">
      <RouterLink :to="{ name: 'login' }" class="underline min-h-10 inline-flex items-center">{{ t('join.haveAccount') }}</RouterLink>
    </p>
  </AuthLayout>
</template>
