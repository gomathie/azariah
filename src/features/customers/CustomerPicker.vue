<script setup lang="ts">
import { errorKey } from '@/utils/errorMessage'
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import { useCatalogStore } from '@/stores/catalog'
import { useBusinessStore } from '@/stores/business'
import { callRpc } from '@/lib/supabase/rpc'

const contactId = defineModel<string | null>({ default: null })
const { t } = useI18n()
const catalog = useCatalogStore()
const business = useBusinessStore()
const recentIds = ref<string[]>([])
const recentContacts = computed(() => {
  const byId = new Map(catalog.contacts.map((contact) => [contact.id, contact]))
  const found = recentIds.value.map((id) => byId.get(id)).filter((contact) => contact !== undefined)
  const firstFive = found.length ? found.slice(0, 5) : catalog.contacts.slice(0, 5)
  const firstIds = new Set(firstFive.map((contact) => contact.id))
  return [...firstFive, ...catalog.contacts.filter((contact) => !firstIds.has(contact.id))]
})
watch(() => business.current?.id, async (businessId) => {
  recentIds.value = []
  if (!businessId) return
  try {
    const result = await callRpc<{ contact_id: string }[]>('rpc_recent_customers', { p_business_id: businessId })
    if (business.current?.id === businessId) recentIds.value = (result ?? []).map((row) => row.contact_id)
  } catch {
    // The first five names remain available when recent-use history cannot load.
  }
}, { immediate: true })
const name = ref('')
const phone = ref('')
const error = ref<string | null>(null)
const saving = ref(false)

async function addCustomer() {
  error.value = null
  if (!name.value.trim()) {
    error.value = t('errors.required')
    return
  }
  saving.value = true
  try {
    const created = await catalog.addContact(name.value.trim(), phone.value.trim() || null)
    contactId.value = created.id
    name.value = ''
    phone.value = ''
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="space-y-3">
    <AppSelect
      :model-value="contactId ?? ''"
      :label="t('sale.customer')"
      :options="[{ value: '', label: t('sale.walkIn') }, ...recentContacts.map((c) => ({ value: c.id, label: c.name }))]"
      @update:model-value="contactId = $event || null"
    />
    <AppInput v-model="name" :label="t('customers.name')" autocomplete="name" />
    <AppInput v-model="phone" :label="t('customers.phone')" type="tel" autocomplete="tel" />
    <p v-if="error" class="text-sm text-red-700" role="alert">{{ error }}</p>
    <AppButton type="button" variant="secondary" :loading="saving" @click="addCustomer">{{ t('customers.add') }}</AppButton>
  </div>
</template>
