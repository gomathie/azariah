import { defineStore } from 'pinia'
import { ref } from 'vue'
import { listPending } from '@/lib/offline/queue'
import { syncAll, type SyncReport } from '@/lib/offline/sync'
import { callRpc } from '@/lib/supabase/rpc'
import { useAuthStore } from './auth'
import { useBusinessStore } from './business'

export const useSyncStore = defineStore('sync', () => {
  const pending = ref(0)
  /** How many of the waiting entries the server refused; these need a person, not another try. */
  const needsAttention = ref(0)
  const lastReport = ref<SyncReport | null>(null)
  const syncing = ref(false)

  async function refresh() {
    const business = useBusinessStore()
    if (!business.current) {
      pending.value = 0
      needsAttention.value = 0
      return
    }
    const rows = await listPending(business.current.id)
    pending.value = rows.length
    needsAttention.value = rows.filter((row) => row.status === 'needs_attention').length
  }

  async function syncNow(): Promise<SyncReport> {
    const userId = useAuthStore().user?.id
    if (!userId || syncing.value) return { synced: 0, kept: 0, needsAttention: 0 }
    syncing.value = true
    try {
      lastReport.value = await syncAll({ userId }, (name, params) => callRpc(name, params))
      await refresh()
      return lastReport.value
    } finally {
      syncing.value = false
    }
  }

  /**
   * Called before signing out: try once to send what is waiting and say how many entries are
   * still on this phone only. Never throws; a failure counts as "still waiting".
   */
  async function sendBeforeLeaving(online: boolean): Promise<number> {
    try {
      await refresh()
      if (pending.value > 0 && online) await syncNow()
    } catch {
      // Keep the count we have.
    }
    return pending.value
  }

  return { pending, needsAttention, lastReport, syncing, refresh, syncNow, sendBeforeLeaving }
})
