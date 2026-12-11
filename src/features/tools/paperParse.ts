/**
 * Turns OCR text into a draft sale or expense. Guess only: the person must check every figure.
 * Amounts are returned in minor units for a currency with the given minor unit (usually 2).
 */

export type PaperDraftKind = 'sale' | 'expense'

export interface PaperDraftGuess {
  kind: PaperDraftKind
  amountMinor: bigint | null
  description: string | null
  confidence: 'none' | 'low' | 'some'
}

const EXPENSE_WORDS =
  /\b(expense|spent|spend|rent|fuel|airtime|transport|bought|purchase|stock|salary|wage|bill|receipt for|dépense|loyer|carburant|achat)\b/i
const SALE_WORDS = /\b(sale|sold|sell|invoice|customer paid|vente|vendu|facture)\b/i

/** Pull money-like numbers from OCR text. "1,250.50", "GHS 40", "40.00". */
export function moneyCandidates(text: string, minorUnit: number): bigint[] {
  const found: bigint[] = []
  const re = /(?:GH[S₵]?|USD|NGN|KES|XOF|XAF|€|\$)?\s*(\d{1,3}(?:[ ,]\d{3})*(?:[.,]\d{1,4})?|\d+[.,]\d{1,4}|\d+)/gi
  for (const match of text.matchAll(re)) {
    const raw = match[1]
    if (!raw) continue
    const normalised = raw.replace(/\s/g, '').replace(/,/g, (m, offset, whole) => {
      // Trailing ,xx is a decimal in FR-style; mid-string commas are thousands.
      const after = whole.slice(offset + 1)
      return /^\d{1,4}$/.test(after) && !after.includes(',') && !after.includes('.') ? '.' : ''
    })
    const parts = normalised.split('.')
    if (parts.length > 2) continue
    const intPart = (parts[0] ?? '0').replace(/\D/g, '') || '0'
    let frac = (parts[1] ?? '').replace(/\D/g, '')
    if (frac.length > minorUnit) frac = frac.slice(0, minorUnit)
    frac = frac.padEnd(minorUnit, '0')
    try {
      const value = BigInt(intPart + (minorUnit > 0 ? frac : ''))
      if (value > 0n) found.push(value)
    } catch {
      // skip
    }
  }
  return found
}

export function guessFromOcr(text: string, minorUnit = 2): PaperDraftGuess {
  const cleaned = text.replace(/\s+/g, ' ').trim()
  if (!cleaned) {
    return { kind: 'expense', amountMinor: null, description: null, confidence: 'none' }
  }

  const amounts = moneyCandidates(cleaned, minorUnit)
  const amountMinor = amounts.length > 0 ? amounts.reduce((a, b) => (a > b ? a : b)) : null

  let kind: PaperDraftKind = 'expense'
  if (SALE_WORDS.test(cleaned) && !EXPENSE_WORDS.test(cleaned)) kind = 'sale'
  else if (EXPENSE_WORDS.test(cleaned)) kind = 'expense'
  else if (/\binvoice\b|\bfacture\b/i.test(cleaned)) kind = 'sale'

  const lines = cleaned
    .split(/\n| {2,}/)
    .map((l) => l.trim())
    .filter((l) => l.length >= 3 && !/^\d+([.,]\d+)?$/.test(l))
  const description = lines[0]?.slice(0, 240) || null

  const confidence =
    amountMinor === null ? 'none' : amounts.length === 1 && (SALE_WORDS.test(cleaned) || EXPENSE_WORDS.test(cleaned))
      ? 'some'
      : 'low'

  return { kind, amountMinor, description, confidence }
}
