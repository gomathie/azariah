import { onBeforeUnmount, onMounted, ref, watch, type Ref } from 'vue'
import { useRoute } from 'vue-router'
import { RpcError } from '@/lib/supabase/rpc'

/**
 * A page someone opens by link, without signing in. The database answers only for an active, unguessable
 * code; anything else is said plainly. The page asks search engines not to list it.
 */
export function useSharedLink<T>(fetch: (token: string) => Promise<T | null>) {
  const route = useRoute()
  const data = ref<T | null>(null) as Ref<T | null>
  const loading = ref(true)
  const problem = ref<'missing' | 'network' | null>(null)

  watch(
    () => route.params.token,
    async (token) => {
      if (typeof token !== 'string') return
      loading.value = true
      problem.value = null
      try {
        data.value = await fetch(token)
        if (!data.value) problem.value = 'missing'
      } catch (e) {
        data.value = null
        problem.value = e instanceof RpcError && e.code === 'network' ? 'network' : 'missing'
      } finally {
        loading.value = false
      }
    },
    { immediate: true },
  )

  let robots: HTMLMetaElement | null = null
  onMounted(() => {
    robots = document.createElement('meta')
    robots.name = 'robots'
    robots.content = 'noindex, nofollow'
    document.head.appendChild(robots)
  })
  onBeforeUnmount(() => robots?.remove())

  return { data, loading, problem }
}
