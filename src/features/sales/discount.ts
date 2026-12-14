/**
 * One discount on a whole sale (Azaria Premium). The books keep the amount to pay; the discount
 * is kept beside the sale. The same rules as rpc_create_sale_with_items:
 * - money off is above 0 and below the subtotal;
 * - a percent is 0.01 to 99.99 with two decimals at most, and the money off is
 *   round(subtotal × percent / 100), half away from zero.
 */
export type DiscountKind = 'amount' | 'percent'

export interface DiscountEntry {
  kind: DiscountKind
  /** The money typed off, for kind 'amount'. */
  amountMinor: bigint | null
  /** The percent as typed, for kind 'percent', e.g. "10" or "7.5". */
  percentText: string
}

/** What is sent with the sale. */
export interface SaleDiscountInput {
  minor: bigint
  percent: number | null
}

const PERCENT = /^\d{1,2}([.,]\d{1,2})?$/

/** The percent typed, as hundredths (10 → 1000, 7.5 → 750), or null when it is not 0.01 to 99.99. */
export function percentHundredths(text: string): number | null {
  const clean = text.trim()
  if (!PERCENT.test(clean)) return null
  const hundredths = Math.round(Number(clean.replace(',', '.')) * 100)
  return hundredths >= 1 && hundredths <= 9999 ? hundredths : null
}

/** The money off a subtotal at a percent given in hundredths, rounded half away from zero. */
export function percentOff(subtotalMinor: bigint, hundredths: number): bigint {
  return (subtotalMinor * BigInt(hundredths) + 5000n) / 10000n
}

/** The money off, or null while the entry is not a usable discount yet. */
export function discountMinor(subtotalMinor: bigint | null, entry: DiscountEntry | null): bigint | null {
  if (!entry || subtotalMinor === null || subtotalMinor <= 0n) return null
  if (entry.kind === 'amount') return entry.amountMinor
  const hundredths = percentHundredths(entry.percentText)
  return hundredths === null ? null : percentOff(subtotalMinor, hundredths)
}

/** What is wrong with the discount, as an i18n key, or null when it can be saved. */
export function discountProblem(subtotalMinor: bigint | null, entry: DiscountEntry | null): string | null {
  if (!entry) return null
  if (entry.kind === 'percent' && percentHundredths(entry.percentText) === null) return 'sale.discount.percentInvalid'
  const off = discountMinor(subtotalMinor, entry)
  if (off === null || off <= 0n) return 'sale.discount.invalid'
  if (subtotalMinor !== null && off >= subtotalMinor) return 'sale.discount.tooBig'
  return null
}

/** The discount to send with the sale, or null for none. Call only when discountProblem is null. */
export function discountForSale(subtotalMinor: bigint | null, entry: DiscountEntry | null): SaleDiscountInput | null {
  const off = discountMinor(subtotalMinor, entry)
  if (!entry || off === null || off <= 0n) return null
  const hundredths = entry.kind === 'percent' ? percentHundredths(entry.percentText) : null
  return { minor: off, percent: hundredths === null ? null : hundredths / 100 }
}
