<script setup lang="ts">
/**
 * Account managers: who they are, what they earn, which shops named someone at set-up, and what
 * is ready to be paid. Only a superadmin reaches this; the database checks again on every call.
 */
import { computed, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppInput from '@/components/ui/AppInput.vue'
import AppSelect from '@/components/ui/AppSelect.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import {
  assignShop,
  cancelCommission,
  listAccountManagers,
  listPayouts,
  listUnassignedShops,
  markCommissionsPaid,
  parsePercent,
  saveAccountManager,
  saveCommissionSettings,
  setAccountManagerActive,
  type AccountManagerRow,
  type CommissionSettings,
  type PayoutGroup,
  type UnassignedShop,
} from '@/features/support/api'
import StatusPill from '@/features/support/ui/StatusPill.vue'
import { RpcError } from '@/lib/supabase/rpc'
import { dateLocale } from '@/utils/dates'
import { formatMoney, parseMoney, toMajorString } from '@/utils/money'

const { t, locale } = useI18n()

const managers = ref<AccountManagerRow[]>([])
const settings = ref<CommissionSettings | null>(null)
const unassigned = ref<UnassignedShop[]>([])
const payouts = ref<PayoutGroup[]>([])
const loading = ref(true)
const error = ref<string | null>(null)
const notice = ref<string | null>(null)
const busy = ref<string | null>(null)

// add a manager
const email = ref('')
const newRate = ref('')
const newCode = ref('')
const formError = ref<string | null>(null)
// change one manager's rate
const editing = ref<string | null>(null)
const editRate = ref('')
// the rules
const ruleRate = ref('')
const ruleDays = ref('')
const ruleMin = ref('')
const ruleMonths = ref('')
const rulesError = ref<string | null>(null)
// assigning and paying
const assignTo = ref<Record<string, string>>({})
const assignWhy = ref<Record<string, string>>({})
const references = ref<Record<string, string>>({})
const opened = ref<string | null>(null)

const message = (e: unknown) =>
  e instanceof RpcError
    ? e.code === 'AZ_NOT_FOUND'
      ? t('support.adminNotFound')
      : t(e.i18nKey)
    : navigator.onLine
      ? t('errors.generic')
      : t('errors.network')
const rate = (percent: number) => String(Number(percent))
const day = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { dateStyle: 'medium' }).format(new Date(iso))
const person = (row: { name: string | null; email: string | null }) => row.email ?? row.name ?? '—'
const groupKey = (group: PayoutGroup) => `${group.account_manager_id}:${group.currency_code}`
const activeManagers = computed(() => managers.value.filter((m) => m.active))
const managerOptions = computed(() => [
  { value: '', label: t('support.am.choose') },
  ...activeManagers.value.map((m) => ({ value: m.user_id, label: `${person(m)} (${m.code})` })),
])
const moneyLine = (row: AccountManagerRow) =>
  row.money.length
    ? row.money
        .map((m) =>
          t('support.am.moneyLine', {
            payable: formatMoney(m.payable_minor, m.currency_code),
            waiting: formatMoney(m.waiting_minor, m.currency_code),
            paid: formatMoney(m.paid_out_minor, m.currency_code),
          }),
        )
        .join(' · ')
    : t('support.am.nothingYet')

async function load() {
  error.value = null
  try {
    const [list, hints, pay] = await Promise.all([listAccountManagers(), listUnassignedShops(), listPayouts()])
    managers.value = list?.rows ?? []
    settings.value = list?.settings ?? null
    unassigned.value = hints
    payouts.value = pay?.groups ?? []
    if (settings.value) {
      ruleRate.value = rate(settings.value.default_percent)
      ruleDays.value = String(settings.value.hold_days)
      ruleMin.value = toMajorString(settings.value.min_payout_minor, 2)
      ruleMonths.value = settings.value.earning_months ? String(settings.value.earning_months) : ''
    }
  } catch (e) {
    error.value = message(e)
  } finally {
    loading.value = false
  }
}

/** Runs one change, shows what happened, and reads everything again so the figures are true. */
async function run(key: string, action: () => Promise<unknown>, done: string) {
  busy.value = key
  error.value = null
  notice.value = null
  try {
    await action()
    notice.value = done
    await load()
    return true
  } catch (e) {
    error.value = message(e)
    return false
  } finally {
    busy.value = null
  }
}

async function add() {
  formError.value = null
  const clean = email.value.trim()
  const percent = parsePercent(newRate.value)
  if (!/^\S+@\S+$/.test(clean)) {
    formError.value = t('support.adminEmailInvalid')
    return
  }
  if (percent === undefined) {
    formError.value = t('support.am.rateInvalid')
    return
  }
  const ok = await run('new', () => saveAccountManager(clean, percent, newCode.value.trim() || null), t('support.am.saved'))
  if (ok) {
    email.value = ''
    newRate.value = ''
    newCode.value = ''
  }
}

function startEdit(row: AccountManagerRow) {
  editing.value = row.user_id
  editRate.value = row.percent === null ? '' : rate(row.percent)
}

async function saveRate(row: AccountManagerRow) {
  const percent = parsePercent(editRate.value)
  if (percent === undefined || !row.email) {
    error.value = t('support.am.rateInvalid')
    return
  }
  if (await run(row.user_id, () => saveAccountManager(row.email as string, percent, null), t('support.am.saved'))) editing.value = null
}

async function toggle(row: AccountManagerRow, on: boolean) {
  if (!on && !window.confirm(t('support.am.confirmOff', { name: person(row) }))) return
  await run(row.user_id, () => setAccountManagerActive(row.user_id, on), on ? t('support.am.turnedOn') : t('support.am.turnedOff'))
}

async function saveRules() {
  rulesError.value = null
  const percent = parsePercent(ruleRate.value)
  const days = Number(ruleDays.value)
  const min = parseMoney(ruleMin.value, 2)
  // Empty means no limit; otherwise whole months from 1 to 120, the same rule the database keeps.
  const monthsText = ruleMonths.value.trim()
  const months = monthsText === '' ? null : Number(monthsText)
  const monthsOk = months === null || (/^\d+$/.test(monthsText) && months >= 1 && months <= 120)
  if (percent === undefined || percent === null || !Number.isInteger(days) || days < 0 || days > 90 || min === null || min < 0n || !monthsOk) {
    rulesError.value = t('support.am.rulesInvalid')
    return
  }
  if (!window.confirm(t('support.am.confirmRules'))) return
  await run('rules', () => saveCommissionSettings({ default_percent: percent, hold_days: days, min_payout_minor: Number(min), earning_months: months }), t('support.am.rulesSaved'))
}

const canAssign = (shop: UnassignedShop) => !!assignTo.value[shop.business_id] && (assignWhy.value[shop.business_id] ?? '').trim().length >= 3

async function assign(shop: UnassignedShop) {
  if (!canAssign(shop)) return
  await run(
    shop.business_id,
    () => assignShop(shop.business_id, assignTo.value[shop.business_id] ?? null, (assignWhy.value[shop.business_id] ?? '').trim()),
    t('support.am.assigned', { name: shop.name }),
  )
}

const canPay = (group: PayoutGroup) => (references.value[groupKey(group)] ?? '').trim().length >= 3

async function pay(group: PayoutGroup) {
  if (!canPay(group)) return
  const amount = formatMoney(group.total_minor, group.currency_code)
  if (!window.confirm(t('support.am.confirmPay', { amount, name: person(group) }))) return
  await run(
    groupKey(group),
    () => markCommissionsPaid(group.rows.map((r) => r.id), (references.value[groupKey(group)] ?? '').trim()),
    t('support.am.paid', { amount, name: person(group) }),
  )
}

async function cancel(id: string) {
  const reason = window.prompt(t('support.am.cancelWhy'))?.trim()
  if (!reason) return
  await run(id, () => cancelCommission(id, reason), t('support.am.cancelled'))
}

onMounted(() => void load())
</script>

<template>
  <div class="space-y-6">
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="notice" kind="success">{{ notice }}</AppAlert>
    <p v-if="loading" class="text-slate-600">{{ t('app.loading') }}</p>

    <!-- To pay -->
    <section class="space-y-2" aria-labelledby="am-pay">
      <h2 id="am-pay" class="text-lg font-semibold text-slate-900">{{ t('support.am.toPay') }}</h2>
      <p class="text-sm text-slate-600">{{ t('support.am.toPayHelp') }}</p>
      <p v-if="!payouts.length && !loading" class="rounded-xl border border-dashed border-slate-300 bg-white p-4 text-slate-700">{{ t('support.am.nothingToPay') }}</p>
      <ul v-else class="space-y-3">
        <li v-for="group in payouts" :key="groupKey(group)" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="payout-group">
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="font-semibold text-slate-900 break-all">{{ person(group) }}</p>
              <p class="text-sm text-slate-600">{{ t('support.am.payCount', { count: group.count }, group.count) }}</p>
            </div>
            <div class="text-right">
              <p class="text-xl font-semibold text-slate-900 tabular-nums">{{ formatMoney(group.total_minor, group.currency_code) }}</p>
              <StatusPill v-if="!group.above_minimum" tone="quiet">{{ t('support.am.belowMin') }}</StatusPill>
            </div>
          </div>
          <form class="flex flex-wrap items-end gap-2" novalidate @submit.prevent="pay(group)">
            <div class="flex-1 min-w-48">
              <AppInput v-model="references[groupKey(group)]" :label="t('support.am.reference')" :hint="t('support.am.referenceHint')" :maxlength="80" required />
            </div>
            <AppButton type="submit" :disabled="!canPay(group)" :loading="busy === groupKey(group)">{{ t('support.am.markPaid') }}</AppButton>
          </form>
          <button type="button" class="text-sm text-brand-800 underline min-h-11" :aria-expanded="opened === groupKey(group)" @click="opened = opened === groupKey(group) ? null : groupKey(group)">
            {{ opened === groupKey(group) ? t('support.am.hideRows') : t('support.am.showRows') }}
          </button>
          <ul v-if="opened === groupKey(group)" class="divide-y divide-slate-200 border-t border-slate-200">
            <li v-for="row in group.rows" :key="row.id" class="py-2 flex flex-wrap items-center justify-between gap-2 text-sm">
              <span class="min-w-0 break-words text-slate-900">
                {{ row.shop_name }} · {{ day(row.created_at) }} ·
                {{ t('partner.shareOf', { percent: rate(row.percent), amount: formatMoney(row.base_amount_minor, group.currency_code) }) }}
              </span>
              <span class="flex items-center gap-3">
                <span class="font-semibold tabular-nums">{{ formatMoney(row.amount_minor, group.currency_code) }}</span>
                <button type="button" class="text-red-700 underline min-h-11" :disabled="busy === row.id" @click="cancel(row.id)">{{ t('support.am.cancel') }}</button>
              </span>
            </li>
          </ul>
        </li>
      </ul>
    </section>

    <!-- Shops that named someone -->
    <section v-if="unassigned.length" class="space-y-2" aria-labelledby="am-hints">
      <h2 id="am-hints" class="text-lg font-semibold text-slate-900">{{ t('support.am.hints') }}</h2>
      <p class="text-sm text-slate-600">{{ t('support.am.hintsHelp') }}</p>
      <ul class="space-y-3">
        <li v-for="shop in unassigned" :key="shop.business_id" class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" data-testid="unassigned-shop">
          <div>
            <p class="font-semibold text-slate-900 break-words">{{ shop.name }}</p>
            <p class="text-sm text-slate-600 break-all">{{ shop.owner_email ?? '—' }}<template v-if="shop.shop_phone"> · {{ shop.shop_phone }}</template> · {{ day(shop.created_at) }}</p>
            <p class="mt-1 text-slate-900">{{ t('support.am.theySaid') }} <strong class="break-words">{{ shop.heard_from }}</strong></p>
          </div>
          <form class="grid gap-2 md:grid-cols-[1fr_1fr_auto] md:items-end" novalidate @submit.prevent="assign(shop)">
            <AppSelect v-model="assignTo[shop.business_id]" :label="t('support.am.manager')" :options="managerOptions" />
            <AppInput v-model="assignWhy[shop.business_id]" :label="t('support.am.reason')" :maxlength="200" required />
            <AppButton type="submit" :disabled="!canAssign(shop)" :loading="busy === shop.business_id">{{ t('support.am.assign') }}</AppButton>
          </form>
        </li>
      </ul>
    </section>

    <!-- Managers -->
    <section class="space-y-2" aria-labelledby="am-list">
      <h2 id="am-list" class="text-lg font-semibold text-slate-900">{{ t('support.managers') }}</h2>
      <p v-if="!managers.length && !loading" class="rounded-xl border border-dashed border-slate-300 bg-white p-4 text-slate-700">{{ t('support.am.none') }}</p>
      <ul v-else class="space-y-3">
        <li v-for="row in managers" :key="row.user_id" class="rounded-xl border border-slate-200 bg-white p-4 space-y-2" data-testid="manager-row">
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div class="min-w-0">
              <p class="font-semibold text-slate-900 break-all">{{ person(row) }}</p>
              <p class="text-sm text-slate-600">
                {{ t('support.am.codeIs', { code: row.code }) }} ·
                <span data-testid="manager-rate">{{ row.percent === null ? t('support.am.rateDefault', { percent: rate(row.effective_percent) }) : t('support.am.rateOwn', { percent: rate(row.effective_percent) }) }}</span>
                · {{ t('support.am.shopCount', { count: row.shop_count }, row.shop_count) }}
              </p>
              <p class="text-sm text-slate-700">{{ moneyLine(row) }}</p>
            </div>
            <AppSwitch
              :model-value="row.active"
              :label="t('support.am.activeSwitch', { name: person(row) })"
              :state-text="row.active ? t('support.am.on') : t('support.am.off')"
              @toggle="toggle(row, $event)"
            />
          </div>
          <form v-if="editing === row.user_id" class="flex flex-wrap items-end gap-2" novalidate @submit.prevent="saveRate(row)">
            <div class="w-40"><AppInput v-model="editRate" :label="t('support.am.rate')" :hint="t('support.am.rateHint')" inputmode="decimal" :maxlength="5" /></div>
            <AppButton type="submit" :loading="busy === row.user_id">{{ t('app.save') }}</AppButton>
            <AppButton type="button" variant="ghost" @click="editing = null">{{ t('app.cancel') }}</AppButton>
          </form>
          <button v-else type="button" class="text-sm text-brand-800 underline min-h-11" @click="startEdit(row)">{{ t('support.am.changeRate') }}</button>
        </li>
      </ul>

      <form class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" novalidate @submit.prevent="add">
        <h3 class="font-semibold text-slate-900">{{ t('support.am.add') }}</h3>
        <AppInput v-model="email" :label="t('support.adminEmail')" :hint="t('support.adminEmailHint')" type="email" autocomplete="off" required :maxlength="320" />
        <div class="grid gap-3 md:grid-cols-2">
          <AppInput v-model="newRate" :label="t('support.am.rate')" :hint="t('support.am.rateHint')" inputmode="decimal" :maxlength="5" />
          <AppInput v-model="newCode" :label="t('support.am.code')" :hint="t('support.am.codeHint')" autocomplete="off" :maxlength="12" />
        </div>
        <AppAlert v-if="formError" kind="error">{{ formError }}</AppAlert>
        <AppButton type="submit" :loading="busy === 'new'">{{ t('support.am.add') }}</AppButton>
      </form>
    </section>

    <!-- The rules -->
    <section v-if="settings" class="space-y-2" aria-labelledby="am-rules">
      <h2 id="am-rules" class="text-lg font-semibold text-slate-900">{{ t('support.am.rules') }}</h2>
      <form class="rounded-xl border border-slate-200 bg-white p-4 space-y-3" novalidate @submit.prevent="saveRules">
        <div class="grid gap-3 md:grid-cols-2">
          <AppInput v-model="ruleRate" :label="t('support.am.defaultRate')" :hint="t('support.am.defaultRateHint')" inputmode="decimal" :maxlength="5" required />
          <AppInput v-model="ruleDays" :label="t('support.am.holdDays')" :hint="t('support.am.holdDaysHint')" inputmode="numeric" :maxlength="2" required />
          <AppInput v-model="ruleMin" :label="t('support.am.minPayout')" :hint="t('support.am.minPayoutHint')" inputmode="decimal" :maxlength="12" required />
          <AppInput v-model="ruleMonths" :label="t('support.am.earningMonths')" :hint="t('support.am.earningMonthsHint')" inputmode="numeric" :maxlength="3" data-testid="am-earning-months" />
        </div>
        <AppAlert v-if="rulesError" kind="error">{{ rulesError }}</AppAlert>
        <AppButton type="submit" variant="secondary" :loading="busy === 'rules'">{{ t('app.save') }}</AppButton>
      </form>
    </section>
  </div>
</template>
