import { describe, expect, it } from 'vitest'
import { payDetailsProblem, tidyPayDetails } from '@/features/settings/payDetails'

const blank = { bank_name: '', account_name: '', account_number: '', bank_branch: '', momo_number: '', momo_name: '' }

describe('How customers pay you: the checks before saving', () => {
  it('trims, turns blanks into nothing, and makes spaces in the account number single', () => {
    expect(tidyPayDetails({ ...blank, bank_name: ' GCB ', account_number: '1234   5678 ' })).toMatchObject({
      bank_name: 'GCB',
      account_number: '1234 5678',
      account_name: null,
      momo_number: null,
    })
  })

  it('accepts all empty, a whole bank, or Mobile Money alone', () => {
    expect(payDetailsProblem(tidyPayDetails(blank))).toBeNull()
    expect(payDetailsProblem(tidyPayDetails({ ...blank, bank_name: 'GCB', account_name: 'Ama', account_number: '1234' }))).toBeNull()
    expect(payDetailsProblem(tidyPayDetails({ ...blank, momo_number: '024 123 4567' }))).toBeNull()
  })

  it('asks for the whole bank, a real account number and a Mobile Money number', () => {
    expect(payDetailsProblem(tidyPayDetails({ ...blank, bank_name: 'GCB' }))).toBe('payDetails.bankIncomplete')
    expect(payDetailsProblem(tidyPayDetails({ ...blank, bank_branch: 'Accra' }))).toBe('payDetails.bankIncomplete')
    expect(payDetailsProblem(tidyPayDetails({ ...blank, bank_name: 'GCB', account_name: 'Ama', account_number: '12' }))).toBe(
      'payDetails.numberInvalid',
    )
    expect(payDetailsProblem(tidyPayDetails({ ...blank, momo_name: 'Ama' }))).toBe('payDetails.momoNeedsNumber')
    expect(payDetailsProblem(tidyPayDetails({ ...blank, momo_number: 'call me' }))).toBe('payDetails.momoInvalid')
  })
})
