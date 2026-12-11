/**
 * Shrinks a paper photo for upload. Larger than a logo: OCR needs detail, Storage allows 5 MB.
 * Returns null when the file is not a JPEG or PNG the browser can read, or stays too big.
 */
export const PAPER_MAX_BYTES = 5 * 1024 * 1024
const PAPER_SIDE = 1280
const JPEG_QUALITY = 0.82

export interface ShrunkPaper {
  blob: Blob
  mimeType: 'image/jpeg' | 'image/png'
  sizeBytes: number
  objectUrl: string
}

export async function shrinkPaper(file: File): Promise<ShrunkPaper | null> {
  if (!/^image\/(png|jpeg)$/.test(file.type) || file.size > 12 * 1024 * 1024) return null
  let bitmap: ImageBitmap
  try {
    bitmap = await createImageBitmap(file)
  } catch {
    return null
  }
  const scale = Math.min(1, PAPER_SIDE / Math.max(bitmap.width, bitmap.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(bitmap.width * scale))
  canvas.height = Math.max(1, Math.round(bitmap.height * scale))
  const ctx = canvas.getContext('2d')
  if (!ctx) {
    bitmap.close?.()
    return null
  }
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close?.()

  const asBlob = (type: string, quality?: number) =>
    new Promise<Blob | null>((resolve) => canvas.toBlob((b) => resolve(b), type, quality))

  let blob = await asBlob('image/jpeg', JPEG_QUALITY)
  let mimeType: 'image/jpeg' | 'image/png' = 'image/jpeg'
  if (!blob || blob.size > PAPER_MAX_BYTES) {
    blob = await asBlob('image/png')
    mimeType = 'image/png'
  }
  if (!blob || blob.size > PAPER_MAX_BYTES || blob.size <= 0) return null
  return {
    blob,
    mimeType,
    sizeBytes: blob.size,
    objectUrl: URL.createObjectURL(blob),
  }
}
