import { describe, expect, it } from 'vitest'
import { composeSms, formatSmsMoney, SMS_PART } from '../../../../supabase/functions/_shared/smsText'

const link = 'https://azariabooks.com/c/AbCdEfGhIjKlMnOpQrStUv'

describe('composeSms', () => {
  it('fits one SMS with the Mobile Money number in English', () => {
    const text = composeSms({ lang: 'en', name: 'Kofi', amount: 'GHS 50.00', shop: 'Sunrise Mini Mart', link, momoNumber: '0241234567' })
    expect(text).toBe(`Hello Kofi, you owe Sunrise Mini Mart GHS 50.00. Pay by MoMo to 0241234567. See: ${link}`)
    expect(text.length).toBeLessThanOrEqual(SMS_PART)
  })

  it('drops the Mobile Money line first when the text is too long', () => {
    const shop = 'A very long shop name that goes on and on for a while'
    const text = composeSms({ lang: 'en', name: 'Kofi Mensah Junior', amount: 'GHS 1,250.00', shop, link, momoNumber: '0241234567' })
    expect(text).not.toContain('MoMo')
    expect(text).toContain(link)
    expect(text).toContain('GHS 1,250.00')
  })

  it('writes French for French', () => {
    const text = composeSms({ lang: 'fr', name: 'Awa', amount: 'GHS 20.00', shop: 'Chez Awa', link, momoNumber: null })
    expect(text).toBe(`Bonjour Awa, vous devez GHS 20.00 à Chez Awa. Voir : ${link}`)
  })

  it('falls back to English for Twi', () => {
    const text = composeSms({ lang: 'tw', name: 'Ama', amount: 'GHS 5.00', shop: 'Shop', link })
    expect(text.startsWith('Hello Ama')).toBe(true)
  })

  it('always keeps the amount and the link, even with very long names', () => {
    const text = composeSms({ lang: 'en', name: 'N'.repeat(60), amount: 'GHS 9.00', shop: 'S'.repeat(120), link })
    expect(text).toContain('GHS 9.00')
    expect(text).toContain(link)
    expect(text.length).toBeLessThanOrEqual(SMS_PART)
  })
})

describe('formatSmsMoney', () => {
  it('formats minor units with the currency code', () => {
    expect(formatSmsMoney(125000, 'GHS')).toBe('GHS 1,250.00')
    expect(formatSmsMoney(5, 'GHS')).toBe('GHS 0.05')
    expect(formatSmsMoney(1500, 'XOF')).toBe('XOF 1,500')
  })
})
