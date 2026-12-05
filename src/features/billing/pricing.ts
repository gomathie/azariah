/** Small sums shown beside the Plus prices. Worked out from the listed prices, never typed in. */
import type { BillingProduct } from './api'

/** The price spread over the days it covers (30 a month), in minor units, rounded to the nearest. */
export function perDayMinor(product: Pick<BillingProduct, 'amount_minor' | 'months'>): bigint {
  const days = BigInt(Math.max(1, product.months) * 30)
  return (BigInt(product.amount_minor) + days / 2n) / days
}

/** What a longer period saves against paying month by month; 0 when there is no one-month price or no saving. */
export function savingMinor(product: Pick<BillingProduct, 'amount_minor' | 'months'>, products: Pick<BillingProduct, 'amount_minor' | 'months'>[]): bigint {
  const monthly = products.find((p) => p.months === 1)
  if (!monthly || product.months <= 1) return 0n
  const saving = BigInt(monthly.amount_minor) * BigInt(product.months) - BigInt(product.amount_minor)
  return saving > 0n ? saving : 0n
}
