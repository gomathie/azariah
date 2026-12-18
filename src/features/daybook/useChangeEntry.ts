import { ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { blockedKey, correctEntry, getEntryForChange, type EntryForChange } from '@/features/daybook/changeEntry'
import { browserIsOffline } from '@/lib/offline/save'
import { RpcError } from '@/lib/supabase/rpc'
import { useBusinessStore } from '@/stores/business'

/**
 * A form in change mode (`?change=<entry id>`; design 2026-12-18-change-entries-design.md): reads the entry, hands it
 * to the form to fill in, and saves the corrected one with one operation id for as long as the form is open.
 */
export function useChangeEntry(kinds: readonly string[], fill: (entry: EntryForChange) => void | Promise<void>) {
  const route = useRoute()
  const business = useBusinessStore()
  const { t } = useI18n()
  const changeId = typeof route.query.change === 'string' ? route.query.change : null
  const ready = ref(changeId === null)
  const blocked = ref<string | null>(null)
  const operationId = crypto.randomUUID()
  let original: EntryForChange | null = null

  watch(
    () => business.current?.id,
    async (id) => {
      if (!id || !changeId || ready.value || blocked.value) return
      try {
        const entry = await getEntryForChange(id, changeId)
        if (entry.blocked || !kinds.includes(entry.kind)) {
          blocked.value = t(entry.blocked ? blockedKey(entry.blocked) : 'errors.generic')
          return
        }
        original = entry
        await fill(entry)
        ready.value = true
      } catch (e) {
        blocked.value = e instanceof RpcError ? t(e.i18nKey) : t('errors.generic')
      }
    },
    { immediate: true },
  )

  /** Saves the corrected entry. The date stays as it was unless the form sends one. */
  async function save(businessId: string, entry: Record<string, unknown>) {
    if (!changeId) throw new Error('not changing')
    if (browserIsOffline()) throw new RpcError('network', 'offline')
    return correctEntry(businessId, changeId, t('change.reason'), { occurred_at: original?.occurred_at, ...entry }, operationId)
  }

  return { changeId, ready, blocked, save }
}
