<script setup lang="ts">
/**
 * Everything that can be done to one shop, in one place: a side panel on a computer, a bottom
 * panel on a phone. The list itself has no switches, so a stray tap changes nothing.
 */
import { computed, nextTick, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import {
  activityOf,
  assignShop,
  getShopReferral,
  listAccountManagers,
  parsePercent,
  setShopPayments,
  setShopPlus,
  setShopStatus,
  shopSms,
  type AccountManagerRow,
  type DirectoryShopRow,
  type PaymentsMode,
  type ShopReferral,
} from '@/features/support/api'
import ChangeShopType from '@/features/support/ChangeShopType.vue'
import DeleteShop from '@/features/support/DeleteShop.vue'
import ShopFeatures from '@/features/support/ShopFeatures.vue'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'
import { dateLocale, friendlyDate } from '@/utils/dates'

const props = defineProps<{ shop: DirectoryShopRow; generalOn: boolean }>()
const emit = defineEmits<{ close: []; changed: [shop: DirectoryShopRow]; deleted: [id: string] }>()

const { t, locale } = useI18n()
const router = useRouter()
const business = useBusinessStore()
const panel = ref<HTMLElement | null>(null)
const closeButton = ref<HTMLButtonElement | null>(null)
const busy = ref<'open' | 'edit' | 'status' | 'assign' | 'plus' | 'payments' | null>(null)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const suspending = ref(false)
const reason = ref('')
const reasonError = ref<string | null>(null)

const canBill = computed(() => business.can('billing'))
const activity = computed(() => activityOf(props.shop))
const hasPlus = computed(
  () => props.shop.plus_mode === 'on' || (props.shop.plus_mode !== 'off' && !!props.shop.plus_until && new Date(props.shop.plus_until) > new Date()),
)
const pays = computed(() => props.shop.payments_mode === 'on' || (props.shop.payments_mode !== 'off' && props.generalOn))

const message = (e: unknown) =>
  e instanceof RpcError ? t(e.i18nKey) : navigator.onLine ? t('errors.generic') : t('errors.network')
const entryDay = (iso: string | null) =>
  iso ? friendlyDate(iso, locale.value, { today: t('app.today'), yesterday: t('app.yesterday') }) : t('support.never')
const longDay = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { dateStyle: 'medium' }).format(new Date(iso))
const kindKnown = ['retail', 'food', 'services', 'salon', 'pharmacy', 'events', 'other']
const kind = computed(() => (kindKnown.includes(props.shop.business_type) ? t(`onboarding.types.${props.shop.business_type}`) : props.shop.business_type))

async function open(edit: boolean) {
  if (busy.value) return
  busy.value = edit ? 'edit' : 'open'
  error.value = null
  try {
    await business.openSupport(props.shop.id, edit)
    await router.push({ name: 'home' })
  } catch (e) {
    error.value = message(e)
  } finally {
    busy.value = null
  }
}

async function changePayments(mode: PaymentsMode) {
  if (busy.value || mode === (props.shop.payments_mode ?? 'default')) return
  busy.value = 'payments'
  error.value = null
  notice.value = null
  try {
    await setShopPayments(props.shop.id, mode)
    emit('changed', { ...props.shop, payments_mode: mode })
    notice.value = t('support.shopPaymentsSaved', { name: props.shop.name })
  } catch (e) {
    error.value = message(e)
  } finally {
    busy.value = null
  }
}

// Azaria Plus for this shop alone. Switching it on or off needs a reason; it is kept in the audit trail.
const plusMode = computed<PaymentsMode>(() => props.shop.plus_mode ?? 'default')
const plusChoice = ref<PaymentsMode | null>(null)
const plusReason = ref('')
const plusError = ref<string | null>(null)

async function savePlus(mode: PaymentsMode) {
  if (busy.value) return
  plusError.value = null
  if (mode !== 'default' && plusReason.value.trim().length < 3) {
    plusError.value = t('support.reasonNeeded')
    return
  }
  busy.value = 'plus'
  error.value = null
  notice.value = null
  try {
    await setShopPlus(props.shop.id, mode, mode === 'default' ? null : plusReason.value.trim())
    emit('changed', { ...props.shop, plus_mode: mode })
    notice.value = t('support.shopPaymentsSaved', { name: props.shop.name })
    plusChoice.value = null
    plusReason.value = ''
  } catch (e) {
    error.value = message(e)
  } finally {
    busy.value = null
  }
}

async function confirmStatus() {
  if (busy.value) return
  reasonError.value = null
  if (reason.value.trim().length < 3) {
    reasonError.value = t('support.reasonNeeded')
    return
  }
  busy.value = 'status'
  try {
    const next = props.shop.status === 'suspended' ? 'active' : 'suspended'
    await setShopStatus(props.shop.id, next, reason.value.trim())
    emit('changed', { ...props.shop, status: next })
    suspending.value = false
    reason.value = ''
  } catch (e) {
    reasonError.value = message(e)
  } finally {
    busy.value = null
  }
}

// The shop's account manager (superadmin only). A database without account managers simply
// shows no such block.
const referral = ref<ShopReferral | null>(null)
const managers = ref<AccountManagerRow[]>([])
const assigning = ref(false)
const pickManager = ref('')
const pickRate = ref('')
const pickReason = ref('')
const assignError = ref<string | null>(null)
const managerOptions = computed(() => [
  { value: '', label: t('support.am.noManager') },
  ...managers.value.filter((m) => m.active).map((m) => ({ value: m.user_id, label: `${m.email ?? m.name ?? '—'} (${m.code})` })),
])

// SMS reminders this month. A database without them shows nothing.
const sms = ref<{ used: number; limit: number } | null>(null)
async function loadSms() {
  try {
    sms.value = await shopSms(props.shop.id)
  } catch {
    sms.value = null
  }
}

async function loadReferral() {
  if (!business.superAdmin) return
  try {
    const [row, list] = await Promise.all([getShopReferral(props.shop.id), listAccountManagers()])
    referral.value = row
    managers.value = list?.rows ?? []
  } catch {
    referral.value = null
  }
}

function startAssign() {
  pickManager.value = referral.value?.account_manager_id ?? ''
  pickRate.value = referral.value?.percent == null ? '' : String(Number(referral.value.percent))
  pickReason.value = ''
  assignError.value = null
  assigning.value = true
}

async function saveAssign() {
  if (busy.value) return
  assignError.value = null
  const percent = parsePercent(pickRate.value)
  if (percent === undefined) {
    assignError.value = t('support.am.rateInvalid')
    return
  }
  if (pickReason.value.trim().length < 3) {
    assignError.value = t('support.reasonNeeded')
    return
  }
  busy.value = 'assign'
  try {
    await assignShop(props.shop.id, pickManager.value || null, pickReason.value.trim(), percent)
    assigning.value = false
    await loadReferral()
  } catch (e) {
    assignError.value = message(e)
  } finally {
    busy.value = null
  }
}

// Keep the keyboard inside the panel while it is open, and let Escape close it.
function onKey(event: KeyboardEvent) {
  if (event.key === 'Escape') {
    emit('close')
    return
  }
  if (event.key !== 'Tab' || !panel.value) return
  const items = [...panel.value.querySelectorAll<HTMLElement>('button, a[href], input, select, [tabindex]:not([tabindex="-1"])')].filter(
    (el) => !el.hasAttribute('disabled'),
  )
  const first = items[0]
  const last = items.at(-1)
  if (!first || !last) return
  if (event.shiftKey && document.activeElement === first) {
    event.preventDefault()
    last.focus()
  } else if (!event.shiftKey && document.activeElement === last) {
    event.preventDefault()
    first.focus()
  }
}
let before: HTMLElement | null = null
onMounted(async () => {
  before = document.activeElement as HTMLElement | null
  document.addEventListener('keydown', onKey)
  await nextTick()
  closeButton.value?.focus()
  void loadReferral()
  void loadSms()
})
onBeforeUnmount(() => {
  document.removeEventListener('keydown', onKey)
  before?.focus?.()
})
</script>

<template>
  <div class="fixed inset-0 z-30 flex items-end md:items-stretch md:justify-end">
    <div class="absolute inset-0 bg-slate-900/40" aria-hidden="true" @click="emit('close')" />
    <div
      ref="panel"
      role="dialog"
      aria-modal="true"
      aria-labelledby="shop-drawer-title"
      class="relative bg-white w-full md:w-[26rem] max-h-[90dvh] md:max-h-none md:h-dvh overflow-y-auto rounded-t-2xl md:rounded-none shadow-xl p-4 md:p-6 space-y-5"
    >
      <div class="flex items-start justify-between gap-3">
        <div class="min-w-0">
          <h2 id="shop-drawer-title" class="text-xl font-semibold text-slate-900 break-words">{{ shop.name }}</h2>
          <p class="text-sm text-slate-600 break-all">{{ shop.owner_email ?? '—' }}</p>
        </div>
        <button ref="closeButton" type="button" class="min-h-11 min-w-11 rounded-xl hover:bg-slate-100 text-slate-700 text-xl" :aria-label="t('app.close')" @click="emit('close')">
          <span aria-hidden="true">×</span>
        </button>
      </div>

      <div class="flex flex-wrap gap-2">
        <StatusPill :tone="shop.status === 'active' ? 'good' : 'bad'">
          {{ shop.status === 'active' ? t('support.statusActive') : t('support.statusSuspended') }}
        </StatusPill>
        <StatusPill :tone="activity === 'active' ? 'good' : activity === 'quiet' ? 'warn' : 'quiet'">{{ t(`support.activity.${activity}`) }}</StatusPill>
        <StatusPill v-if="hasPlus" tone="good">Premium</StatusPill>
      </div>

      <ChangeShopType v-if="business.can('edit_shops')" :shop="shop" @changed="emit('changed', $event)" />

      <dl class="grid grid-cols-2 gap-x-4 gap-y-2 text-sm">
        <dt class="text-slate-600">{{ t('support.cols.kind') }}</dt>
        <dd class="text-slate-900">{{ kind }}</dd>
        <dt class="text-slate-600">{{ t('support.lastEntry') }}</dt>
        <dd class="text-slate-900">{{ entryDay(shop.last_entry_date) }}</dd>
        <dt class="text-slate-600">{{ t('support.cols.signedUp') }}</dt>
        <dd class="text-slate-900">{{ longDay(shop.created_at) }}</dd>
        <dt class="text-slate-600">{{ t('support.members') }}</dt>
        <dd class="text-slate-900">{{ shop.member_count }}</dd>
        <dt class="text-slate-600">{{ t('support.cols.plus') }}</dt>
        <dd class="text-slate-900">{{ hasPlus && shop.plus_until ? t('support.plusUntil', { date: longDay(shop.plus_until) }) : t('support.noPlus') }}</dd>
        <dt class="text-slate-600">{{ t('businessSettings.country') }}</dt>
        <dd class="text-slate-900">{{ shop.country_code }} · {{ shop.currency_code }}</dd>
        <template v-if="sms">
          <dt class="text-slate-600">{{ t('support.smsMonth') }}</dt>
          <dd class="text-slate-900" data-testid="shop-sms">{{ t('support.smsUsed', { used: sms.used, limit: sms.limit }) }}</dd>
        </template>
      </dl>

      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>

      <div class="flex flex-wrap gap-2">
        <AppButton v-if="business.can('view_shops') || business.can('edit_shops')" type="button" :loading="busy === 'open'" @click="open(false)">
          {{ t('support.open') }}
        </AppButton>
        <AppButton v-if="business.can('edit_shops')" type="button" variant="secondary" :loading="busy === 'edit'" @click="open(true)">
          {{ t('support.openEdit') }}
        </AppButton>
      </div>

      <div v-if="canBill" class="rounded-xl bg-slate-50 px-3 py-1">
        <div class="flex items-center justify-between gap-3">
          <span class="text-slate-900">{{ t('support.shopPayments') }}</span>
          <AppSwitch
            :model-value="pays"
            :label="t('support.shopPaymentsSwitch', { name: shop.name })"
            :state-text="pays ? t('support.shopPays') : t('support.shopFree')"
            @toggle="changePayments($event ? 'on' : 'off')"
          />
        </div>
        <p v-if="(shop.payments_mode ?? 'default') === 'default'" class="pb-2 text-sm text-slate-600">{{ t('support.shopPaymentsDefault') }}</p>
        <button v-else type="button" class="min-h-12 text-sm text-brand-700 underline" @click="changePayments('default')">
          {{ t('support.shopPaymentsFollow') }}
        </button>
      </div>

      <div v-if="business.can('plus')" class="rounded-xl bg-slate-50 px-3 py-3 space-y-2" data-testid="shop-plus">
        <p class="text-slate-900">
          {{ t('support.shopPlus') }}:
          <strong>{{ t(`support.shopPlusMode.${plusMode}`) }}</strong>
        </p>
        <div v-if="plusChoice === null" class="flex flex-wrap gap-2">
          <AppButton v-if="plusMode !== 'on'" type="button" variant="secondary" @click="plusChoice = 'on'">{{ t('support.shopPlusTurnOn') }}</AppButton>
          <AppButton v-if="plusMode !== 'off'" type="button" variant="secondary" @click="plusChoice = 'off'">{{ t('support.shopPlusTurnOff') }}</AppButton>
          <AppButton v-if="plusMode !== 'default'" type="button" variant="ghost" :loading="busy === 'plus'" @click="savePlus('default')">
            {{ t('support.shopPlusFollow') }}
          </AppButton>
        </div>
        <form v-else class="space-y-2" novalidate @submit.prevent="savePlus(plusChoice)">
          <AppInput v-model="plusReason" :label="t('support.reason')" :hint="t(plusChoice === 'on' ? 'support.shopPlusOnHint' : 'support.shopPlusOffHint')" :maxlength="500" required />
          <AppAlert v-if="plusError" kind="error">{{ plusError }}</AppAlert>
          <div class="flex gap-2">
            <AppButton type="submit" :variant="plusChoice === 'off' ? 'danger' : 'primary'" :loading="busy === 'plus'">
              {{ t(plusChoice === 'on' ? 'support.shopPlusTurnOn' : 'support.shopPlusTurnOff') }}
            </AppButton>
            <AppButton type="button" variant="ghost" @click="plusChoice = null">{{ t('app.cancel') }}</AppButton>
          </div>
        </form>
      </div>

      <ShopFeatures v-if="business.can('plus')" :business-id="shop.id" />

      <div v-if="referral" class="border-t border-slate-200 pt-4 space-y-2" data-testid="shop-manager">
        <h3 class="font-semibold text-slate-900">{{ t('support.am.one') }}</h3>
        <p v-if="referral.account_manager_id" class="text-slate-900 break-all">
          {{ referral.manager_email ?? referral.manager_name ?? '—' }}
          <span class="block text-sm text-slate-600">
            {{ referral.percent == null
              ? t('support.am.shopRateFollows', { percent: String(Number(referral.effective_percent ?? 0)) })
              : t('support.am.shopRateOwn', { percent: String(Number(referral.effective_percent ?? 0)) }) }}
          </span>
        </p>
        <p v-else class="text-slate-700">{{ t('support.am.shopNone') }}</p>
        <p v-if="referral.heard_from" class="text-sm text-slate-700">{{ t('support.am.theySaid') }} <strong class="break-words">{{ referral.heard_from }}</strong></p>
        <button v-if="!assigning" type="button" class="text-sm text-brand-800 underline min-h-11" @click="startAssign">
          {{ referral.account_manager_id ? t('support.am.change') : t('support.am.assign') }}
        </button>
        <form v-else class="space-y-2" novalidate @submit.prevent="saveAssign">
          <AppSelect v-model="pickManager" :label="t('support.am.manager')" :options="managerOptions" />
          <AppInput v-if="pickManager" v-model="pickRate" :label="t('support.am.shopRate')" :hint="t('support.am.shopRateHint')" inputmode="decimal" :maxlength="5" />
          <AppInput v-model="pickReason" :label="t('support.am.reason')" :maxlength="200" required />
          <p class="text-sm text-slate-600">{{ t('support.am.futureOnly') }}</p>
          <AppAlert v-if="assignError" kind="error">{{ assignError }}</AppAlert>
          <div class="flex gap-2">
            <AppButton type="submit" :loading="busy === 'assign'">{{ t('app.save') }}</AppButton>
            <AppButton type="button" variant="ghost" @click="assigning = false">{{ t('app.cancel') }}</AppButton>
          </div>
        </form>
      </div>

      <div v-if="business.can('suspend_shops')" class="border-t border-slate-200 pt-4 space-y-3">
        <AppButton v-if="!suspending" type="button" variant="secondary" @click="suspending = true">
          {{ shop.status === 'suspended' ? t('support.reactivate') : t('support.suspend') }}
        </AppButton>
        <form v-else class="space-y-2" novalidate @submit.prevent="confirmStatus">
          <AppInput v-model="reason" :label="t('support.reason')" required />
          <AppAlert v-if="reasonError" kind="error">{{ reasonError }}</AppAlert>
          <div class="flex gap-2">
            <AppButton type="submit" :variant="shop.status === 'suspended' ? 'primary' : 'danger'" :loading="busy === 'status'">
              {{ shop.status === 'suspended' ? t('support.reactivate') : t('support.suspend') }}
            </AppButton>
            <AppButton type="button" variant="ghost" @click="suspending = false">{{ t('app.cancel') }}</AppButton>
          </div>
        </form>
      </div>

      <DeleteShop v-if="business.superAdmin" :shop="shop" @deleted="emit('deleted', $event)" />
    </div>
  </div>
</template>
