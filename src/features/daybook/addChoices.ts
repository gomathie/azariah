import { computed } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import type { IconName } from '@/components/ui/AppIcon.vue'
import { useBusinessStore } from '@/stores/business'

export interface AddChoice {
  to: RouteLocationRaw
  label: string
  hint: string
  icon: IconName
}

export type AddTone = 'sale' | 'expense' | 'payment' | 'invoice'

export interface MainAddChoice extends AddChoice {
  tone: AddTone
}

/**
 * What a person can add. Used by the Add page (computers, and links to /add) and by the panel
 * that opens from the + button on a phone, so the two never drift apart.
 */
export function useAddChoices() {
  const { t } = useI18n()
  const business = useBusinessStore()
  const role = computed(() => business.current?.role ?? 'viewer')

  // What a shop records most, as four tiles (owner, 2026-12-19).
  const main = computed<MainAddChoice[]>(() => [
    { to: { name: 'add-sale' }, label: t('home.quickSale'), hint: t('add.saleHint'), icon: 'sale', tone: 'sale' },
    { to: { name: 'add-expense' }, label: t('home.quickExpense'), hint: t('add.expenseHint'), icon: 'expense', tone: 'expense' },
    { to: { name: 'customers', query: { pay: '1' } }, label: t('home.quickPayment'), hint: t('add.paymentHint'), icon: 'payment', tone: 'payment' },
    { to: { name: 'add-invoice' }, label: t('documents.invoice'), hint: t('add.invoiceHint'), icon: 'paper', tone: 'invoice' },
  ])

  // The less common ones, in a short row that is always in view.
  const other = computed<AddChoice[]>(() => [
    { to: { name: 'add-receipt' }, label: t('documents.receipt'), hint: t('add.receiptHint'), icon: 'check' },
    { to: { name: 'transfer' }, label: t('transfer.title'), hint: t('add.transferHint'), icon: 'transfer' },
    { to: { name: 'count-money' }, label: t('tools.day.countTitle'), hint: t('add.countHint'), icon: 'cash' },
    { to: { name: 'suppliers' }, label: t('suppliers.title'), hint: t('suppliers.hint'), icon: 'stock' },
    // The database lets only an owner or manager record owner money, so staff are not offered it.
    ...(role.value === 'owner' || role.value === 'manager'
      ? [
          { to: { name: 'owner-money' }, label: t('owner.title'), hint: t('add.ownerHint'), icon: 'owner' as const },
          // Loans follow the same rule: only an owner or manager may record one.
          { to: { name: 'loans' }, label: t('loans.title'), hint: t('add.loanHint'), icon: 'clock' as const },
        ]
      : []),
  ])

  return { main, other }
}
