import type { PayTo, ShopDocument } from '@/features/documents/api'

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

/**
 * How the money came, as one line: "Paid by cash", "Paid by cheque", "Paid through Mobile Money".
 * `paidInto` is the account name, or several joined by ", " when the money went to more than one.
 * Cash and cheque are known by the names Azaria gives them; any other account is named as it is.
 */
export function paidByKey(paidInto: string): { key: string; name?: string } {
  const name = paidInto.trim()
  const one = name.toLowerCase()
  if (one === 'cash') return { key: 'documents.paidByCash' }
  if (one === 'cheque') return { key: 'documents.paidByCheque' }
  return { key: 'documents.paidThrough', name }
}

/** Where to pay is printed only while an invoice still has money owed on it, and never on a cancelled one. */
export function showsPayTo(
  paper: Pick<ShopDocument, 'kind' | 'status' | 'outstanding_minor' | 'pay_to'>,
): paper is typeof paper & { pay_to: PayTo } {
  return (
    paper.kind === 'invoice' &&
    paper.status !== 'void' &&
    paper.outstanding_minor > 0 &&
    !!paper.pay_to &&
    (paper.pay_to.bank_name !== null || paper.pay_to.momo_number !== null)
  )
}

/**
 * The lines of the Pay to block, the same on the slip, the PDF and in WhatsApp:
 * "Bank: GCB Bank, Accra Central", "Account name: …", "Account number: …", "Mobile Money: 024 … (name)".
 */
export function payToLines(payTo: PayTo, t: (key: string) => string): string[] {
  const out: string[] = []
  if (payTo.bank_name) {
    out.push(`${t('documents.payBank')}: ${payTo.bank_name}${payTo.bank_branch ? `, ${payTo.bank_branch}` : ''}`)
    if (payTo.account_name) out.push(`${t('documents.payAccountName')}: ${payTo.account_name}`)
    if (payTo.account_number) out.push(`${t('documents.payAccountNumber')}: ${payTo.account_number}`)
  }
  if (payTo.momo_number) {
    out.push(`${t('documents.payMomo')}: ${payTo.momo_number}${payTo.momo_name ? ` (${payTo.momo_name})` : ''}`)
  }
  return out
}
