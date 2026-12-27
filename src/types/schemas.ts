import { z } from 'zod'
import { linesTotal, MAX_LINE_NAME, MAX_LINES, MAX_QUANTITY } from '@/features/sales/lines'

/**
 * Client-side mirrors of the rpc_* arguments. Amounts are bigint minor units (ADR-001).
 * The database re-checks every rule; these schemas fail fast before a request is sent.
 */

const clientOperationId = z.uuid()
const businessId = z.uuid()
const occurredAt = z.string().min(1)
const positiveMinor = z.bigint().positive()
const description = z.string().max(240).nullable()
const note = z.string().max(1000).nullable()

export const SaleInput = z
  .object({
    clientOperationId,
    businessId,
    occurredAt,
    amountMinor: positiveMinor,
    receivedMinor: z.bigint().nonnegative(),
    moneyAccountId: z.uuid().nullable(),
    contactId: z.uuid().nullable(),
    categoryId: z.uuid().nullable(),
    description,
    note,
    /** Stock items this sale takes off the shelf (the Stock tool). Left out when there are none. */
    items: z
      .array(z.object({ id: z.uuid(), quantity: z.number().positive().max(1_000_000) }))
      .max(50)
      .optional(),
    /** Optional dispensary reference tag when the Pharmacy feature is on. */
    prescriptionRef: z.string().max(60).nullable().optional(),
    /** What was sold, line by line (ADR-018). When present the lines add up to amountMinor. */
    lines: z
      .array(
        z.object({
          name: z.string().trim().min(1).max(MAX_LINE_NAME),
          quantity: z.number().positive().max(MAX_QUANTITY),
          unitPriceMinor: positiveMinor,
          stockItemId: z.uuid().nullable().optional(),
        }),
      )
      .max(MAX_LINES)
      .optional(),
    /** One discount on the whole sale (Azaria Premium): the money off and the percent when typed as one. */
    discount: z
      .object({ minor: positiveMinor, percent: z.number().gt(0).lt(100).nullable() })
      .nullable()
      .optional(),
  })
  .refine((value) => !value.lines?.length || linesTotal(value.lines) === value.amountMinor + (value.discount?.minor ?? 0n), {
    path: ['lines'],
  })
  .refine((value) => value.receivedMinor <= value.amountMinor, { path: ['receivedMinor'] })
  .refine((value) => value.receivedMinor === value.amountMinor || value.contactId !== null, {
    path: ['contactId'],
  })
  .refine((value) => value.receivedMinor === 0n || value.moneyAccountId !== null, {
    path: ['moneyAccountId'],
  })

export const ExpenseInput = z
  .object({
    clientOperationId,
    businessId,
    occurredAt,
    amountMinor: positiveMinor,
    moneyAccountId: z.uuid(),
    categoryId: z.uuid(),
    /** Optional supplier/payee connected to this spending entry. */
    supplierId: z.uuid().nullable().optional(),
    description,
    note,
    /** What was bought, line by line (ADR-018). When present the lines add up to amountMinor. */
    lines: z
      .array(
        z.object({
          name: z.string().trim().min(1).max(MAX_LINE_NAME),
          quantity: z.number().positive().max(MAX_QUANTITY),
          unitPriceMinor: positiveMinor,
          stockItemId: z.uuid().nullable().optional(),
        }),
      )
      .max(MAX_LINES)
      .optional(),
  })
  .refine((value) => !value.lines?.length || linesTotal(value.lines) === value.amountMinor, { path: ['lines'] })

export const CollectionInput = z.object({
  clientOperationId,
  businessId,
  occurredAt,
  contactId: z.uuid(),
  amountMinor: positiveMinor,
  moneyAccountId: z.uuid(),
  note,
})

export const TransferInput = z
  .object({
    clientOperationId,
    businessId,
    occurredAt,
    fromAccountId: z.uuid(),
    toAccountId: z.uuid(),
    amountMinor: positiveMinor,
    note,
  })
  .refine((value) => value.fromAccountId !== value.toAccountId, { path: ['toAccountId'] })

export const OwnerMovementInput = z.object({
  clientOperationId,
  businessId,
  occurredAt,
  amountMinor: positiveMinor,
  moneyAccountId: z.uuid(),
  direction: z.enum(['contribution', 'withdrawal']),
  note,
})

export type SaleInput = z.infer<typeof SaleInput>
export type ExpenseInput = z.infer<typeof ExpenseInput>
export type CollectionInput = z.infer<typeof CollectionInput>
export type TransferInput = z.infer<typeof TransferInput>
export type OwnerMovementInput = z.infer<typeof OwnerMovementInput>
