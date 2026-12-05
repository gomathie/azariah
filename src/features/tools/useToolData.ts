import { computed, ref, watch, type Ref } from 'vue'
import { useI18n } from 'vue-i18n'
import { useBusinessStore } from '@/stores/business'
import { errorKey } from '@/utils/errorMessage'
import { minorUnitFor } from '@/utils/locales'
import { formatMoney } from '@/utils/money'

/** What every tool screen needs: its figures for the open shop, a plain error, and money in the shop's currency. */
export function useToolData<T>(fetch: (businessId: string) => Promise<T>) {
  const { t, locale } = useI18n()
  const business = useBusinessStore()
  const data = ref<T | null>(null) as Ref<T | null>
  const error = ref<string | null>(null)
  const loading = ref(false)

  const currency = computed(() => business.current?.currency_code ?? 'GHS')
  const minorUnit = computed(() => minorUnitFor(currency.value))
  const money = (minor: number | bigint) => formatMoney(BigInt(minor), currency.value, locale.value)
  const role = computed(() => business.current?.role ?? 'viewer')
  const manages = computed(() => role.value === 'owner' || role.value === 'manager')

  async function load() {
    const id = business.current?.id
    if (!id) return
    loading.value = true
    error.value = null
    try {
      data.value = await fetch(id)
    } catch (e) {
      error.value = t(errorKey(e))
    } finally {
      loading.value = false
    }
  }

  /** Runs one save, shows a plain error if it fails, and says whether it worked. */
  async function run(action: (businessId: string) => Promise<unknown>): Promise<boolean> {
    const id = business.current?.id
    if (!id) return false
    error.value = null
    try {
      await action(id)
      return true
    } catch (e) {
      error.value = t(errorKey(e))
      return false
    }
  }

  watch(() => business.current?.id, () => void load(), { immediate: true })

  return { data, error, loading, load, run, business, currency, minorUnit, money, role, manages }
}

/** "2026-12" as "December 2026" in the person's language. */
export function monthName(month: string, locale: string): string {
  const date = new Date(`${month}-15T12:00:00`)
  return Number.isNaN(date.getTime())
    ? month
    : new Intl.DateTimeFormat(locale, { month: 'long', year: 'numeric' }).format(date)
}

/** "2026-12-05" as "5 Dec 2026". */
export function dayName(iso: string, locale: string): string {
  const date = new Date(`${iso.slice(0, 10)}T12:00:00`)
  return Number.isNaN(date.getTime())
    ? iso
    : new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', year: 'numeric' }).format(date)
}

/** "2026-12-05" as "Saturday, 5 Dec": a day of the week just past is easier to place than a date. */
export function weekdayName(iso: string, locale: string): string {
  const date = new Date(`${iso.slice(0, 10)}T12:00:00`)
  return Number.isNaN(date.getTime())
    ? iso
    : new Intl.DateTimeFormat(locale, { weekday: 'long', day: 'numeric', month: 'short' }).format(date)
}
