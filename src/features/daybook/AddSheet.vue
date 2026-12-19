<script setup lang="ts">
/**
 * The panel that opens from the + button on a phone: four tiles for what a shop records most, and the
 * rest in a short row below, all in the lower half of the screen near the thumb that just pressed +.
 *
 * Whether it is open lives in the address (?add=1), so the phone's back button closes it,
 * like any other screen.
 */
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { RouterLink, useRoute, useRouter, type RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppIcon from '@/components/ui/AppIcon.vue'
import AddTiles from '@/features/daybook/AddTiles.vue'
import { useAddChoices } from '@/features/daybook/addChoices'

const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const { other } = useAddChoices()

const isOpen = computed(() => route.query.add === '1')
const tiles = ref<HTMLElement | null>(null)
/** True when this panel added the history entry, so closing can step back instead of adding another. */
let pushedHere = false

function withoutAdd() {
  const query = { ...route.query }
  delete query.add
  return query
}

async function open() {
  if (isOpen.value) return
  pushedHere = true
  await router.push({ query: { ...route.query, add: '1' } })
}

async function close() {
  if (!isOpen.value) return
  if (pushedHere && window.history.state?.back) {
    pushedHere = false
    router.back()
  } else {
    pushedHere = false
    await router.replace({ query: withoutAdd() })
  }
}

function toggle() {
  void (isOpen.value ? close() : open())
}

/** Go to a choice in place of the panel's history entry, so Back from that form returns to the page underneath. */
async function choose(to: RouteLocationRaw) {
  pushedHere = false
  await router.replace(to)
}

function onKey(event: KeyboardEvent) {
  if (event.key === 'Escape') void close()
}

watch(
  isOpen,
  async (value) => {
    document.body.style.overflow = value ? 'hidden' : ''
    if (value) {
      window.addEventListener('keydown', onKey)
      await nextTick()
      tiles.value?.querySelector<HTMLElement>('a')?.focus()
    } else {
      window.removeEventListener('keydown', onKey)
    }
  },
  { immediate: true },
)

onBeforeUnmount(() => {
  document.body.style.overflow = ''
  window.removeEventListener('keydown', onKey)
})

defineExpose({ toggle, isOpen })
</script>

<template>
  <Transition
    enter-active-class="motion-safe:transition-opacity motion-safe:duration-150"
    enter-from-class="opacity-0"
    leave-active-class="motion-safe:transition-opacity motion-safe:duration-100"
    leave-to-class="opacity-0"
  >
    <div v-if="isOpen" class="no-print md:hidden fixed inset-0 z-40">
      <!-- Tapping the dimmed page closes the panel. Screen readers and keyboards use the × or Escape instead. -->
      <button type="button" class="absolute inset-0 bg-slate-900/50" aria-hidden="true" tabindex="-1" @click="close" />

      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="add-sheet-title"
        class="absolute inset-x-0 bottom-[calc(4rem+env(safe-area-inset-bottom))] rounded-t-3xl bg-white px-4 pt-3 pb-4 shadow-2xl space-y-3 max-h-[calc(100dvh-6rem)] overflow-y-auto"
      >
        <div class="flex items-center justify-between gap-3">
          <h2 id="add-sheet-title" class="text-xl font-bold text-slate-900">{{ t('add.title') }}</h2>
          <button
            type="button"
            class="size-11 shrink-0 rounded-full bg-slate-100 text-slate-900 hover:bg-slate-200 flex items-center justify-center"
            :aria-label="t('app.close')"
            data-testid="add-sheet-close"
            @click="close"
          >
            <AppIcon name="plus" class="size-5 rotate-45" />
          </button>
        </div>

        <div ref="tiles"><AddTiles capture @choose="choose" /></div>

        <!-- Less common, so smaller; in view without opening anything. -->
        <ul class="grid grid-cols-2 gap-2" :aria-label="t('add.other')">
          <li v-for="item in other" :key="item.label" class="min-w-0">
            <RouterLink
              :to="item.to"
              class="flex h-full min-h-11 items-center gap-2 rounded-xl bg-slate-100 px-3 py-1.5 text-sm font-semibold leading-tight text-slate-800 hover:bg-slate-200"
              @click.prevent="choose(item.to)"
            >
              <AppIcon :name="item.icon" class="size-5 shrink-0 text-slate-600" />
              <span class="min-w-0 break-words">{{ item.label }}</span>
            </RouterLink>
          </li>
        </ul>
      </div>
    </div>
  </Transition>
</template>
