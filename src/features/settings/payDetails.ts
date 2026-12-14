import type { PayDetails } from '@/features/settings/api'
import { isPhone } from '@/utils/safe'

export const EMPTY_PAY_DETAILS: PayDetails = {
  bank_name: null,
  account_name: null,
  account_number: null,
  bank_branch: null,
  momo_number: null,
  momo_name: null,
}

/** Trimmed, with blank fields as null and runs of spaces in the account number made single. */
export function tidyPayDetails(form: Record<keyof PayDetails, string | null>): PayDetails {
  const tidy = (v: string | null) => {
    const s = (v ?? '').trim()
    return s === '' ? null : s
  }
  const number = tidy(form.account_number)
  return {
    bank_name: tidy(form.bank_name),
    account_name: tidy(form.account_name),
    account_number: number === null ? null : number.replace(/\s+/g, ' '),
    bank_branch: tidy(form.bank_branch),
    momo_number: tidy(form.momo_number),
    momo_name: tidy(form.momo_name),
  }
}

const ACCOUNT_NUMBER = /^[0-9A-Za-z][0-9A-Za-z -]{2,32}[0-9A-Za-z]$/

/** The same rules as rpc_set_pay_details, so a person hears what is wrong before anything is sent. Null when fine. */
export function payDetailsProblem(d: PayDetails): string | null {
  const anyBank = d.bank_name !== null || d.account_name !== null || d.account_number !== null || d.bank_branch !== null
  if (anyBank && (d.bank_name === null || d.account_name === null || d.account_number === null)) {
    return 'payDetails.bankIncomplete'
  }
  if (d.account_number !== null && !ACCOUNT_NUMBER.test(d.account_number)) return 'payDetails.numberInvalid'
  if (d.momo_name !== null && d.momo_number === null) return 'payDetails.momoNeedsNumber'
  if (d.momo_number !== null && !isPhone(d.momo_number)) return 'payDetails.momoInvalid'
  return null
}
