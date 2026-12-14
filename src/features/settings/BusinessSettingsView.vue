<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppButton from '@/components/ui/AppButton.vue'
import SettingsRow from '@/components/ui/SettingsRow.vue'
import ShopBranding from '@/features/settings/ShopBranding.vue'
import ShopPayDetails from '@/features/settings/ShopPayDetails.vue'
import {
  getBusinessPhone,
  getPaymentMethods,
  setBusinessPhone,
  setPaymentMethod,
  updateBusinessName,
  type PaymentMethod,
} from '@/features/settings/api'
import { isShopName } from '@/features/settings/password'
import { isPhone } from '@/utils/safe'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { useCatalogStore } from '@/stores/catalog'

const { t, locale } = useI18n()
const business = useBusinessStore()
const catalog = useCatalogStore()
const rows = 'divide-y divide-slate-200 bg-white rounded-xl border border-slate-200 overflow-hidden'

// Cash and Mobile Money are always there. Bank and Cheque are off until the shop needs them,
// so the money choice on every form stays short.
const methods: PaymentMethod[] = ['bank', 'cheque']
const enabled = ref<Record<PaymentMethod, boolean> | null>(null)
const saving = ref<PaymentMethod | null>(null)
const error = ref<string | null>(null)
const saved = ref<string | null>(null)
const canChange = computed(() => business.current?.role === 'owner' || business.current?.role === 'manager')

// The shop's name. Only the owner can correct it; papers already issued keep the name they had.
const isOwner = computed(() => business.current?.role === 'owner')
const name = ref(business.current?.name ?? '')
const nameSaving = ref(false)
const nameSaved = ref(false)
const nameError = ref<string | null>(null)
const nameChanged = computed(() => name.value.trim() !== (business.current?.name ?? ''))

watch(
  () => business.current?.id,
  () => {
    name.value = business.current?.name ?? ''
    nameSaved.value = false
    nameError.value = null
  },
)

async function saveName() {
  const id = business.current?.id
  if (!id || nameSaving.value) return
  nameError.value = null
  nameSaved.value = false
  if (!isShopName(name.value)) {
    nameError.value = t('businessSettings.nameInvalid')
    return
  }
  nameSaving.value = true
  try {
    const result = await updateBusinessName(id, name.value.trim())
    business.renamed(id, result.name)
    name.value = result.name
    nameSaved.value = true
  } catch (e) {
    nameError.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
  } finally {
    nameSaving.value = false
  }
}

// Facts set when the shop was made, shown in words a person reads, not codes.
function displayName(type: 'region' | 'currency', code: string): string {
  try {
    return new Intl.DisplayNames([locale.value === 'tw' ? 'en' : locale.value], { type }).of(code) ?? code
  } catch {
    return code
  }
}
const kindKnown = ['retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other']
const facts = computed(() => {
  const b = business.current
  if (!b) return []
  const city = (b.timezone.split('/').pop() ?? b.timezone).replace(/_/g, ' ')
  return [
    { label: t('businessSettings.kind'), value: kindKnown.includes(b.business_type) ? t(`onboarding.types.${b.business_type}`) : b.business_type },
    { label: t('businessSettings.country'), value: displayName('region', b.country_code) },
    { label: t('businessSettings.currency'), value: `${displayName('currency', b.currency_code)} (${b.currency_code})` },
    { label: t('businessSettings.timezone'), value: t('businessSettings.timeOf', { city }) },
  ]
})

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
  <section v-if="business.current" class="p-4 md:p-6 space-y-6 max-w-2xl mx-auto">
    <form v-if="isOwner" class="space-y-3 md:max-w-[40rem]" novalidate @submit.prevent="saveName">
      <AppInput v-model="name" :label="t('businessSettings.name')" autocomplete="organization" :maxlength="120" />
      <AppAlert v-if="nameSaved" kind="success">{{ t('businessSettings.nameSaved') }}</AppAlert>
      <AppAlert v-if="nameError" kind="error">{{ nameError }}</AppAlert>
      <AppButton type="submit" :loading="nameSaving" :disabled="!nameChanged">{{ t('businessSettings.saveName') }}</AppButton>
    </form>
    <p v-else><span class="text-slate-600">{{ t('businessSettings.name') }}</span><br />{{ business.current.name }}</p>

    <dl class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200">
      <div v-for="fact in facts" :key="fact.label" class="px-4 py-3 flex items-center justify-between gap-3">
        <dt class="text-slate-600">{{ fact.label }}</dt>
        <dd class="font-medium text-slate-900 text-right">{{ fact.value }}</dd>
      </div>
    </dl>

    <form v-if="phoneLoaded" class="space-y-3 md:max-w-[40rem]" @submit.prevent="savePhone">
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

    <!-- The logo and colour sit with the name and phone: all three go on every invoice and receipt. -->
    <ShopBranding v-if="canChange" />

    <!-- Where customers send money, printed on invoices. -->
    <ShopPayDetails v-if="canChange" />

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

    <section class="space-y-2" data-testid="shop-people">
      <h2 class="text-lg font-semibold text-slate-900">{{ t('settings.members') }}</h2>
      <div :class="rows">
        <SettingsRow icon="people" :title="t('settings.members')" :hint="t('settings.membersHint')" :to="{ name: 'members' }" />
      </div>
    </section>
  </section>
</template>
