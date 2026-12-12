/**
 * Makes a paper photo easier to read: larger side, grey, higher contrast, then black-and-white.
 * The original colour photo is still what gets stored; this copy is only for OCR.
 */
export const PAPER_OCR_SIDE = 2000

export async function prepareForOcr(source: Blob): Promise<Blob> {
  let bitmap: ImageBitmap
  try {
    bitmap = await createImageBitmap(source)
  } catch {
    return source
  }
  const longest = Math.max(bitmap.width, bitmap.height)
  // Shrink a huge photo; enlarge a tiny one so printed digits have more pixels.
  let used = Math.min(1, PAPER_OCR_SIDE / longest)
  if (longest < 900) used = Math.min(PAPER_OCR_SIDE / longest, 900 / longest)
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(bitmap.width * used))
  canvas.height = Math.max(1, Math.round(bitmap.height * used))
  const ctx = canvas.getContext('2d')
  if (!ctx) {
    bitmap.close?.()
    return source
  }
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close?.()

  const image = ctx.getImageData(0, 0, canvas.width, canvas.height)
  const data = image.data
  let sum = 0
  for (let i = 0; i < data.length; i += 4) {
    const grey = 0.299 * data[i]! + 0.587 * data[i + 1]! + 0.114 * data[i + 2]!
    data[i] = grey
    data[i + 1] = grey
    data[i + 2] = grey
    sum += grey
  }
  const mean = sum / (data.length / 4)
  const contrast = 1.35
  for (let i = 0; i < data.length; i += 4) {
    let v = (data[i]! - mean) * contrast + mean
    v = v < 0 ? 0 : v > 255 ? 255 : v
    const bw = v > mean ? 255 : 0
    data[i] = bw
    data[i + 1] = bw
    data[i + 2] = bw
  }
  ctx.putImageData(image, 0, 0)

  const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob((b) => resolve(b), 'image/png'))
  return blob ?? source
}
