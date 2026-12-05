/**
 * Shrinks a picture the owner picked to a small square-ish logo, kept as text. It never leaves the phone
 * until Save. Returns null when the file is not a picture the browser can read or stays too big.
 */
export const LOGO_MAX_CHARS = 120000
const LOGO_SIDE = 240

export async function shrinkLogo(file: File): Promise<string | null> {
  if (!/^image\/(png|jpeg)$/.test(file.type) || file.size > 8 * 1024 * 1024) return null
  let bitmap: ImageBitmap
  try {
    bitmap = await createImageBitmap(file)
  } catch {
    return null
  }
  const scale = Math.min(1, LOGO_SIDE / Math.max(bitmap.width, bitmap.height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(bitmap.width * scale))
  canvas.height = Math.max(1, Math.round(bitmap.height * scale))
  const ctx = canvas.getContext('2d')
  if (!ctx) return null
  ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close?.()
  // PNG keeps a see-through background; if that is too big, a JPEG on white is smaller.
  const png = canvas.toDataURL('image/png')
  if (png.length <= LOGO_MAX_CHARS) return png
  const flat = document.createElement('canvas')
  flat.width = canvas.width
  flat.height = canvas.height
  const flatCtx = flat.getContext('2d')
  if (!flatCtx) return null
  flatCtx.fillStyle = '#ffffff'
  flatCtx.fillRect(0, 0, flat.width, flat.height)
  flatCtx.drawImage(canvas, 0, 0)
  const jpeg = flat.toDataURL('image/jpeg', 0.8)
  return jpeg.length <= LOGO_MAX_CHARS ? jpeg : null
}

/** Only a small PNG or JPEG kept as text is ever shown as a logo. */
export function safeLogo(logo: string | null | undefined): string | null {
  return typeof logo === 'string' && logo.length <= LOGO_MAX_CHARS && /^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/.test(logo)
    ? logo
    : null
}

/** Only a six-digit colour is ever used as a style. */
export function safeColour(colour: string | null | undefined): string | null {
  return typeof colour === 'string' && /^#[0-9a-f]{6}$/.test(colour) ? colour : null
}
