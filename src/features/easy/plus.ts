import { computed, watch, type ComputedRef } from 'vue'
import { useBillingStore } from '@/stores/billing'
import { useBusinessStore } from '@/stores/business'

/**
 * Whether the shop that is open has Azaria Plus, for screens that switch an aid on or off.
 * The answer comes from the database (rpc_billing_status). The last answer is kept on the phone
 * so the aids keep working offline; it can never turn Plus on for longer than the database said.
 */

const KEY = (shopId: string) => `azaria.plus.${shopId}`
const GRACE_MS = 7 * 86_400_000
/** With no end date (payments are off for everyone) an offline phone trusts the answer this long. */
const OPEN_ENDED_MS = 30 * 86_400_000

export interface KnownPlus {
  has: boolean
  until: string | null
  at: string
}

export function rememberPlus(shopId: string, known: KnownPlus): void {
  try {
    localStorage.setItem(KEY(shopId), JSON.stringify(known))
  } catch {
    /* storage unavailable: the aids simply need a connection */
  }
}

/** What the phone last heard, if it can still be trusted at `now`. */
export function rememberedPlus(shopId: string, now: Date = new Date()): boolean {
  try {
    const known = JSON.parse(localStorage.getItem(KEY(shopId)) ?? 'null') as Partial<KnownPlus> | null
    if (!known || known.has !== true || typeof known.at !== 'string') return false
    const heard = new Date(known.at).getTime()
    if (!(heard <= now.getTime())) return false
    if (typeof known.until === 'string') return new Date(known.until).getTime() + GRACE_MS > now.getTime()
    return now.getTime() - heard < OPEN_ENDED_MS
  } catch {
    return false
  }
}

export function usePlus(): { hasPlus: ComputedRef<boolean>; plusOffered: ComputedRef<boolean> } {
  const billing = useBillingStore()
  const business = useBusinessStore()

  watch(
    () => business.current?.id,
    async (id) => {
      if (!id || billing.businessId === id) return
      try {
        const status = await billing.load(id)
        rememberPlus(id, { has: status.has_plus === true, until: status.plus_until, at: new Date().toISOString() })
      } catch {
        // Offline or the read failed: fall back to what the phone last heard.
      }
    },
    { immediate: true },
  )

  const hasPlus = computed(() => {
    const id = business.current?.id
    if (!id) return false
    if (billing.businessId === id && billing.status) return billing.status.has_plus === true
    return rememberedPlus(id)
  })
  /**
   * Whether to mention Azaria Plus at all: the shop has it, or it can be bought. A shop on the free plan
   * while payments are off has nothing to buy, so it sees no Plus screens or switches (owner, 2026-12-14).
   */
  const plusOffered = computed(() => {
    if (hasPlus.value) return true
    const id = business.current?.id
    return !!id && billing.businessId === id && billing.status?.payments_on === true
  })
  return { hasPlus, plusOffered }
}
