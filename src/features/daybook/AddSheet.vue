<script setup lang="ts">
/**
 * The panel that opens from the + button on a phone. Money in and Money out sit at the bottom,
 * right above the thumb that just pressed +, so recording a sale needs no reach to the top.
 *
 * Whether it is open lives in the address (?add=1), so the phone's back button closes it,
 * like any other screen.
 */
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { RouterLink, useRoute, useRouter, type RouteLocationRaw } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { useAddChoices } from '@/features/daybook/addChoices'

const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const { main, other } = useAddChoices()

const isOpen = computed(() => route.query.add === '1')
const showOther = ref(false)
const firstChoice = ref<HTMLElement | null>(null)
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
      firstChoice.value?.focus()
    } else {
      window.removeEventListener('keydown', onKey)
      showOther.value = false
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
        <div class="mx-auto h-1.5 w-10 rounded-full bg-slate-300" aria-hidden="true" />
        <h2 id="add-sheet-title" class="sr-only">{{ t('nav.add') }}</h2>

        <!-- Less frequent choices sit above, so the two big buttons stay nearest the thumb. -->
        <button
          type="button"
          class="w-full flex items-center justify-between rounded-xl px-3 min-h-12 text-sm font-semibold text-slate-700 hover:bg-slate-50"
          :aria-expanded="showOther"
          aria-controls="add-sheet-other"
          @click="showOther = !showOther"
        >
          {{ t('add.other') }}
          <span aria-hidden="true" class="text-lg leading-none" :class="showOther ? 'rotate-180' : ''">▾</span>
        </button>
        <ul
          v-show="showOther"
          id="add-sheet-other"
          class="divide-y divide-slate-200 rounded-xl border border-slate-200"
        >
          <li v-for="item in other" :key="item.label">
            <RouterLink
              :to="item.to"
              class="block px-4 py-3 min-h-14 hover:bg-slate-50"
              @click.prevent="choose(item.to)"
            >
              <span class="block font-semibold text-slate-900">{{ item.label }}</span>
              <span class="block text-sm text-slate-600">{{ item.hint }}</span>
            </RouterLink>
          </li>
        </ul>

        <div class="grid grid-cols-2 gap-3">
          <RouterLink
            v-for="(item, index) in main"
            :key="item.label"
            :ref="(el) => { if (index === 0) firstChoice = (el as { $el?: HTMLElement } | null)?.$el ?? null }"
            :to="item.to"
            class="rounded-2xl px-4 py-5 min-h-32 flex flex-col justify-between text-white shadow-sm"
            :class="item.tone === 'in' ? 'bg-emerald-700 hover:bg-emerald-800' : 'bg-rose-700 hover:bg-rose-800'"
            @click.prevent="choose(item.to)"
          >
            <span class="text-3xl font-bold leading-none" aria-hidden="true">{{ item.tone === 'in' ? '+' : '−' }}</span>
            <span>
              <span class="block text-lg font-bold">{{ item.label }}</span>
              <span class="block text-sm text-white/85">{{ item.hint }}</span>
            </span>
          </RouterLink>
        </div>
      </div>
    </div>
  </Transition>
</template>
