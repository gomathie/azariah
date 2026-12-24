/** PDF and Excel downloads of one table, shared by Reports, an account's book and a customer's history. */
import type { ReportTableData } from '@/features/reports/build'
import { buildXlsx, XLSX_MIME } from '@/utils/xlsx'

export interface DownloadInput {
  /** Without the extension. */
  fileName: string
  businessName: string
  title: string
  period: string
  amountsNote: string
  decimals: number
  table: ReportTableData
  emptyText: string
}

function save(bytes: Uint8Array, type: string, name: string) {
  const blob = new Blob([bytes.slice()], { type })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = name
  link.click()
  URL.revokeObjectURL(url)
}

export async function downloadTablePdf(input: DownloadInput) {
  // The PDF library is large, so it is fetched only when someone asks for a PDF.
  const { buildReportPdf } = await import('@/features/reports/pdf')
  save(await buildReportPdf(input), 'application/pdf', `${input.fileName}.pdf`)
}

export async function downloadTableExcel(input: DownloadInput) {
  const { reportToSheet } = await import('@/features/reports/build')
  const data = input.table
  const rows = [
    [input.businessName || 'Azaria'],
    [input.title],
    [[input.period, input.amountsNote].filter(Boolean).join(' · ')],
    [],
    ...reportToSheet(data),
  ]
  const bold = [0, 1, 4, ...(data.footer ? [rows.length - 1 - (data.after?.length ?? 0)] : [])]
  const widths = data.columns.map((column, i) => (i === 0 || column.key === 'entry' ? 30 : 18))
  // A sheet name may not be long or hold these characters.
  const sheet = input.title.replace(/[\\/?*:[\]]/g, ' ').slice(0, 31)
  save(buildXlsx(sheet, rows, { boldRows: bold, decimals: input.decimals, widths }), XLSX_MIME, `${input.fileName}.xlsx`)
}
