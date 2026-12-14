import { computed, ref, type Ref } from 'vue'
import { useI18n } from 'vue-i18n'
import type { ShopDocument } from '@/features/documents/api'
import {
  buildDocumentPdf,
  downloadPdf,
  paymentState,
  pdfMoney,
  shopInitials,
} from '@/features/documents/pdf'
import { paidByKey, payToLines, showsPayTo } from '@/features/documents/documentText'
import { minorUnitFor } from '@/utils/locales'
import { formatMoney } from '@/utils/money'

/** What the shop's own view and the customer's shared view both need, so they never differ. */
export type DisplayDocument = Omit<ShopDocument, 'document_id' | 'transaction_id'>

const STAMP_KEY = {
  cancelled: 'documents.cancelled',
  paid: 'documents.stampPaid',
  part: 'documents.stampPartPaid',
  unpaid: 'documents.stampUnpaid',
} as const

export function useDocumentDisplay(paper: Readonly<Ref<DisplayDocument | null>>) {
  const { t, locale } = useI18n()
  const downloading = ref(false)

  const title = computed(() =>
    paper.value
      ? t(paper.value.kind === 'invoice' ? 'documents.invoice' : 'documents.receipt')
      : t('documents.title'),
  )
  const state = computed(() => (paper.value ? paymentState(paper.value) : null))
  const stamp = computed(() => (state.value ? t(STAMP_KEY[state.value]) : ''))
  const initials = computed(() => (paper.value ? shopInitials(paper.value.business_name) : ''))
  const stampClass = computed(() =>
    state.value === 'paid'
      ? 'bg-emerald-50 text-emerald-800 border-emerald-200'
      : state.value === 'cancelled'
        ? 'bg-rose-50 text-rose-800 border-rose-200'
        : 'bg-amber-50 text-amber-900 border-amber-300',
  )

  /** "Paid by cash", "Paid through Mobile Money"; empty when nothing was paid. */
  const paidBy = computed(() => {
    const into = paper.value?.paid_into
    if (!into) return ''
    const { key, name } = paidByKey(into)
    return t(key, { name })
  })

  /** The Pay to lines for an unpaid invoice; empty when there is nothing to print. */
  const payTo = computed(() => (paper.value && showsPayTo(paper.value) ? payToLines(paper.value.pay_to, t) : []))

  /** "Discount" or "Discount (10%)", for a sale with a discount. */
  const discountLabel = computed(() => {
    const percent = paper.value?.discount?.percent
    if (percent === null || percent === undefined) return t('documents.discount')
    const shown = new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(Number(percent))
    return `${t('documents.discount')} (${shown}%)`
  })

  function money(minor: number): string {
    return formatMoney(BigInt(minor), paper.value?.currency_code ?? 'GHS', locale.value)
  }

  function howMany(value: number): string {
    return new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(Number(value))
  }

  function fileMoney(minor: number): string {
    const currency = paper.value?.currency_code ?? 'GHS'
    return pdfMoney(minor, currency, minorUnitFor(currency))
  }

  function niceDate(iso: string): string {
    const date = new Date(`${iso}T12:00:00`)
    return Number.isNaN(date.getTime())
      ? iso
      : new Intl.DateTimeFormat(locale.value, {
          day: 'numeric',
          month: 'short',
          year: 'numeric',
        }).format(date)
  }

  /** The document as PDF bytes, the same file whether it is downloaded or sent. */
  function pdfBytes(doc: DisplayDocument): Promise<Uint8Array> {
    return buildDocumentPdf(
      { ...doc, document_id: '', transaction_id: '' },
      {
        title: title.value,
        customer: doc.kind === 'invoice' ? t('documents.billTo') : t('documents.customer'),
        saleAmount: t('documents.saleAmount'),
        moneyReceived: t('documents.moneyReceived'),
        customerOwes: t('documents.customerOwes'),
        cancelled: t('documents.cancelled'),
        total: fileMoney(doc.total_minor),
        received: doc.kind === 'invoice' ? fileMoney(doc.received_minor) : null,
        outstanding: doc.outstanding_minor > 0 ? fileMoney(doc.outstanding_minor) : null,
        stamp: stamp.value,
        date: t('documents.date'),
        dateValue: niceDate(doc.business_date),
        number: t('documents.number'),
        details: t('documents.details'),
        amount: t('documents.amount'),
        paidBy: paidBy.value,
        thanks: t('documents.thanks'),
        madeWith: t('documents.madeWith'),
        item: t('documents.item'),
        qty: t('documents.qty'),
        price: t('documents.price'),
        continued: t('documents.continued'),
        money: fileMoney,
        payTo: payTo.value.length ? { title: t('documents.payTo'), lines: payTo.value } : undefined,
        discount: doc.discount
          ? {
              subtotalLabel: t('documents.subtotal'),
              subtotal: fileMoney(doc.discount.subtotal_minor),
              label: discountLabel.value,
              amount: fileMoney(doc.discount.discount_minor),
            }
          : undefined,
      },
    )
  }

  /** Builds and saves the PDF. Throws when it cannot; the caller shows the error. */
  async function download() {
    const doc = paper.value
    if (!doc) return
    downloading.value = true
    try {
      downloadPdf(await pdfBytes(doc), `${doc.display_number}.pdf`)
    } finally {
      downloading.value = false
    }
  }

  /** The PDF as a file a phone can hand to WhatsApp. Null when there is no document. */
  async function pdfFile(): Promise<File | null> {
    const doc = paper.value
    if (!doc) return null
    const bytes = await pdfBytes(doc)
    return new File([bytes.slice()], `${doc.display_number}.pdf`, { type: 'application/pdf' })
  }

  /** The document written out as a WhatsApp message, for shops without a share link. */
  function summaryLines(): string[] {
    const doc = paper.value
    if (!doc) return []
    return [
      `*${t('documents.shareFrom', { kind: title.value, shop: doc.business_name })}*`,
      ...(doc.business_phone ? [doc.business_phone] : []),
      '',
      `• ${t('documents.number')}: ${doc.display_number}`,
      `• ${t('documents.date')}: ${niceDate(doc.business_date)}`,
      ...(doc.contact_name ? [`• ${t('documents.customer')}: ${doc.contact_name}`] : []),
      ...(doc.lines?.length
        ? doc.lines.map((line) => `• ${howMany(line.quantity)} × ${line.name} — ${money(line.line_minor)}`)
        : doc.description
          ? [`• ${t('documents.details')}: ${doc.description}`]
          : []),
      ...(doc.discount
        ? [
            `• ${t('documents.subtotal')}: ${money(doc.discount.subtotal_minor)}`,
            `• ${discountLabel.value}: -${money(doc.discount.discount_minor)}`,
          ]
        : []),
      `• ${doc.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived')}: ${money(doc.total_minor)}`,
      ...(doc.kind === 'invoice'
        ? [`• ${t('documents.moneyReceived')}: ${money(doc.received_minor)}`]
        : []),
      ...(doc.outstanding_minor > 0
        ? [`• ${t('documents.customerOwes')}: ${money(doc.outstanding_minor)}`]
        : []),
      ...(paidBy.value ? [`• ${paidBy.value}`] : []),
      `• ${stamp.value}`,
      ...(payTo.value.length ? ['', `*${t('documents.payTo')}*`, ...payTo.value] : []),
      '',
      t('documents.thanks'),
    ]
  }

  return {
    title,
    state,
    stamp,
    stampClass,
    paidBy,
    payTo,
    discountLabel,
    initials,
    money,
    niceDate,
    downloading,
    download,
    pdfFile,
    summaryLines,
  }
}
