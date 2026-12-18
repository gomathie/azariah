<script setup lang="ts">
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import { composeSms, formatSmsMoney } from '../../../supabase/functions/_shared/smsText'
import { sendReminderSms, type SmsSent } from '@/features/tools/smsApi'
import type { CollectCustomer } from '@/features/tools/api'
import { RpcError } from '@/lib/supabase/rpc'
import { errorKey } from '@/utils/errorMessage'

/**
 * Send one reminder by SMS (Premium). The person sees the number and the words, then taps Send. One open box
 * keeps one operation id, so a second tap or a retry after a dropped connection never sends twice.
 */
const props = defineProps<{
  businessId: string
  customer: CollectCustomer
  shop: string
  currency: string
  momoNumber: string | null
  left: number
}>()
const emit = defineEmits<{ sent: [result: SmsSent] }>()
const { t, locale } = useI18n()

const open = ref(false)
const sending = ref(false)
const outcome = ref<'sent' | 'maybe' | null>(null)
const problem = ref<string | null>(null)
const usedUp = ref(false)
let operationId = ''

const preview = computed(() =>
  composeSms({
    lang: locale.value,
    name: props.customer.name,
    amount: formatSmsMoney(props.customer.outstanding_minor, props.currency),
    shop: props.shop,
    link: `${window.location.origin}/c/…`,
    momoNumber: props.momoNumber,
  }),
)

function start() {
  operationId = crypto.randomUUID()
  outcome.value = null
  problem.value = null
  usedUp.value = false
  open.value = true
}

async function send() {
  if (sending.value) return
  sending.value = true
  problem.value = null
  try {
    const result = await sendReminderSms(props.businessId, props.customer.contact_id, operationId, locale.value)
    outcome.value = result.state === 'sent' ? 'sent' : 'maybe'
    open.value = false
    emit('sent', result)
  } catch (e) {
    usedUp.value = e instanceof RpcError && e.code === 'AZ_SMS_USED_UP'
    problem.value = t(errorKey(e))
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <div class="space-y-2">
    <AppButton v-if="!open && left > 0" block variant="secondary" data-testid="sms-open" @click="start">
      {{ t('tools.collect.sms.button') }}
    </AppButton>
    <p v-else-if="!open" class="text-sm text-slate-600" data-testid="sms-none-left">{{ t('tools.collect.sms.noneLeft') }}</p>

    <div v-if="open" class="rounded-xl bg-slate-50 p-3 space-y-2" data-testid="sms-box">
      <p class="text-sm text-slate-600">{{ t('tools.collect.sms.to', { phone: customer.phone }) }}</p>
      <p class="text-sm text-slate-900 whitespace-pre-line break-words" data-testid="sms-preview">{{ preview }}</p>
      <div class="flex gap-2">
        <AppButton :loading="sending" data-testid="sms-send" @click="send">{{ t('tools.collect.sms.send') }}</AppButton>
        <AppButton variant="ghost" :disabled="sending" @click="open = false">{{ t('app.cancel') }}</AppButton>
      </div>
    </div>

    <p v-if="outcome === 'sent'" class="text-sm text-emerald-800" role="status" data-testid="sms-sent">{{ t('tools.collect.sms.sent') }}</p>
    <p v-if="outcome === 'maybe'" class="text-sm text-amber-900" role="status" data-testid="sms-maybe">{{ t('tools.collect.sms.maybe') }}</p>
    <p v-if="problem" class="text-sm text-red-800" role="alert" data-testid="sms-problem">
      {{ problem }}<template v-if="usedUp"> {{ t('tools.collect.sms.useWhatsApp') }}</template>
    </p>
  </div>
</template>
