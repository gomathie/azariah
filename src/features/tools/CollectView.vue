<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import SmsReminder from '@/features/tools/SmsReminder.vue'
import { canSms, smsStatus, type SmsSent, type SmsStatus } from '@/features/tools/smsApi'
import {
  collectList,
  logReminder,
  saveCollectSettings,
  shareCustomerStatement,
  type CollectCustomer,
} from '@/features/tools/api'
import { dayName, useToolData } from '@/features/tools/useToolData'

/**
 * Who to chase today. Azaria sends nothing by itself: the person taps, WhatsApp opens with the message, and
 * they press send. The message carries a link where the customer sees what they owe and where to pay.
 */
const { t, locale } = useI18n()
const { data, error, loading, load, run, business, money, manages } = useToolData(collectList)

const busy = ref<string | null>(null)
const copied = ref<string | null>(null)
const editing = ref(false)
const saving = ref(false)
const saved = ref(false)
const momoNumber = ref('')
const momoName = ref('')
const days = ref('7')

watch(data, (d) => {
  if (!d || editing.value) return
  momoNumber.value = d.settings.momo_number ?? ''
  momoName.value = d.settings.momo_name ?? ''
  days.value = String(d.settings.remind_every_days ?? 7)
})

function message(customer: CollectCustomer, link: string): string {
  const d = data.value
  const lines = [
    t('tools.collect.message', {
      name: customer.name,
      amount: money(customer.outstanding_minor),
      shop: business.current?.name ?? '',
    }),
  ]
  if (d?.settings.momo_number) {
    lines.push(
      t('tools.collect.messagePay', { number: d.settings.momo_number, name: d.settings.momo_name || (business.current?.name ?? '') }),
    )
  }
  lines.push(t('tools.collect.messageLink', { link }))
  return lines.join('\n')
}

/**
 * Makes the customer's link, notes the reminder, then opens WhatsApp or copies the message. The WhatsApp
 * window is opened first, while the tap still counts, so a phone does not block it.
 */
async function remind(customer: CollectCustomer) {
  busy.value = customer.contact_id
  copied.value = null
  const digits = (customer.phone ?? '').replace(/\D/g, '')
  const byWhatsApp = digits.length >= 9
  const win = byWhatsApp ? window.open('', '_blank') : null
  let text = ''
  const ok = await run(async (id) => {
    const { token } = await shareCustomerStatement(id, customer.contact_id)
    text = message(customer, `${window.location.origin}/c/${token}`)
    await logReminder(id, customer.contact_id)
  })
  busy.value = null
  if (!ok) {
    win?.close()
    return
  }
  if (byWhatsApp) {
    // Ghana numbers typed as 024… are sent as 23324…
    const number = digits.startsWith('0') ? `233${digits.slice(1)}` : digits
    const target = `https://wa.me/${number}?text=${encodeURIComponent(text)}`
    if (win) {
      win.opener = null
      win.location.href = target
    } else {
      window.location.href = target
    }
  } else {
    try {
      await navigator.clipboard.writeText(text)
      copied.value = customer.contact_id
    } catch {
      copied.value = null
    }
  }
  await load()
}

// SMS reminders (Premium): shown only once the Azaria team has set up the SMS service.
const sms = ref<SmsStatus | null>(null)
onMounted(async () => {
  const id = business.current?.id
  if (id) sms.value = await smsStatus(id)
})
async function smsSent(result: SmsSent) {
  if (sms.value) sms.value = { ...sms.value, used: result.used, limit: result.limit }
  await load()
}

async function saveSettings() {
  saving.value = true
  saved.value = false
  const ok = await run((id) => saveCollectSettings(id, momoNumber.value.trim(), momoName.value.trim(), Number(days.value) || 7))
  saving.value = false
  if (!ok) return
  editing.value = false
  saved.value = true
  await load()
}
useFeatureUsage('collect')
</script>

<template>
  <PageHeader :title="t('tools.names.collect')" back />
  <section class="p-4 md:p-6 space-y-4 max-w-2xl mx-auto">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="saved" kind="success">{{ t('tools.saved') }}</AppAlert>
    <p v-if="loading && !data" class="text-slate-600">{{ t('app.loading') }}</p>

    <template v-if="data">
      <div class="rounded-2xl bg-brand-900 text-white p-5">
        <p class="text-sm text-brand-50">{{ t('tools.collect.total') }}</p>
        <p class="text-3xl font-semibold tabular-nums" data-testid="collect-total">{{ money(data.total_minor) }}</p>
        <p class="text-sm text-brand-50 mt-1" data-testid="collect-due">{{ t('tools.collect.dueToday', { n: data.due_count }, data.due_count) }}</p>
        <p v-if="sms?.configured" class="text-sm text-brand-50 mt-1" data-testid="sms-left">
          {{ t('tools.collect.sms.left', { left: Math.max(0, sms.limit - sms.used), limit: sms.limit }) }}
        </p>
      </div>

      <div v-if="data.customers.length === 0" class="rounded-xl border border-slate-200 bg-white p-4 space-y-1">
        <p class="font-medium text-slate-900">{{ t('tools.collect.emptyTitle') }}</p>
        <p class="text-slate-600">{{ t('tools.collect.emptyBody') }}</p>
      </div>

      <ul v-else class="space-y-3">
        <li
          v-for="customer in data.customers"
          :key="customer.contact_id"
          class="rounded-xl border bg-white p-4 space-y-3"
          :class="customer.due ? 'border-amber-300' : 'border-slate-200'"
          data-testid="collect-row"
        >
          <div class="flex items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="font-semibold text-slate-900 truncate">{{ customer.name }}</p>
              <p v-if="customer.oldest_date" class="text-sm text-slate-600">
                {{
                  (customer.days_owing ?? 0) < 1
                    ? t('tools.collect.sinceToday')
                    : t('tools.collect.since', { date: dayName(customer.oldest_date, locale), n: customer.days_owing ?? 0 }, customer.days_owing ?? 0)
                }}
              </p>
              <p class="text-sm" :class="customer.due ? 'text-amber-900 font-medium' : 'text-slate-600'">
                {{
                  customer.last_reminded_at
                    ? t('tools.collect.lastReminded', { date: dayName(customer.last_reminded_at, locale) })
                    : t('tools.collect.neverReminded')
                }}
              </p>
            </div>
            <p class="shrink-0 text-lg font-semibold tabular-nums text-slate-900">{{ money(customer.outstanding_minor) }}</p>
          </div>
          <AppButton block :variant="customer.due ? 'primary' : 'secondary'" :loading="busy === customer.contact_id" @click="remind(customer)">
            {{ (customer.phone ?? '').replace(/\D/g, '').length >= 9 ? t('tools.collect.sendWhatsApp') : t('tools.collect.copyMessage') }}
          </AppButton>
          <SmsReminder
            v-if="sms?.configured && business.current && canSms(customer.phone)"
            :business-id="business.current.id"
            :customer="customer"
            :shop="business.current.name"
            :currency="business.current.currency_code"
            :momo-number="data.settings.momo_number"
            :left="Math.max(0, sms.limit - sms.used)"
            @sent="smsSent"
          />
          <p v-if="copied === customer.contact_id" class="text-sm text-emerald-800" role="status">{{ t('tools.collect.copied') }}</p>
          <p v-else-if="!customer.phone" class="text-sm text-slate-600">{{ t('tools.collect.noPhone') }}</p>
        </li>
      </ul>

      <div v-if="manages" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3">
        <div class="flex items-center justify-between gap-3">
          <div class="min-w-0">
            <p class="font-semibold text-slate-900">{{ t('tools.collect.payTitle') }}</p>
            <p class="text-sm text-slate-600">
              {{
                data.settings.momo_number
                  ? t('tools.collect.payNow', { number: data.settings.momo_number, days: data.settings.remind_every_days })
                  : t('tools.collect.payNone')
              }}
            </p>
          </div>
          <AppButton v-if="!editing" variant="secondary" data-testid="collect-edit" @click="editing = true">{{ t('tools.change') }}</AppButton>
        </div>
        <form v-if="editing" class="space-y-3" @submit.prevent="saveSettings">
          <AppInput v-model="momoNumber" :label="t('tools.collect.momoNumber')" inputmode="tel" :maxlength="20" :hint="t('tools.collect.momoHint')" />
          <AppInput v-model="momoName" :label="t('tools.collect.momoName')" :maxlength="60" />
          <AppInput v-model="days" :label="t('tools.collect.everyDays')" inputmode="numeric" :maxlength="2" :hint="t('tools.collect.everyDaysHint')" />
          <div class="flex gap-2">
            <AppButton type="submit" :loading="saving">{{ t('app.save') }}</AppButton>
            <AppButton variant="ghost" @click="editing = false">{{ t('app.cancel') }}</AppButton>
          </div>
        </form>
      </div>
    </template>
  </section>
</template>
