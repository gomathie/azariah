import { beforeEach, describe, expect, it } from 'vitest'
import { forgetAnswered, rememberUnanswered, resetOperationIdsForTests, withStableOperationId } from '../operationId'

const sale = (id: string, amount = 5000, at = '2026-12-05T10:00:00Z') => ({
  p_client_operation_id: id,
  p_business_id: 'shop-1',
  p_amount_minor: amount,
  p_occurred_at: at,
})

describe('a write that is tried again', () => {
  beforeEach(() => resetOperationIdsForTests())

  it('retry_reuses_id: the same entry after no answer carries the first id, so it is saved once', () => {
    rememberUnanswered('rpc_create_sale', sale('first'))
    expect(withStableOperationId('rpc_create_sale', sale('second')).p_client_operation_id).toBe('first')
  })

  it('a retry stamped a few seconds later is still the same entry', () => {
    rememberUnanswered('rpc_create_sale', sale('first'))
    const again = withStableOperationId('rpc_create_sale', sale('second', 5000, '2026-12-05T10:00:09Z'))
    expect(again.p_client_operation_id).toBe('first')
  })

  it('changed_values_new_id: a different amount, shop or function is a new entry', () => {
    rememberUnanswered('rpc_create_sale', sale('first'))
    expect(withStableOperationId('rpc_create_sale', sale('second', 6000)).p_client_operation_id).toBe('second')
    expect(withStableOperationId('rpc_record_expense', sale('second')).p_client_operation_id).toBe('second')
    expect(withStableOperationId('rpc_create_sale', { ...sale('second'), p_business_id: 'shop-2' }).p_client_operation_id).toBe('second')
  })

  it('answered_forgets: after the database answers, the same values again are a new entry', () => {
    rememberUnanswered('rpc_create_sale', sale('first'))
    forgetAnswered('rpc_create_sale', sale('first'))
    expect(withStableOperationId('rpc_create_sale', sale('second')).p_client_operation_id).toBe('second')
  })

  it('expires: fifteen minutes later the same values are a new entry', () => {
    rememberUnanswered('rpc_create_sale', sale('first'), 0)
    expect(withStableOperationId('rpc_create_sale', sale('second'), 14 * 60_000).p_client_operation_id).toBe('first')
    expect(withStableOperationId('rpc_create_sale', sale('second'), 16 * 60_000).p_client_operation_id).toBe('second')
  })

  it('leaves a read, which has no operation id, alone', () => {
    const read = { p_business_id: 'shop-1' }
    rememberUnanswered('rpc_get_dashboard_summary', read)
    expect(withStableOperationId('rpc_get_dashboard_summary', read)).toBe(read)
  })
})
