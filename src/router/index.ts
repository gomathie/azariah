import { createRouter, createWebHistory } from 'vue-router'
import type { EarlyFeature } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { useAuthStore } from '@/stores/auth'
import { useBusinessStore } from '@/stores/business'
import { i18n } from '@/i18n'

declare module 'vue-router' {
  interface RouteMeta {
    /** Route needs a signed-in user. */
    requiresAuth?: boolean
    /** Route needs a selected business (implies requiresAuth). */
    requiresBusiness?: boolean
    /** Signed-in users are redirected away (login, signup). */
    guestOnly?: boolean
    /** Only the Azaria support team. The database enforces this too; the guard only keeps the screen tidy. */
    requiresPlatformAdmin?: boolean
    /** Only an account manager. The database decides; the guard only keeps the screen tidy. */
    requiresAccountManager?: boolean
    /** An early feature the Azaria team must have switched on for the open shop (ADR-015). */
    feature?: string
    titleKey?: string
  }
}

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  scrollBehavior: () => ({ top: 0 }),
  routes: [
    {
      path: '/welcome',
      name: 'welcome',
      component: () => import('@/features/auth/WelcomeView.vue'),
      meta: { titleKey: 'app.name' },
    },
    {
      path: '/login',
      name: 'login',
      component: () => import('@/features/auth/LoginView.vue'),
      meta: { guestOnly: true, titleKey: 'auth.signIn' },
    },
    {
      path: '/signup',
      name: 'signup',
      component: () => import('@/features/auth/SignUpView.vue'),
      meta: { guestOnly: true, titleKey: 'auth.signUp' },
    },
    {
      path: '/reset-password',
      name: 'reset-password',
      component: () => import('@/features/auth/ResetPasswordView.vue'),
      meta: { titleKey: 'auth.resetTitle' },
    },
    {
      path: '/onboarding',
      name: 'onboarding',
      component: () => import('@/features/onboarding/CreateBusinessView.vue'),
      meta: { requiresAuth: true, titleKey: 'onboarding.title' },
    },
    {
      // A customer's view of one shared invoice or receipt. Open to anyone holding the link; the
      // database shows a document only for an active, unguessable link code (no sign-in needed).
      path: '/r/:token',
      name: 'shared-document',
      component: () => import('@/features/documents/SharedDocumentView.vue'),
      meta: { titleKey: 'documents.sharedTitle' },
    },
    {
      // What a customer owes one shop, opened from a reminder. Open to anyone holding the link.
      path: '/c/:token',
      name: 'shared-customer-statement',
      component: () => import('@/features/tools/SharedCustomerStatementView.vue'),
      meta: { titleKey: 'tools.shared.title' },
    },
    {
      // A business statement an owner sent to a lender. Open to anyone holding the link.
      path: '/s/:token',
      name: 'shared-business-statement',
      component: () => import('@/features/tools/SharedBusinessStatementView.vue'),
      meta: { titleKey: 'tools.statement.publicTitle' },
    },
    {
      // An account manager's link. It remembers the code on this phone and leads to sign-up.
      path: '/join/:code',
      name: 'join',
      component: () => import('@/features/referrals/JoinView.vue'),
      meta: { titleKey: 'join.title' },
    },
    {
      path: '/partner',
      name: 'partner',
      component: () => import('@/features/referrals/AccountManagerView.vue'),
      meta: { requiresAuth: true, requiresAccountManager: true, titleKey: 'partner.title' },
    },
    {
      path: '/about',
      name: 'about',
      component: () => import('@/features/guide/AboutView.vue'),
      meta: { titleKey: 'about.title' },
    },
    {
      path: '/guide/:which(user|admin)',
      name: 'guide',
      component: () => import('@/features/guide/GuideView.vue'),
      meta: { requiresAuth: true, titleKey: 'guide.title' },
    },
    {
      path: '/support',
      name: 'support-console',
      component: () => import('@/features/support/SupportConsoleView.vue'),
      meta: { requiresAuth: true, requiresPlatformAdmin: true, titleKey: 'support.console' },
    },
    {
      path: '/',
      component: () => import('@/app/AppShell.vue'),
      meta: { requiresAuth: true, requiresBusiness: true },
      children: [
        {
          path: '',
          name: 'home',
          component: () => import('@/features/dashboard/HomeView.vue'),
          meta: { titleKey: 'nav.home' },
        },
        {
          path: 'daybook',
          name: 'daybook',
          component: () => import('@/features/daybook/DaybookView.vue'),
          meta: { titleKey: 'nav.daybook' },
        },
        {
          path: 'daybook/:transactionId',
          name: 'transaction',
          component: () => import('@/features/daybook/TransactionDetailView.vue'),
          meta: { titleKey: 'daybook.title' },
        },
        {
          path: 'add',
          name: 'add',
          component: () => import('@/features/daybook/AddChooserView.vue'),
          meta: { titleKey: 'nav.add' },
        },
        {
          path: 'add/sale',
          name: 'add-sale',
          component: () => import('@/features/sales/AddSaleView.vue'),
          meta: { titleKey: 'sale.add' },
        },
        {
          path: 'add/expense',
          name: 'add-expense',
          component: () => import('@/features/expenses/AddExpenseView.vue'),
          meta: { titleKey: 'expense.add' },
        },
        {
          path: 'add/invoice',
          name: 'add-invoice',
          component: () => import('@/features/documents/CreateInvoiceView.vue'),
          meta: { titleKey: 'documents.invoice' },
        },
        {
          path: 'add/receipt',
          name: 'add-receipt',
          component: () => import('@/features/documents/CreateReceiptView.vue'),
          meta: { titleKey: 'documents.receipt' },
        },
        {
          // A receipt for a sale still waiting on this phone. Behind sign-in like every document.
          path: 'documents/provisional/:saleId',
          name: 'provisional-receipt',
          component: () => import('@/features/documents/ProvisionalReceiptView.vue'),
          meta: { titleKey: 'documents.provisionalTitle' },
        },
        {
          path: 'documents/:documentId',
          name: 'document',
          component: () => import('@/features/documents/DocumentView.vue'),
          meta: { titleKey: 'documents.title' },
        },
        {
          path: 'customers',
          name: 'customers',
          component: () => import('@/features/customers/CustomersView.vue'),
          meta: { titleKey: 'nav.customers' },
        },
        {
          path: 'customers/:contactId',
          name: 'customer-detail',
          component: () => import('@/features/customers/CustomerDetailView.vue'),
          meta: { titleKey: 'customers.statement' },
        },
        {
          path: 'customers/:contactId/payment',
          name: 'record-payment',
          component: () => import('@/features/customers/RecordPaymentView.vue'),
          meta: { titleKey: 'collection.record' },
        },
        {
          path: 'count-money',
          name: 'count-money',
          component: () => import('@/features/accounts/CountMoneyView.vue'),
          meta: { titleKey: 'tools.day.countTitle' },
        },
        {
          path: 'suppliers',
          name: 'suppliers',
          component: () => import('@/features/suppliers/SuppliersView.vue'),
          meta: { titleKey: 'suppliers.title' },
        },
        {
          path: 'suppliers/:supplierId',
          name: 'supplier',
          component: () => import('@/features/suppliers/SupplierView.vue'),
          meta: { titleKey: 'suppliers.title' },
        },
        {
          path: 'reports',
          name: 'reports',
          component: () => import('@/features/reports/ReportsView.vue'),
          meta: { titleKey: 'nav.reports' },
        },
        {
          path: 'games',
          name: 'games',
          component: () => import('@/features/games/GamesView.vue'),
          meta: { titleKey: 'nav.games' },
        },
        {
          path: 'games/ludo',
          name: 'game-ludo',
          component: () => import('@/features/games/LudoView.vue'),
          meta: { titleKey: 'games.ludo.title' },
        },
        {
          path: 'games/block-drop',
          name: 'game-block-drop',
          component: () => import('@/features/games/BlockDropView.vue'),
          meta: { titleKey: 'games.blockDrop.title' },
        },
        {
          path: 'games/tic-tac-toe',
          name: 'game-tic-tac-toe',
          component: () => import('@/features/games/TicTacToeView.vue'),
          meta: { titleKey: 'games.gameTitle' },
        },
        {
          path: 'accounts',
          name: 'accounts',
          component: () => import('@/features/accounts/AccountsView.vue'),
          meta: { titleKey: 'nav.accounts' },
        },
        {
          path: 'accounts/transfer',
          name: 'transfer',
          component: () => import('@/features/accounts/TransferView.vue'),
          meta: { titleKey: 'transfer.title' },
        },
        {
          path: 'accounts/owner-money',
          name: 'owner-money',
          component: () => import('@/features/accounts/OwnerMoneyView.vue'),
          meta: { titleKey: 'owner.title' },
        },
        {
          path: 'accounts/:accountId',
          name: 'account-statement',
          component: () => import('@/features/accounts/AccountStatementView.vue'),
          meta: { titleKey: 'accounts.statement' },
        },
        {
          path: 'tools',
          name: 'tools',
          component: () => import('@/features/tools/ToolsView.vue'),
          meta: { titleKey: 'tools.title' },
        },
        {
          path: 'tools/collect',
          name: 'tool-collect',
          component: () => import('@/features/tools/CollectView.vue'),
          meta: { titleKey: 'tools.names.collect', feature: 'collect' },
        },
        {
          // The logo and colour now live in Shop details; old links land there.
          path: 'tools/branding',
          name: 'tool-branding',
          redirect: { name: 'business-settings' },
        },
        {
          path: 'tools/day',
          name: 'tool-day',
          component: () => import('@/features/tools/DayView.vue'),
          meta: { titleKey: 'tools.names.oversight', feature: 'oversight' },
        },
        {
          path: 'tools/week',
          name: 'tool-week',
          component: () => import('@/features/tools/WeekView.vue'),
          meta: { titleKey: 'tools.names.weekly_summary', feature: 'weekly_summary' },
        },
        {
          path: 'tools/stock',
          name: 'tool-stock',
          component: () => import('@/features/tools/StockView.vue'),
          meta: { titleKey: 'tools.names.stock', feature: 'stock' },
        },
        {
          path: 'tools/statement',
          name: 'tool-statement',
          component: () => import('@/features/tools/StatementView.vue'),
          meta: { titleKey: 'tools.names.loan_record', feature: 'loan_record' },
        },
        {
          path: 'tools/shops',
          name: 'tool-shops',
          component: () => import('@/features/tools/ShopsView.vue'),
          meta: { titleKey: 'tools.names.branches', feature: 'branches' },
        },
        {
          path: 'tools/tax',
          name: 'tool-tax',
          component: () => import('@/features/tools/TaxView.vue'),
          meta: { titleKey: 'tools.names.tax', feature: 'tax' },
        },
        {
          path: 'tools/paper',
          name: 'tool-paper',
          component: () => import('@/features/tools/ScanPaperView.vue'),
          meta: { titleKey: 'tools.names.paper', feature: 'paper' },
        },
        {
          path: 'tools/pharmacy',
          name: 'tool-pharmacy',
          component: () => import('@/features/tools/PharmacyView.vue'),
          meta: { titleKey: 'tools.names.pharmacy', feature: 'pharmacy' },
        },
        {
          path: 'loans',
          name: 'loans',
          component: () => import('@/features/loans/LoansView.vue'),
          meta: { titleKey: 'loans.title' },
        },
        {
          path: 'loans/new',
          name: 'loan-new',
          component: () => import('@/features/loans/LoanFormView.vue'),
          meta: { titleKey: 'loans.add' },
        },
        {
          path: 'loans/:loanId',
          name: 'loan',
          component: () => import('@/features/loans/LoanDetailView.vue'),
          meta: { titleKey: 'loans.one' },
        },
        {
          path: 'loans/:loanId/repay',
          name: 'loan-repay',
          component: () => import('@/features/loans/LoanRepayView.vue'),
          meta: { titleKey: 'loans.payBack' },
        },
        {
          path: 'settings',
          name: 'settings',
          component: () => import('@/features/settings/SettingsView.vue'),
          meta: { titleKey: 'nav.settings' },
        },
        {
          path: 'settings/business',
          name: 'business-settings',
          component: () => import('@/features/settings/BusinessSettingsView.vue'),
          meta: { titleKey: 'businessSettings.title' },
        },
        {
          path: 'settings/close-books',
          name: 'close-books',
          component: () => import('@/features/settings/CloseBooksView.vue'),
          meta: { titleKey: 'closeBooks.title' },
        },
        {
          path: 'settings/members',
          name: 'members',
          component: () => import('@/features/settings/MembersView.vue'),
          meta: { titleKey: 'members.title' },
        },
        {
          path: 'settings/privacy',
          name: 'privacy',
          component: () => import('@/features/settings/PrivacyView.vue'),
          meta: { titleKey: 'privacy.title' },
        },
        {
          path: 'settings/profile',
          name: 'profile',
          component: () => import('@/features/settings/ProfileView.vue'),
          meta: { titleKey: 'profile.title' },
        },
        {
          path: 'settings/plus',
          name: 'plus',
          component: () => import('@/features/billing/UpgradeView.vue'),
          meta: { titleKey: 'plus.title' },
        },
        {
          path: 'settings/plus/return',
          name: 'plus-return',
          component: () => import('@/features/billing/PaymentReturnView.vue'),
          meta: { titleKey: 'plus.returnTitle' },
        },
        {
          path: 'tour',
          name: 'tour',
          component: () => import('@/features/tour/TourView.vue'),
          meta: { titleKey: 'tour.title' },
        },
        {
          path: 'help',
          name: 'help',
          component: () => import('@/features/help/HelpView.vue'),
          meta: { titleKey: 'help.title' },
        },
        {
          path: 'menu',
          name: 'menu',
          component: () => import('@/features/menu/MenuView.vue'),
          meta: { titleKey: 'nav.menu' },
        },
        {
          path: 'sync',
          name: 'sync',
          component: () => import('@/features/sync/SyncStatusView.vue'),
          meta: { titleKey: 'sync.title' },
        },
      ],
    },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  await auth.ready()

  // The one-time token from an email link has been used by now. Take it out of the address
  // so it is not kept in history or shared.
  if ('token_hash' in to.query) {
    const rest = { ...to.query }
    delete rest.token_hash
    delete rest.type
    return { path: to.path, query: rest, hash: to.hash, replace: true }
  }

  if (to.meta.guestOnly && auth.isSignedIn) return { name: 'home' }
  if ((to.meta.requiresAuth || to.meta.requiresBusiness) && !auth.isSignedIn) {
    return { name: 'welcome', query: to.fullPath !== '/' ? { redirect: to.fullPath } : {} }
  }
  if (to.meta.requiresPlatformAdmin) {
    const business = useBusinessStore()
    await business.ensureLoaded()
    if (!business.platformAdmin) return { name: 'home' }
  }
  if (to.meta.requiresAccountManager) {
    const business = useBusinessStore()
    await business.ensureLoaded()
    if (!business.accountManager) return { name: 'home' }
  }
  if (to.meta.requiresBusiness) {
    const business = useBusinessStore()
    await business.ensureLoaded()
    // A support person with no shop of their own lands on the console, and an account manager on
    // their own page, not on shop set-up.
    if (!business.current) {
      if (business.platformAdmin) return { name: 'support-console' }
      return business.accountManager ? { name: 'partner' } : { name: 'onboarding' }
    }
    // A tool the team has not switched on for this shop is not a place: go Home. The database refuses it too.
    if (to.meta.feature) {
      const features = useFeatures()
      await features.ensure()
      if (!features.has(to.meta.feature as EarlyFeature)) return { name: 'home' }
    }
  }
  return true
})

router.onError((error) => {
  // A lazy screen can fail to download while offline. The save screen already shows the result.
  if (error instanceof Error && /Failed to fetch|dynamically imported module/i.test(error.message)) return
  console.error(error)
})

router.afterEach((to) => {
  const suffix = ' · Azaria'
  document.title = to.meta.titleKey ? `${i18n.global.t(to.meta.titleKey)}${suffix}` : 'Azaria'
})

export default router
