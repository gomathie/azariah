import { describe, expect, it } from 'vitest'
import { splitPayment } from '../api'

describe('splitting a payment that is more than the debt', () => {
  it('pays the debt and keeps the rest as a deposit', () => {
    expect(splitPayment(5000n, 3000n)).toEqual({ payMinor: 3000n, depositMinor: 2000n })
  })

  it('keeps everything as a deposit when nothing is owed', () => {
    expect(splitPayment(5000n, 0n)).toEqual({ payMinor: 0n, depositMinor: 5000n })
  })

  it('keeps nothing when the payment is the debt or less', () => {
    expect(splitPayment(3000n, 3000n)).toEqual({ payMinor: 3000n, depositMinor: 0n })
    expect(splitPayment(1000n, 3000n)).toEqual({ payMinor: 1000n, depositMinor: 0n })
  })

  it('never counts a balance below zero as a debt', () => {
    expect(splitPayment(1000n, -500n)).toEqual({ payMinor: 0n, depositMinor: 1000n })
  })
})
