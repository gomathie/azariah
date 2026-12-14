/**
 * Item lines on a sale (ADR-018): what was sold, how many, and the price of one.
 * The database works out each line amount as round(quantity x price) and refuses lines that do not
 * add up to the sale amount; these helpers give the same figures on screen before saving.
 */
export interface SaleLine {
  name: string
  /** How many; at most two decimals (1.5 kg). */
  quantity: number
  /** Price of one, in minor units (ADR-001). */
  unitPriceMinor: bigint
  /** Set when the line was picked from the Stock tool; the sale then takes it off the shelf. */
  stockItemId?: string | null
}

export const MAX_LINES = 50
export const MAX_LINE_NAME = 80
export const MAX_QUANTITY = 1_000_000

/** round(quantity x price), half away from zero, in whole integers so it matches Postgres exactly. */
export function lineMinor(quantity: number, unitPriceMinor: bigint): bigint {
  const hundredths = BigInt(Math.round(quantity * 100))
  return (hundredths * unitPriceMinor + 50n) / 100n
}

export function linesTotal(lines: readonly Pick<SaleLine, 'quantity' | 'unitPriceMinor'>[]): bigint {
  return lines.reduce((sum, line) => sum + lineMinor(line.quantity, line.unitPriceMinor), 0n)
}

/** A line the database will accept: a name, a quantity above zero with two decimals at most, a price. */
export function lineIsComplete(line: SaleLine): boolean {
  const name = line.name.trim()
  return (
    name.length > 0 &&
    name.length <= MAX_LINE_NAME &&
    Number.isFinite(line.quantity) &&
    line.quantity > 0 &&
    line.quantity <= MAX_QUANTITY &&
    Math.abs(line.quantity * 100 - Math.round(line.quantity * 100)) < 1e-6 &&
    line.unitPriceMinor > 0n
  )
}
