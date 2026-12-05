import { amountInWords } from '@/utils/amountWords'
import { formatMoney } from '@/utils/money'

/** An amount as it should be said aloud: in words where we have them, else the written figure. */
export function moneyForSpeech(minor: bigint | number, currency: string, minorUnit: number, locale: string): string {
  return amountInWords(minor, currency, minorUnit, locale) ?? formatMoney(BigInt(minor), currency, locale)
}
