/**
 * Item lines in easy mode (design `docs/superpowers/specs/2026-12-14-easy-mode-lines-design.md`).
 * The lines are the same `SaleLine` list the full form uses (ADR-018), changed by taps instead of typing:
 * + adds a stock item or one more of it, − takes one off and removes the line at none, and an "other
 * item" is a typed name with a price from the number pad. Counts move in whole pieces.
 */
import { MAX_LINE_NAME, MAX_LINES, MAX_QUANTITY, type SaleLine } from '@/features/sales/lines'

/** One more of a stock item, or a new line for it at `priceMinor`. `max` is what is left on the shelf; null when buying. */
export function addStockLine(
  lines: readonly SaleLine[],
  item: { id: string; name: string },
  priceMinor: bigint,
  max: number | null,
): SaleLine[] {
  const at = lines.findIndex((l) => l.stockItemId === item.id)
  if (at >= 0) return stepLine(lines, at, 1, max)
  if (lines.length >= MAX_LINES || (max !== null && max < 1) || priceMinor <= 0n) return [...lines]
  return [...lines, { name: item.name.slice(0, MAX_LINE_NAME), quantity: 1, unitPriceMinor: priceMinor, stockItemId: item.id }]
}

/** A line for something not in stock. Refused (list unchanged) without a name or a price. */
export function addOtherLine(lines: readonly SaleLine[], name: string, priceMinor: bigint): SaleLine[] {
  const clean = name.trim().slice(0, MAX_LINE_NAME)
  if (!clean || priceMinor <= 0n || lines.length >= MAX_LINES) return [...lines]
  return [...lines, { name: clean, quantity: 1, unitPriceMinor: priceMinor }]
}

/**
 * One more (`by` = 1) or one less (`by` = -1) of the line at `index`; at none the line goes.
 * A count typed on the full form (1.5) steps to whole pieces: up to 2, down to 1.
 */
export function stepLine(lines: readonly SaleLine[], index: number, by: 1 | -1, max: number | null = null): SaleLine[] {
  const line = lines[index]
  if (!line) return [...lines]
  const ceiling = Math.min(max ?? MAX_QUANTITY, MAX_QUANTITY)
  const next = by > 0 ? Math.floor(line.quantity) + 1 : Math.ceil(line.quantity) - 1
  if (next <= 0) return lines.filter((_, i) => i !== index)
  if (by > 0 && next > ceiling) return [...lines]
  return lines.map((l, i) => (i === index ? { ...l, quantity: next } : l))
}

/** How many of a stock item the sale holds now. */
export function countOf(lines: readonly SaleLine[], stockItemId: string): number {
  return lines.find((l) => l.stockItemId === stockItemId)?.quantity ?? 0
}
