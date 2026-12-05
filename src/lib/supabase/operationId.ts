/**
 * The same entry sent twice must be saved once.
 *
 * Every write carries a `p_client_operation_id`, and the database answers a repeated id with the
 * first answer instead of saving again. That only helps if a retry really carries the same id.
 * Screens make a fresh id for each tap, so when the connection drops after the database saved the
 * entry but before the answer came back, tapping Save again would have saved a second copy.
 *
 * So: when a write fails without an answer from the database (the connection, or an error with
 * no code of ours), the id it used is remembered against exactly what was sent. The next write
 * with exactly the same values reuses that id. A clear answer, success or refusal, forgets it.
 * Kept in memory only and for a short time: a deliberate second identical entry made later is new.
 */
const KEEP_MS = 15 * 60_000
const ID = 'p_client_operation_id'

const unanswered = new Map<string, { id: string; at: number }>()

function keyOf(name: string, params: Record<string, unknown>): string {
  const rest = Object.keys(params)
    // The time is left out: several screens stamp "now" at each tap, and a retry a few seconds
    // later is still the same entry.
    .filter((k) => k !== ID && k !== 'p_occurred_at')
    .sort()
    .map((k) => [k, params[k]])
  return `${name}:${JSON.stringify(rest)}`
}

/** The parameters to send: the same, except that a retry of an unanswered write gets its first id back. */
export function withStableOperationId(
  name: string,
  params: Record<string, unknown>,
  now: number = Date.now(),
): Record<string, unknown> {
  if (typeof params[ID] !== 'string') return params
  const kept = unanswered.get(keyOf(name, params))
  if (!kept || now - kept.at > KEEP_MS) return params
  return { ...params, [ID]: kept.id }
}

/** Call when the write got no answer from the database. */
export function rememberUnanswered(name: string, params: Record<string, unknown>, now: number = Date.now()): void {
  const id = params[ID]
  if (typeof id !== 'string') return
  for (const [key, value] of unanswered) if (now - value.at > KEEP_MS) unanswered.delete(key)
  unanswered.set(keyOf(name, params), { id, at: now })
}

/** Call when the database answered, with success or with a refusal of its own. */
export function forgetAnswered(name: string, params: Record<string, unknown>): void {
  if (typeof params[ID] === 'string') unanswered.delete(keyOf(name, params))
}

/** For tests. */
export function resetOperationIdsForTests(): void {
  unanswered.clear()
}
