/** Username rules (ADR-019): 3 to 20 characters, a letter first, then letters, digits, dots and underscores. */
export const USERNAME_PATTERN = /^[a-z][a-z0-9._]{2,19}$/

/** What the database stores: no spaces at either end, and lower case. */
export function normalizeUsername(text: string): string {
  return text.trim().toLowerCase()
}

export function usernameLooksValid(text: string): boolean {
  return USERNAME_PATTERN.test(normalizeUsername(text))
}
