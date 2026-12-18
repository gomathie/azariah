import { describe, expect, it } from 'vitest'
import { defaultCategoryId } from '../defaultCategory'

const rent = { id: 'rent', name: 'Rent', kind: 'operating_expense' as const }
const other = { id: 'other', name: 'Other expense', kind: 'operating_expense' as const }
const goods = { id: 'goods', name: 'Goods for resale', kind: 'stock_purchase' as const }

describe('the category used when nobody chose one', () => {
  it('is Other expense for day-to-day spending, wherever it stands in the list', () => {
    expect(defaultCategoryId([rent, other])).toBe('other')
  })
  it('is the first one when the list has no Other expense', () => {
    expect(defaultCategoryId([goods])).toBe('goods')
    expect(defaultCategoryId([rent])).toBe('rent')
  })
  it('is empty while nothing has loaded', () => {
    expect(defaultCategoryId([])).toBe('')
  })
})
