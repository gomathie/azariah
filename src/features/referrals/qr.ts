import qrcode from 'qrcode-generator'

/**
 * A QR code of the manager's join link, drawn in the browser. Nothing is sent anywhere:
 * the squares are worked out on the phone and drawn as an SVG path or a PNG to save and print.
 */

/** true = a dark square. Row by row, without the white border. */
export function qrMatrix(text: string): boolean[][] {
  const code = qrcode(0, 'M')
  code.addData(text)
  code.make()
  const size = code.getModuleCount()
  return Array.from({ length: size }, (_, row) => Array.from({ length: size }, (_, col) => code.isDark(row, col)))
}

/** The white border every scanner expects, in squares. */
export const QR_QUIET = 4

/** One SVG path for all dark squares, in a viewBox of (size + 2 × border) squares. */
export function qrPath(matrix: boolean[][]): string {
  let d = ''
  matrix.forEach((cells, row) =>
    cells.forEach((dark, col) => {
      if (dark) d += `M${col + QR_QUIET} ${row + QR_QUIET}h1v1h-1z`
    }),
  )
  return d
}

/** A PNG to save or print: the code, with the join code written under it. */
export function qrPng(matrix: boolean[][], caption: string, scale = 16): Promise<Blob | null> {
  const squares = matrix.length + QR_QUIET * 2
  const width = squares * scale
  const footer = scale * 5
  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = width + footer
  const ctx = canvas.getContext('2d')
  if (!ctx) return Promise.resolve(null)
  ctx.fillStyle = '#ffffff'
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.fillStyle = '#0f172a'
  matrix.forEach((cells, row) =>
    cells.forEach((dark, col) => {
      if (dark) ctx.fillRect((col + QR_QUIET) * scale, (row + QR_QUIET) * scale, scale, scale)
    }),
  )
  ctx.font = `600 ${scale * 2.4}px system-ui, sans-serif`
  ctx.textAlign = 'center'
  ctx.textBaseline = 'middle'
  ctx.fillText(caption, width / 2, width + footer / 2 - scale, width - scale * 2)
  return new Promise((resolve) => canvas.toBlob(resolve, 'image/png'))
}
