import { describe, expect, it } from 'vitest'
import { syncReminder } from '../reminder'

const base = { pending: 0, needsAttention: 0, online: true, syncing: false }

describe('syncReminder', () => {
  it('says nothing when nothing is waiting', () => {
    expect(syncReminder(base)).toBe('none')
    expect(syncReminder({ ...base, online: false })).toBe('none')
  })

  it('explains the wait when there is no internet', () => {
    expect(syncReminder({ ...base, pending: 3, online: false })).toBe('offline')
  })

  it('shows progress while sending', () => {
    expect(syncReminder({ ...base, pending: 3, syncing: true })).toBe('sending')
  })

  it('asks to send when online with entries waiting', () => {
    expect(syncReminder({ ...base, pending: 3 })).toBe('send')
    expect(syncReminder({ ...base, pending: 3, needsAttention: 1 })).toBe('send')
  })

  it('asks the person to look when every waiting entry was refused', () => {
    expect(syncReminder({ ...base, pending: 2, needsAttention: 2 })).toBe('look')
  })
})
