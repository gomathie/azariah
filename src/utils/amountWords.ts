/**
 * An amount of money in words, for reading aloud: 12050 pesewas is
 * "one hundred and twenty cedis and fifty pesewas". A phone's voice reads "GH₵120.50" badly
 * or not at all, so the listen button speaks these words instead of the figure.
 *
 * English and French only. Twi is spoken from recorded clips, which do not exist yet.
 */

const EN_ONES = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen']
const EN_TENS = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety']
const EN_SCALES = ['', 'thousand', 'million', 'billion', 'trillion']

function enBelowThousand(n: number): string {
  const parts: string[] = []
  const hundreds = Math.floor(n / 100)
  const rest = n % 100
  if (hundreds) parts.push(`${EN_ONES[hundreds]} hundred`)
  if (rest) {
    const small = rest < 20 ? EN_ONES[rest]! : EN_TENS[Math.floor(rest / 10)]! + (rest % 10 ? `-${EN_ONES[rest % 10]}` : '')
    parts.push(hundreds ? `and ${small}` : small)
  }
  return parts.join(' ')
}

function groups(n: bigint): number[] {
  const out: number[] = []
  let left = n
  while (left > 0n) {
    out.push(Number(left % 1000n))
    left /= 1000n
  }
  return out
}

function english(n: bigint): string {
  if (n === 0n) return 'zero'
  const g = groups(n)
  if (g.length > EN_SCALES.length) return n.toString()
  const parts: string[] = []
  for (let i = g.length - 1; i >= 0; i--) {
    const value = g[i]!
    if (!value) continue
    let words = enBelowThousand(value)
    // "one thousand and five", as people say it.
    if (i === 0 && g.length > 1 && value < 100) words = `and ${words}`
    parts.push(i ? `${words} ${EN_SCALES[i]}` : words)
  }
  return parts.join(' ')
}

const FR_ONES = ['zéro', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', 'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize', 'dix-sept', 'dix-huit', 'dix-neuf']
const FR_TENS = ['', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante']

function frBelowHundred(n: number): string {
  if (n < 20) return FR_ONES[n]!
  if (n < 70) {
    const ten = FR_TENS[Math.floor(n / 10)]!
    const one = n % 10
    return one === 0 ? ten : one === 1 ? `${ten} et un` : `${ten}-${FR_ONES[one]}`
  }
  if (n < 80) return n === 71 ? 'soixante et onze' : `soixante-${FR_ONES[n - 60]}`
  if (n === 80) return 'quatre-vingts'
  return `quatre-vingt-${FR_ONES[n - 80]}`
}

function frBelowThousand(n: number): string {
  const hundreds = Math.floor(n / 100)
  const rest = n % 100
  if (!hundreds) return frBelowHundred(rest)
  const head = hundreds === 1 ? 'cent' : `${FR_ONES[hundreds]} cent${rest ? '' : 's'}`
  return rest ? `${head} ${frBelowHundred(rest)}` : head
}

function french(n: bigint): string {
  if (n === 0n) return 'zéro'
  const g = groups(n)
  if (g.length > 4) return n.toString()
  const parts: string[] = []
  for (let i = g.length - 1; i >= 0; i--) {
    const value = g[i]!
    if (!value) continue
    if (i === 0) parts.push(frBelowThousand(value))
    else if (i === 1) parts.push(value === 1 ? 'mille' : `${frBelowThousand(value).replace(/cents$/, 'cent').replace(/vingts$/, 'vingt')} mille`)
    else {
      const name = i === 2 ? 'million' : 'milliard'
      parts.push(`${frBelowThousand(value)} ${name}${value > 1 ? 's' : ''}`)
    }
  }
  return parts.join(' ')
}

type Unit = [one: string, many: string]
/** Main and small unit names, as [one, many]. A currency not listed is read with its code. */
const UNITS: Record<'en' | 'fr', Record<string, [Unit, Unit | null]>> = {
  en: {
    GHS: [['cedi', 'cedis'], ['pesewa', 'pesewas']],
    NGN: [['naira', 'naira'], ['kobo', 'kobo']],
    KES: [['shilling', 'shillings'], ['cent', 'cents']],
    USD: [['dollar', 'dollars'], ['cent', 'cents']],
    XOF: [['franc', 'francs'], null],
    XAF: [['franc', 'francs'], null],
  },
  fr: {
    GHS: [['cedi', 'cedis'], ['pesewa', 'pesewas']],
    NGN: [['naira', 'nairas'], ['kobo', 'kobos']],
    KES: [['shilling', 'shillings'], ['cent', 'cents']],
    USD: [['dollar', 'dollars'], ['cent', 'cents']],
    XOF: [['franc', 'francs'], null],
    XAF: [['franc', 'francs'], null],
  },
}

/** Whole numbers in words. Negative numbers are not handled here; see amountInWords. */
export function numberInWords(n: bigint, locale: string): string {
  const value = n < 0n ? -n : n
  return locale.startsWith('fr') ? french(value) : english(value)
}

/**
 * The amount as a person would say it. `minor` is in the currency's smallest unit.
 * Returns null for a language that has no spoken numbers here (Twi).
 */
export function amountInWords(minor: bigint | number, currency: string, minorUnit: number, locale: string): string | null {
  const lang = locale.startsWith('fr') ? 'fr' : locale.startsWith('en') ? 'en' : null
  if (!lang) return null
  let value = BigInt(minor)
  const negative = value < 0n
  if (negative) value = -value
  const scale = 10n ** BigInt(Math.max(0, minorUnit))
  const whole = value / scale
  const small = value % scale
  const [main, sub] = UNITS[lang][currency] ?? [[currency, currency], null]
  const and = lang === 'fr' ? 'et' : 'and'
  const parts = [`${numberInWords(whole, lang)} ${whole === 1n ? main[0] : main[1]}`]
  if (small > 0n) {
    // Without a name for the small unit, say it as a plain number: "and fifty".
    parts.push(`${and} ${numberInWords(small, lang)}${sub ? ` ${small === 1n ? sub[0] : sub[1]}` : ''}`)
  }
  const text = parts.join(' ')
  return negative ? `${lang === 'fr' ? 'moins' : 'minus'} ${text}` : text
}
