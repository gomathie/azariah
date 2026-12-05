/** The rules for a new password typed twice. The same length rule as sign-up and the reset screen. */
export type PasswordProblem = 'short' | 'mismatch' | null

export function passwordProblem(password: string, again: string): PasswordProblem {
  if (password.length < 8) return 'short'
  if (password !== again) return 'mismatch'
  return null
}

/** A shop name as the database will accept it: 1 to 120 characters once the ends are trimmed. */
export function isShopName(value: string): boolean {
  const name = value.trim()
  return name.length >= 1 && name.length <= 120
}
