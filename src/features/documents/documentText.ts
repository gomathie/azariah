import type { ShopDocument } from '@/features/documents/api'

/*
 * Small helpers shared by the document screens and the PDF. Kept apart from pdf.ts so a screen
 * that only needs these (the provisional receipt, often opened with no network) does not have to
 * load the PDF library.
 */

/**
 * What the stamp says. It comes from the document's own figures, never assumed:
 * an invoice the customer has not paid must not say "paid".
 */
export function paymentState(paper: Pick<ShopDocument, 'status' | 'received_minor' | 'outstanding_minor'>) {
  if (paper.status === 'void') return 'cancelled' as const
  if (paper.outstanding_minor <= 0) return 'paid' as const
  if (paper.received_minor > 0) return 'part' as const
  return 'unpaid' as const
}

/** Two letters for the shop's badge: "Sunrise Mini Mart" → "SM", "Adom" → "AD". */
export function shopInitials(name: string): string {
  const words = name
    .normalize('NFKC')
    .split(/\s+/)
    .map((word) => word.replace(/[^\p{L}\p{N}]/gu, ''))
    .filter(Boolean)
  const first = words[0]
  if (!first) return '?'
  const second = words[1]
  const letters = second ? [[...first][0], [...second][0]] : [...first].slice(0, 2)
  return letters.join('').toUpperCase()
}
