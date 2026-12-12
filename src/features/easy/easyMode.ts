import { computed, ref } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { usePlus } from '@/features/easy/plus'

/**
 * Easy mode: a simple Home and a sale recorded with pictures and a number pad. It is a choice
 * each person makes on their own phone (a shop's owner may want the full screens while a
 * helper wants the simple ones), so it is kept on the phone, per person, not in the shop's books.
 *
 * It is an aid of Azaria Plus. The choice is remembered when Plus lapses and comes back with it.
 */

export interface EasyChoice {
  /** The person switched easy mode on. */
  on: boolean
  /** The short tour was seen or put away, so it is not offered again. */
  tourDone: boolean
  /**
   * The person switched reading aloud off, in Settings under Azaria Plus. Reading aloud is on with Plus unless they do
   * (owner's word, 2026-12-13: Plus features work without visiting the Plus screen). The older `listenOn` key is ignored.
   */
  quiet: boolean
}

const KEY = (userId: string) => `azaria.easy.${userId}`
const NONE: EasyChoice = { on: false, tourDone: false, quiet: false }

export function readEasy(userId: string | null | undefined): EasyChoice {
  if (!userId) return { ...NONE }
  try {
    const raw = JSON.parse(localStorage.getItem(KEY(userId)) ?? 'null') as Partial<EasyChoice> | null
    return { on: raw?.on === true, tourDone: raw?.tourDone === true, quiet: raw?.quiet === true }
  } catch {
    return { ...NONE }
  }
}

export function writeEasy(userId: string | null | undefined, choice: EasyChoice): void {
  if (!userId) return
  try {
    localStorage.setItem(KEY(userId), JSON.stringify(choice))
  } catch {
    /* storage unavailable: the choice lasts until the page is closed */
  }
}

// One copy for the whole app, so the switch in Settings changes Home at once.
const choice = ref<EasyChoice>({ ...NONE })
const loadedFor = ref<string | null>(null)

export function useEasyMode() {
  const auth = useAuthStore()
  const { hasPlus } = usePlus()
  const userId = computed(() => auth.user?.id ?? null)

  if (loadedFor.value !== userId.value) {
    choice.value = readEasy(userId.value)
    loadedFor.value = userId.value
  }

  function save(patch: Partial<EasyChoice>) {
    choice.value = { ...choice.value, ...patch }
    writeEasy(userId.value, choice.value)
  }

  return {
    hasPlus,
    /** What the person chose, whether or not the shop has Plus today. */
    chosen: computed(() => choice.value.on),
    /** Easy screens are shown: chosen, and the shop has Plus. */
    active: computed(() => choice.value.on && hasPlus.value),
    tourDone: computed(() => choice.value.tourDone),
    /** Speaker buttons are shown: the shop has Plus and the person has not switched them off. */
    listening: computed(() => !choice.value.quiet && hasPlus.value),
    setListening: (on: boolean) => save({ quiet: !on }),
    setOn: (on: boolean) => save({ on }),
    finishTour: () => save({ tourDone: true }),
  }
}

/** For tests: forget the copy held in memory. */
export function resetEasyModeForTests(): void {
  choice.value = { ...NONE }
  loadedFor.value = null
}
