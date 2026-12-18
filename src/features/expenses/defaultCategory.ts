import type { CatalogCategory } from '@/stores/catalog'

/** The category every shop is set up with for spending that fits nowhere else (create_business_core). */
export const OTHER_EXPENSE = 'Other expense'

/**
 * The category used when the person chooses none: "Other expense" for day-to-day spending, so it is never counted
 * as Rent just because Rent is first (owner, 2026-12-19). Lists without it (stock, sales) use their first one.
 */
export function defaultCategoryId(list: readonly CatalogCategory[]): string {
  return (list.find((c) => c.kind === 'operating_expense' && c.name === OTHER_EXPENSE) ?? list[0])?.id ?? ''
}
