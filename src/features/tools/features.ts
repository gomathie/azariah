import { computed, ref } from 'vue'
import { myFeatures, type EarlyFeature } from '@/features/tools/api'
import { useBusinessStore } from '@/stores/business'

/**
 * Which early features the open shop has. Asked once per shop and kept in memory; a database that does not
 * know early features yet, or a failed call, simply means "none", so nothing else on the screen is held up.
 */
const loadedFor = ref<string | null>(null)
const list = ref<EarlyFeature[]>([])
let pending: Promise<void> | null = null
let pendingFor: string | null = null

async function ensure(businessId: string | null | undefined): Promise<void> {
  if (!businessId) {
    list.value = []
    loadedFor.value = null
    return
  }
  if (loadedFor.value === businessId) return
  if (pending && pendingFor === businessId) return pending
  pendingFor = businessId
  pending = (async () => {
    let found: EarlyFeature[] = []
    let answered = true
    try {
      found = await myFeatures(businessId)
    } catch {
      answered = false
    }
    if (pendingFor === businessId) {
      list.value = found
      // A call that failed is asked again on the next screen, not remembered as "none".
      loadedFor.value = answered ? businessId : null
    }
  })()
  try {
    await pending
  } finally {
    if (pendingFor === businessId) pending = null
  }
}

export function useFeatures() {
  const business = useBusinessStore()
  const has = (feature: EarlyFeature) => loadedFor.value === business.current?.id && list.value.includes(feature)
  return {
    features: computed(() => (loadedFor.value === business.current?.id ? list.value : [])),
    has,
    ensure: () => ensure(business.current?.id),
  }
}

export function resetFeaturesForTests(): void {
  loadedFor.value = null
  list.value = []
  pending = null
  pendingFor = null
}
