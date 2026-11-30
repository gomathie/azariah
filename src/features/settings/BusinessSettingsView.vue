<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppButton from '@/components/ui/AppButton.vue'
import {
  getBusinessPhone,
  getPaymentMethods,
  setBusinessPhone,
  setPaymentMethod,
  type PaymentMethod,
} from '@/features/settings/api'
import { isPhone } from '@/utils/safe'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'

const { t } = useI18n()
const business = useBusinessStore()
const catalog = useCatalogStore()

// Cash and Mobile Money are always there. Bank and Cheque are off until the shop needs them,
// so the money choice on every form stays short.
const methods: PaymentMethod[] = ['bank', 'cheque']
const enabled = ref<Record<PaymentMethod, boolean> | null>(null)
const saving = ref<PaymentMethod | null>(null)
const error = ref<string | null>(null)
const saved = ref<string | null>(null)
const canChange = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')

// The shop's phone, printed on invoices and receipts.
const phone = ref('')
const savedPhone = ref<string | null>(null)
const phoneLoaded = ref(false)
const phoneSaving = ref(false)
const phoneError = ref<string | null>(null)
const phoneSaved = ref(false)
const phoneChanged = computed(() => phone.value.trim() !== (savedPhone.value ?? ''))

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    phoneLoaded.value = false
    phoneError.value = null
    try {
      savedPhone.value = await getBusinessPhone(id)
      phone.value = savedPhone.value ?? ''
      phoneLoaded.value = true
    } catch {
      // The rest of the page still works; the phone field just stays hidden.
    }
  },
  { immediate: true },
)

async function savePhone() {
  const id = business.current?.id
  if (!id || phoneSaving.value) return
  phoneError.value = null
  phoneSaved.value = false
  const value = phone.value.trim()
  if (value && !isPhone(value)) {
    phoneError.value = t('customers.phoneInvalid')
    return
  }
  phoneSaving.value = true
  try {
    const result = await setBusinessPhone(id, value)
    savedPhone.value = result.phone
    phone.value = result.phone ?? ''
    phoneSaved.value = true
  } catch (e) {
    phoneError.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    phoneSaving.value = false
  }
}

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    error.value = null
    try {
      enabled.value = await getPaymentMethods(id)
    } catch {
      error.value = navigator.onLine ? t('errors.generic') : t('errors.network')
    }
  },
  { immediate: true },
)

async function toggle(method: PaymentMethod, next: boolean) {
  const id = business.current?.id
  if (!id || !enabled.value || saving.value) return
  error.value = null
  saved.value = null
  saving.value = method
  try {
    await setPaymentMethod(id, method, next)
    enabled.value = { ...enabled.value, [method]: next }
    // The money choice on every form comes from the catalog, so refresh it now.
    await catalog.load(id)
    saved.value = t(next ? 'payMethods.turnedOn' : 'payMethods.turnedOff', { name: t(`payMethods.${method}`) })
  } catch (e) {
    error.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    saving.value = null
  }
}
</script>

<template>
  <PageHeader :title="t('businessSettings.title')" back />
  <section v-if="business.current" class="p-4 space-y-6 max-w-lg">
    <div class="space-y-3">
      <p><span class="text-slate-600">{{ t('businessSettings.name') }}</span><br />{{ business.current.name }}</p>
      <p><span class="text-slate-600">{{ t('businessSettings.country') }}</span><br />{{ business.current.country_code }}</p>
      <p><span class="text-slate-600">{{ t('businessSettings.currency') }}</span><br />{{ business.current.currency_code }}</p>
      <p><span class="text-slate-600">{{ t('businessSettings.timezone') }}</span><br />{{ business.current.timezone }}</p>
    </div>

    <form v-if="phoneLoaded" class="space-y-3" @submit.prevent="savePhone">
      <AppInput
        v-model="phone"
        :label="t('businessSettings.phone')"
        :hint="t('businessSettings.phoneHint')"
        type="tel"
        inputmode="tel"
        autocomplete="tel"
        :maxlength="32"
        :disabled="!canChange"
      />
      <AppAlert v-if="phoneSaved" kind="success">{{ t('businessSettings.phoneSaved') }}</AppAlert>
      <AppAlert v-if="phoneError" kind="error">{{ phoneError }}</AppAlert>
      <AppButton v-if="canChange" type="submit" :loading="phoneSaving" :disabled="!phoneChanged">
        {{ t('businessSettings.savePhone') }}
      </AppButton>
    </form>

    <div class="space-y-3">
      <h2 class="text-lg font-semibold text-slate-900">{{ t('payMethods.title') }}</h2>
      <p class="text-sm text-slate-600">{{ t('payMethods.intro') }}</p>
      <AppAlert v-if="saved" kind="success">{{ saved }}</AppAlert>
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
        <li class="px-4 py-3 min-h-14 flex items-center justify-between gap-3">
          <span class="font-medium">{{ t('payMethods.cashMomo') }}</span>
          <span class="text-sm font-semibold text-emerald-800">{{ t('payMethods.alwaysOn') }}</span>
        </li>
        <li v-for="method in methods" :key="method" class="px-4 py-3 flex items-center justify-between gap-3">
          <span>
            <span class="block font-medium">{{ t(`payMethods.${method}`) }}</span>
            <span class="block text-sm text-slate-600">{{ t(`payMethods.${method}Hint`) }}</span>
          </span>
          <AppSwitch
            :model-value="enabled?.[method] ?? false"
            :label="t(`payMethods.${method}`)"
            :state-text="enabled?.[method] ? t('payMethods.on') : t('payMethods.off')"
            :disabled="!canChange || enabled === null || saving !== null"
            @toggle="toggle(method, $event)"
          />
        </li>
      </ul>
      <p v-if="!canChange" class="text-sm text-slate-600">{{ t('payMethods.ownerOnly') }}</p>
    </div>
  </section>
</template>
