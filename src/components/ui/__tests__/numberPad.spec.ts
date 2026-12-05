import { describe, expect, it } from 'vitest'
import { padPress } from '../numberPad'

const type = (keys: string, minorUnit = 2) => keys.split(',').reduce((text, key) => padPress(text, key, minorUnit), '')

describe('number pad', () => {
  it('builds an amount key by key', () => {
    expect(type('1,2,0')).toBe('120')
    expect(type('1,2,.,5')).toBe('12.5')
  })
  it('allows one point and no more decimals than the currency has', () => {
    expect(type('1,.,.,5,0,9')).toBe('1.50')
    expect(type('1,.,5', 0)).toBe('15')
  })
  it('has no leading zeros, and a bare point starts with zero', () => {
    expect(type('0,5')).toBe('5')
    expect(type('0,0')).toBe('0')
    expect(type('.,5')).toBe('0.5')
  })
  it('rubs out the last key, and does nothing on an empty amount', () => {
    expect(type('1,2,back')).toBe('1')
    expect(type('back')).toBe('')
  })
  it('stops at twelve whole digits and ignores keys it does not know', () => {
    expect(type('1,2,3,4,5,6,7,8,9,0,1,2,3')).toBe('123456789012')
    expect(type('1,x,-')).toBe('1')
  })
})
