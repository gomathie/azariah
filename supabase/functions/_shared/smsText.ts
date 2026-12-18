// The words of a reminder SMS. Pure: used by the Edge Function `sms-send` to send, and by the app to show the
// same text before Send. Aims for one SMS part (160 characters): the Mobile Money line goes first, then the
// shop's and the customer's names are shortened. The amount and the link are always kept.

export const SMS_PART = 160

export interface SmsInput {
  lang: string
  name: string
  amount: string
  shop: string
  link: string
  momoNumber?: string | null
}

type Words = (v: { name: string; amount: string; shop: string; link: string; momo: string | null }) => string

const WORDS: Record<'en' | 'fr', Words> = {
  en: ({ name, amount, shop, link, momo }) =>
    `Hello ${name}, you owe ${shop} ${amount}.${momo ? ` Pay by MoMo to ${momo}.` : ''} See: ${link}`,
  fr: ({ name, amount, shop, link, momo }) =>
    `Bonjour ${name}, vous devez ${amount} à ${shop}.${momo ? ` MoMo : ${momo}.` : ''} Voir : ${link}`,
}

const clip = (text: string, max: number) => (text.length <= max ? text : `${text.slice(0, Math.max(1, max - 1)).trimEnd()}…`)

export function composeSms(input: SmsInput): string {
  const words = WORDS[input.lang === 'fr' ? 'fr' : 'en']
  const name = input.name.trim().replace(/\s+/g, ' ')
  const shop = input.shop.trim().replace(/\s+/g, ' ')
  const base = { name, shop, amount: input.amount, link: input.link }
  const momo = input.momoNumber?.trim() || null

  if (momo) {
    const full = words({ ...base, momo })
    if (full.length <= SMS_PART) return full
  }
  let text = words({ ...base, momo: null })
  if (text.length <= SMS_PART) return text

  // Shorten the shop's name, then the customer's, never below a few letters.
  const over = () => text.length - SMS_PART
  const shopShort = clip(shop, Math.max(12, shop.length - over()))
  text = words({ ...base, shop: shopShort, momo: null })
  if (text.length <= SMS_PART) return text
  const nameShort = clip(name, Math.max(8, name.length - over()))
  return words({ ...base, shop: shopShort, name: nameShort, momo: null })
}

const ZERO_DECIMALS = new Set(['XOF', 'XAF', 'UGX', 'RWF', 'BIF', 'GNF', 'DJF', 'KMF', 'JPY', 'KRW', 'VND', 'CLP', 'PYG', 'VUV', 'XPF'])

/** "GHS 1,250.00" from minor units. Plain digits, the same on every phone and on the server. */
export function formatSmsMoney(minor: number, currency: string): string {
  const decimals = ZERO_DECIMALS.has(currency) ? 0 : 2
  const negative = minor < 0
  const abs = Math.abs(Math.trunc(minor))
  const whole = Math.floor(abs / 10 ** decimals)
  const part = decimals ? `.${String(abs % 10 ** decimals).padStart(decimals, '0')}` : ''
  const grouped = String(whole).replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return `${currency} ${negative ? '-' : ''}${grouped}${part}`
}
