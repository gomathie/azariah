<script setup lang="ts">
import { errorKey } from '@/utils/errorMessage'
import { computed, onMounted, ref } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AuthLayout from '@/features/auth/AuthLayout.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import { useBusinessStore, type CreateBusinessInput } from '@/stores/business'
import { useAuthStore } from '@/stores/auth'
import { forgetCode, referralToSend, rememberedCode } from '@/features/referrals/referral'
import { callRpc } from '@/lib/supabase/rpc'
import { usePlus } from '@/features/easy/plus'

const { t } = useI18n()
const business = useBusinessStore()
const auth = useAuthStore()
const router = useRouter()

const name = ref('')
const businessType = ref<CreateBusinessInput['businessType']>('retail')
// Ghana only for now, by the owner's decision of 2026-11-24: set-up asks two things, not five.
// The database and `src/utils/locales.ts` still know the other countries; to open them again,
// bring back the country, currency and time zone choices here.
const HOME = { countryCode: 'GH', currencyCode: 'GHS', timezone: 'Africa/Accra' } as const
const error = ref<string | null>(null)
const loading = ref(false)

// One shop per account unless the shop has Azaria Plus or the team allows more (20261218000500).
// The database decides; this only tells the person before they type. Without an answer, the form shows.
const blocked = ref(false)
// On the free plan with payments off there is no Plus to show, only the team to ask.
const { plusOffered } = usePlus()
onMounted(async () => {
  try {
    const allowance = await callRpc<{ owned: number; may_add: boolean }>('rpc_shop_allowance', {})
    blocked.value = allowance.owned > 0 && !allowance.may_add
  } catch {
    blocked.value = false
  }
})

// "Who told you about Azaria?" is optional. A person who opened an account manager's link finds
// the code already there; what they type themselves always wins over it.
const remembered = rememberedCode()
const toldBy = ref(remembered ?? '')
const toldByEdited = ref(false)

const typeOptions = computed(() =>
  (['retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other'] as const).map((v) => ({
    value: v,
    label: t(`onboarding.types.${v}`),
  })),
)

async function submit() {
  if (loading.value) return
  error.value = null
  if (!name.value.trim()) {
    error.value = t('errors.required')
    return
  }
  loading.value = true
  try {
    await business.createBusiness({
      name: name.value.trim(),
      businessType: businessType.value,
      ...HOME,
      referral: referralToSend(toldBy.value, remembered, toldByEdited.value),
    })
    forgetCode()
    // Straight to the books. Adding people to the shop can wait; it is under Settings.
    await router.replace({ name: 'home' })
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    loading.value = false
  }
}

async function signOut() {
  await auth.signOut()
  await router.replace({ name: 'welcome' })
}
</script>

<template>
  <AuthLayout>
    <h1 class="text-xl font-semibold text-slate-900">{{ t('onboarding.title') }}</h1>
    <div v-if="blocked" class="space-y-4" data-testid="shop-limit">
      <AppAlert kind="info">{{ plusOffered ? t('onboarding.limit') : t('onboarding.limitFree') }}</AppAlert>
      <RouterLink v-if="plusOffered" :to="{ name: 'plus' }" class="btn btn-primary">
        {{ t('onboarding.limitPlus') }}
      </RouterLink>
      <RouterLink :to="{ name: 'home' }" class="block text-center text-sm underline text-slate-700 min-h-10">{{ t('onboarding.limitBack') }}</RouterLink>
    </div>
    <p v-if="!blocked" class="text-slate-600 text-sm">{{ t('onboarding.intro') }}</p>
    <form v-if="!blocked" class="space-y-4" novalidate @submit.prevent="submit">
      <AppInput
        v-model="name"
        :label="t('onboarding.businessName')"
        :placeholder="t('onboarding.businessNamePlaceholder')"
        autocomplete="organization"
        required
      />
      <AppSelect v-model="businessType" :label="t('onboarding.businessType')" :options="typeOptions" />
      <AppInput
        v-model="toldBy"
        :label="t('onboarding.toldBy')"
        :hint="t('onboarding.toldByHint')"
        autocomplete="off"
        :maxlength="120"
        @input="toldByEdited = true"
      />
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppButton type="submit" block size="lg" :loading="loading">{{ t('onboarding.create') }}</AppButton>
    </form>
    <button type="button" class="text-sm text-slate-500 underline w-full text-center min-h-10" @click="signOut">
      {{ t('nav.signOut') }}
    </button>
  </AuthLayout>
</template>
