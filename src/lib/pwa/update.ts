import { ref } from 'vue'

/**
 * New versions of the installed app. The service worker downloads a new version in the background;
 * it takes over only when the person taps "Update" (UpdateBanner), so nobody loses what they are
 * typing. Entries saved on the phone (IndexedDB) are kept across the reload.
 *
 * Without this, a phone that never fully closes the app could keep an old version for days,
 * including after a security fix.
 */
export const updateReady = ref(false)

let applyUpdate: ((reloadPage?: boolean) => Promise<void>) | null = null

/** Looks for a new version every hour while the app is open, and whenever it comes back into view. */
const CHECK_EVERY_MS = 60 * 60 * 1000

export async function startUpdateChecks(): Promise<void> {
  if (typeof window === 'undefined' || !('serviceWorker' in navigator)) return
  const { registerSW } = await import('virtual:pwa-register')
  applyUpdate = registerSW({
    immediate: true,
    onNeedRefresh() {
      updateReady.value = true
    },
    onRegisteredSW(_url, registration) {
      if (!registration) return
      const check = () => {
        if (navigator.onLine) void registration.update().catch(() => undefined)
      }
      window.setInterval(check, CHECK_EVERY_MS)
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible') check()
      })
    },
  })
}

/** Switches to the new version and reloads the page. */
export async function updateNow(): Promise<void> {
  updateReady.value = false
  if (applyUpdate) await applyUpdate(true)
  else window.location.reload()
}

export function updateLater(): void {
  updateReady.value = false
}
