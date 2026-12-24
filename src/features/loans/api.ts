import { callRpc } from '@/lib/supabase/rpc'
import { minorForRpc } from '@/utils/money'

/** Money the shop borrowed. What is still to pay is worked out in the database, never here. */
export interface Loan {
  id: string
  lender_name: string
  principal_minor: number
  repaid_minor: number
  outstanding_minor: number
  taken_on: string
  note: string | null
}

export interface LoanList {
  total_outstanding_minor: number
  loans: Loan[]
}

export interface LoanPayment {
  transaction_id: string
  business_date: string
  principal_minor: number
  status: 'posted' | 'reversed'
}

export interface LoanDetail extends Loan {
  transaction_id: string
  payments: LoanPayment[]
}

export const listLoans = (businessId: string) => callRpc<LoanList>('rpc_list_loans', { p_business_id: businessId })

export const getLoan = (businessId: string, loanId: string) =>
  callRpc<LoanDetail>('rpc_get_loan', { p_business_id: businessId, p_loan_id: loanId })

/** A loan is not a sale. `accountId` null means the money was received before the shop used Azaria. */
export function recordLoan(input: {
  businessId: string
  amountMinor: bigint
  accountId: string | null
  lenderName: string
  note: string | null
  occurredAt?: string
}) {
  return callRpc<{ loan_id: string; transaction_id: string }>('rpc_record_loan', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: input.businessId,
    p_occurred_at: input.occurredAt ?? new Date().toISOString(),
    p_amount_minor: minorForRpc(input.amountMinor),
    p_money_account_id: input.accountId,
    p_lender_name: input.lenderName,
    p_note: input.note,
  })
}

/** `amountMinor` is all the money paid; `interestMinor` is the part of it that was interest or charges. */
export function recordLoanRepayment(input: {
  businessId: string
  loanId: string
  amountMinor: bigint
  interestMinor: bigint
  accountId: string
  note: string | null
  occurredAt?: string
}) {
  return callRpc<{ loan_id: string; outstanding_minor: number }>('rpc_record_loan_repayment', {
    p_client_operation_id: crypto.randomUUID(),
    p_business_id: input.businessId,
    p_loan_id: input.loanId,
    p_occurred_at: input.occurredAt ?? new Date().toISOString(),
    p_amount_minor: minorForRpc(input.amountMinor),
    p_interest_minor: minorForRpc(input.interestMinor),
    p_money_account_id: input.accountId,
    p_note: input.note,
  })
}
