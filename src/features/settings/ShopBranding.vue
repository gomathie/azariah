<script setup lang="ts">
import { ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import { getBranding, saveBranding } from '@/features/tools/api'
import { shrinkLogo } from '@/features/tools/logo'
import { useToolData } from '@/features/tools/useToolData'
import { useBillingStore } from '@/stores/billing'

/**
 * The shop's logo and colour on invoices, receipts and customer statements, in Shop details next to the
 * name and phone (free, ADR-016). Hiding the Azaria line is Plus and shows only where Plus is offered.
 */
const { t } = useI18n()
const billing = useBillingStore()
const { data, error, loading, run, business } = useToolData(getBranding)

/** A short list instead of a colour wheel: every one of these stays readable with white text. */
const COLOURS = ['#0f766e', '#1d4ed8', '#6d28d9', '#be123c', '#b45309', '#0f172a'] as const

const logo = ref<string | null>(null)
const colour = ref<string | null>(null)
const hideFooter = ref(false)
const saving = ref(false)
const saved = ref(false)
const logoProblem = ref(false)

watch(data, (d) => {
  if (!d) return
  logo.value = d.logo
  colour.value = d.colour
  hideFooter.value = d.hide_footer
  const id = business.current?.id
  if (id && billing.businessId !== id) void billing.load(id).catch(() => undefined)
})

async function pick(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  if (!file) return
  logoProblem.value = false
  saved.value = false
  const small = await shrinkLogo(file)
  // Cleared afterwards, so the same picture can be picked again.
  input.value = ''
  if (small) logo.value = small
  else logoProblem.value = true
}

async function save() {
  if (saving.value) return
  saving.value = true
  saved.value = false
  const ok = await run((id) => saveBranding(id, { logo: logo.value, colour: colour.value, hide_footer: hideFooter.value }))
  saving.value = false
  saved.value = ok
}
</script>

<template>
  <section class="space-y-3 md:max-w-[40rem]" data-testid="shop-branding" aria-labelledby="shop-branding-title">
    <div>
      <h2 id="shop-branding-title" class="text-lg font-semibold text-slate-900">{{ t('tools.names.branding') }}</h2>
      <p class="text-sm text-slate-600">{{ t('tools.about.branding') }}</p>
    </div>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>

    <form v-if="data" class="space-y-3" @submit.prevent="save">
      <!-- What a receipt's top will look like. -->
      <div class="rounded-2xl overflow-hidden border border-slate-200 bg-white" data-testid="branding-preview">
        <div class="h-2" :style="{ backgroundColor: colour ?? COLOURS[0] }" aria-hidden="true" />
        <div class="p-4 flex items-center gap-3">
          <img v-if="logo" :src="logo" alt="" class="size-12 rounded-xl object-contain bg-white border border-slate-200" />
          <div v-else class="size-12 rounded-xl text-white flex items-center justify-center font-extrabold" :style="{ backgroundColor: colour ?? COLOURS[0] }" aria-hidden="true">
            {{ (business.current?.name ?? '').slice(0, 2).toUpperCase() }}
          </div>
          <div class="min-w-0">
            <p class="font-bold text-slate-900 truncate">{{ business.current?.name }}</p>
            <p class="text-sm text-slate-600">{{ t('tools.branding.preview') }}</p>
          </div>
        </div>
      </div>

      <div class="rounded-xl border border-slate-200 bg-white p-4 space-y-3">
        <p class="font-semibold text-slate-900">{{ t('tools.branding.logo') }}</p>
        <p class="text-sm text-slate-600">{{ t('tools.branding.logoHint') }}</p>
        <div class="flex flex-wrap gap-2">
          <label class="btn btn-secondary cursor-pointer focus-within:ring-2 focus-within:ring-brand-600">
            <input type="file" accept="image/png,image/jpeg" class="sr-only" data-testid="branding-file" @change="pick" />
            {{ logo ? t('tools.branding.changeLogo') : t('tools.branding.chooseLogo') }}
          </label>
          <AppButton v-if="logo" variant="ghost" @click="logo = null; saved = false">{{ t('tools.branding.removeLogo') }}</AppButton>
        </div>
        <p v-if="logoProblem" class="text-sm text-rose-800" role="alert">{{ t('tools.branding.logoProblem') }}</p>
      </div>

      <fieldset class="rounded-xl border border-slate-200 bg-white p-4 space-y-3">
        <legend class="sr-only">{{ t('tools.branding.colour') }}</legend>
        <p class="font-semibold text-slate-900" aria-hidden="true">{{ t('tools.branding.colour') }}</p>
        <div class="grid grid-cols-6 gap-2 max-w-sm">
          <label v-for="(c, i) in COLOURS" :key="c" class="relative aspect-square w-full max-w-12 rounded-full cursor-pointer focus-within:ring-2 focus-within:ring-offset-2 focus-within:ring-brand-600" :style="{ backgroundColor: c }">
            <input v-model="colour" type="radio" name="colour" :value="c" class="sr-only" :aria-label="t(`tools.branding.colours.c${i}`)" @change="saved = false" />
            <span v-if="(colour ?? COLOURS[0]) === c" class="absolute inset-0 flex items-center justify-center text-white text-xl font-bold" aria-hidden="true">✓</span>
          </label>
        </div>
      </fieldset>

      <div v-if="billing.plusOffered" class="rounded-xl border border-slate-200 bg-white px-4 py-3 flex items-center justify-between gap-3">
        <span class="min-w-0">
          <span class="block font-medium text-slate-900">{{ t('tools.branding.hideFooter') }}</span>
          <span class="block text-sm text-slate-600">
            {{ billing.hasPlus ? t('tools.branding.hideFooterHint') : t('tools.branding.hideFooterPlus') }}
          </span>
        </span>
        <AppSwitch
          :model-value="billing.hasPlus && hideFooter"
          :label="t('tools.branding.hideFooter')"
          :state-text="billing.hasPlus && hideFooter ? t('payMethods.on') : t('payMethods.off')"
          :disabled="!billing.hasPlus"
          @toggle="hideFooter = $event; saved = false"
        />
      </div>

      <AppAlert v-if="saved" kind="success">{{ t('tools.branding.saved') }}</AppAlert>
      <AppButton type="submit" :loading="saving">{{ t('tools.branding.save') }}</AppButton>
    </form>
  </section>
</template>
