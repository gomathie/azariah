/**
 * What the bar at the top of the app should say about entries that are saved on this phone only.
 * Entries wait here when a sale is saved with no internet; until they are sent they exist nowhere
 * else, so the app keeps saying so and sends them by itself whenever it can.
 */
export type SyncReminderState = 'none' | 'offline' | 'sending' | 'send' | 'look'

export function syncReminder(input: {
  pending: number
  needsAttention: number
  online: boolean
  syncing: boolean
}): SyncReminderState {
  if (input.pending <= 0) return 'none'
  if (!input.online) return 'offline'
  if (input.syncing) return 'sending'
  // Every waiting entry was refused: pressing Send again will not help, the person must look.
  if (input.needsAttention >= input.pending) return 'look'
  return 'send'
}
