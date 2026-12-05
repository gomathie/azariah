<script setup lang="ts">
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import ChoiceButtons from '@/components/ui/ChoiceButtons.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { QR_QUIET, qrMatrix, qrPath } from '@/features/referrals/qr'
import { businessStatement, shareBusinessStatement, stopBusinessStatement } from '@/features/tools/api'
import StatementTable from '@/features/tools/StatementTable.vue'
import { dayName, useToolData } from '@/features/tools/useToolData'

/**
 * A record of the business for a bank or a lender. The owner makes a link; whoever opens it sees the figures
 * kept by Azaria on the day the link was made, so nobody can change them on the way.
 */
const { t, locale } = useI18n()
const months = ref('6')
const { data, error, loading, load, run } = useToolData((id) => businessStatement(id, Number(months.value)))

const busy = ref(false)
const copied = ref(false)
const choices = computed(() => ['3', '6', '12'].map((value) => ({ value, label: t('tools.statement.monthsChoice', { n: value }) })))

const link = computed(() => (data.value?.share ? `${window.location.origin}/s/${data.value.share.token}` : ''))
const matrix = computed(() => (link.value ? qrMatrix(link.value) : null))

async function pick(value: string) {
  months.value = value
  await load()
}

async function makeLink() {
  busy.value = true
  copied.value = false
  const ok = await run((id) => shareBusinessStatement(id, Number(months.value)))
  busy.value = false
  if (ok) await load()
}

async function stopLink() {
  busy.value = true
  const ok = await run((id) => stopBusinessStatement(id))
  busy.value = false
  if (ok) await load()
}

async function copy() {
  try {
    await navigator.clipboard.writeText(link.value)
    copied.value = true
  } catch {
    copied.value = false
  }
}

const whatsApp = computed(() => `https://wa.me/?text=${encodeURIComponent(t('tools.statement.shareText', { link: link.value }))}`)
</script>

<template>
  <PageHeader :title="t('tools.names.loan_record')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <p class="text-slate-600">{{ t('tools.statement.intro') }}</p>
    <ChoiceButtons :model-value="months" :legend="t('tools.statement.howLong')" name="statement-months" :options="choices" @update:model-value="pick($event)" />
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <StatementTable :statement="data.statement" />

      <div class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="statement-share">
        <template v-if="data.share">
          <p class="font-semibold text-slate-900">{{ t('tools.statement.linkOn') }}</p>
          <p class="text-sm text-slate-600">
            {{ t('tools.statement.linkMade', { date: dayName(data.share.created_at, locale), n: data.share.months }) }}
          </p>
          <svg v-if="matrix" :viewBox="`0 0 ${matrix.length + QR_QUIET * 2} ${matrix.length + QR_QUIET * 2}`" class="w-44 h-44 mx-auto bg-white" role="img" :aria-label="t('tools.statement.qr')">
            <path :d="qrPath(matrix)" fill="#0f172a" />
          </svg>
          <p class="text-sm break-all text-slate-900" data-testid="statement-link">{{ link }}</p>
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
            <a :href="whatsApp" target="_blank" rel="noopener" class="flex items-center justify-center min-h-12 rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4">{{ t('tools.statement.sendWhatsApp') }}</a>
            <AppButton variant="secondary" @click="copy">{{ copied ? t('tools.statement.copied') : t('tools.statement.copy') }}</AppButton>
          </div>
          <div class="flex flex-wrap gap-2">
            <AppButton variant="secondary" :loading="busy" @click="makeLink">{{ t('tools.statement.newLink') }}</AppButton>
            <AppButton variant="danger" :loading="busy" data-testid="statement-stop" @click="stopLink">{{ t('tools.statement.stop') }}</AppButton>
          </div>
          <p class="text-sm text-slate-600">{{ t('tools.statement.newLinkHint') }}</p>
        </template>
        <template v-else>
          <p class="font-semibold text-slate-900">{{ t('tools.statement.linkOff') }}</p>
          <p class="text-sm text-slate-600">{{ t('tools.statement.linkHint') }}</p>
          <AppButton block :loading="busy" data-testid="statement-make" @click="makeLink">{{ t('tools.statement.makeLink') }}</AppButton>
        </template>
      </div>
    </template>
  </section>
</template>
