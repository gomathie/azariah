export interface PaymentSplit {
  /** The part of the payment that comes off the loan. */
  reduces: bigint
  /** The part that is interest or charges, saved as spending. */
  interest: bigint
  error: 'interest' | 'tooMuch' | null
}

/**
 * How one payment back is shared between the loan and its interest. Only for the line the
 * person reads before saving; the database does the same sum again and has the final word.
 */
export function splitPayment(amount: bigint | null, interest: bigint | null, outstanding: bigint): PaymentSplit {
  const paid = amount ?? 0n
  const cost = interest ?? 0n
  if (cost > paid) return { reduces: 0n, interest: cost, error: paid > 0n ? 'interest' : null }
  const reduces = paid - cost
  return { reduces, interest: cost, error: reduces > outstanding ? 'tooMuch' : null }
}
