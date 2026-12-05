/** Longest whole part the pad accepts: enough for any shop, short enough to stay exact. */
const MAX_WHOLE = 12

/**
 * What the amount text becomes after one key of the number pad.
 * Keys: a digit, '.' or 'back'. Never more decimals than the currency has, never two points,
 * no leading zeros ("05" becomes "5", "." becomes "0.").
 */
export function padPress(text: string, key: string, minorUnit: number): string {
  if (key === 'back') return text.slice(0, -1)
  const [whole = '', fraction] = text.split('.')
  if (key === '.') {
    if (minorUnit === 0 || fraction !== undefined) return text
    return `${whole === '' ? '0' : whole}.`
  }
  if (!/^\d$/.test(key)) return text
  if (fraction !== undefined) return fraction.length >= minorUnit ? text : text + key
  if (whole === '0') return key
  return whole.length >= MAX_WHOLE ? text : text + key
}
