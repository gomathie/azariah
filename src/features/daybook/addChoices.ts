import { computed } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { useBusinessStore } from '@/stores/business'

export interface AddChoice {
  to: RouteLocationRaw
  label: string
  hint: string
}

export interface MainAddChoice extends AddChoice {
  tone: 'in' | 'out'
}

/**
 * What a person can add. Used by the Add page (computers, and links to /add) and by the panel
 * that opens from the + button on a phone, so the two never drift apart.
 */
export function useAddChoices() {
  const { t } = useI18n()
  const business = useBusinessStore()
  const role = computed(() => business.current?.role ?? 'viewer')

  // The two things a trader does all day, as two big buttons.
  const main = computed<MainAddChoice[]>(() => [
    { to: { name: 'add-sale' }, label: t('add.moneyIn'), hint: t('add.moneyInHint'), tone: 'in' },
    { to: { name: 'add-expense' }, label: t('add.moneyOut'), hint: t('add.moneyOutHint'), tone: 'out' },
  ])

  // Everything else, in one short list.
  const other = computed<AddChoice[]>(() => [
    { to: { name: 'customers', query: { pay: '1' } }, label: t('collection.record'), hint: t('add.paymentHint') },
    { to: { name: 'transfer' }, label: t('transfer.title'), hint: t('add.transferHint') },
    // The database lets only an owner or manager record owner money, so staff are not offered it.
    ...(role.value === 'owner' || role.value === 'manager'
      ? [
          { to: { name: 'owner-money' }, label: t('owner.title'), hint: t('add.ownerHint') },
          // Loans follow the same rule: only an owner or manager may record one.
          { to: { name: 'loans' }, label: t('loans.title'), hint: t('add.loanHint') },
        ]
      : []),
    { to: { name: 'add-invoice' }, label: t('documents.invoice'), hint: t('add.invoiceHint') },
    { to: { name: 'add-receipt' }, label: t('documents.receipt'), hint: t('add.receiptHint') },
  ])

  return { main, other }
}
