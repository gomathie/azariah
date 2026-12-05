import { describe, expect, it } from 'vitest'
import { splitPayment } from '../loanMath'

describe('splitPayment', () => {
  it('takes the interest out and puts the rest against the loan', () => {
    expect(splitPayment(30000n, 5000n, 100000n)).toEqual({ reduces: 25000n, interest: 5000n, error: null })
  })

  it('treats a missing interest as none', () => {
    expect(splitPayment(30000n, null, 100000n)).toEqual({ reduces: 30000n, interest: 0n, error: null })
  })

  it('allows a payment that is only interest', () => {
    expect(splitPayment(2000n, 2000n, 100000n)).toEqual({ reduces: 0n, interest: 2000n, error: null })
  })

  it('refuses interest larger than the payment', () => {
    expect(splitPayment(2000n, 3000n, 100000n).error).toBe('interest')
  })

  it('refuses a payment that takes off more than is owed', () => {
    expect(splitPayment(75001n, 0n, 75000n).error).toBe('tooMuch')
  })

  it('allows paying the loan off exactly, with interest on top', () => {
    expect(splitPayment(80000n, 5000n, 75000n)).toEqual({ reduces: 75000n, interest: 5000n, error: null })
  })

  it('gives zeros and no error while nothing is typed', () => {
    expect(splitPayment(null, null, 100000n)).toEqual({ reduces: 0n, interest: 0n, error: null })
  })
})
