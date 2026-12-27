<script setup lang="ts">
import { computed, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'

type Mark = 'X' | 'O' | null

const { t } = useI18n()
const board = ref<Mark[]>(Array(9).fill(null))
const winningLines: [number, number, number][] = [
  [0, 1, 2], [3, 4, 5], [6, 7, 8],
  [0, 3, 6], [1, 4, 7], [2, 5, 8],
  [0, 4, 8], [2, 4, 6],
]

function winnerFor(cells: Mark[]): Mark {
  for (const [first, second, third] of winningLines) {
    if (cells[first] && cells[first] === cells[second] && cells[first] === cells[third]) return cells[first]
  }
  return null
}

const winner = computed(() => winnerFor(board.value))
const finished = computed(() => winner.value !== null || board.value.every((cell) => cell !== null))
const status = computed(() => {
  if (winner.value === 'X') return t('games.youWon')
  if (winner.value === 'O') return t('games.deviceWon')
  if (finished.value) return t('games.draw')
  return t('games.yourTurn')
})

function pick<T>(items: T[]): T {
  return items[Math.floor(Math.random() * items.length)]!
}

function computerMove(cells: Mark[]): Mark[] {
  const open = cells.flatMap((mark, index) => mark === null ? [index] : [])
  if (open.length === 0) return cells

  const winningMove = open.find((index) => {
    const next = [...cells]
    next[index] = 'O'
    return winnerFor(next) === 'O'
  })
  const blockingMove = open.find((index) => {
    const next = [...cells]
    next[index] = 'X'
    return winnerFor(next) === 'X'
  })
  const chosen = winningMove ?? blockingMove ?? (open.includes(4) ? 4 : undefined)
    ?? pick(open.filter((index) => [0, 2, 6, 8].includes(index)).length
      ? open.filter((index) => [0, 2, 6, 8].includes(index))
      : open)

  const next = [...cells]
  next[chosen] = 'O'
  return next
}

function play(index: number) {
  if (finished.value || board.value[index] !== null) return
  const next = [...board.value]
  next[index] = 'X'
  board.value = winnerFor(next) === 'X' || next.every((cell) => cell !== null) ? next : computerMove(next)
}

function squareLabel(index: number): string {
  const mark = board.value[index]
  const markName = mark === 'X' ? t('games.youMark') : mark === 'O' ? t('games.deviceMark') : t('games.empty')
  return t('games.square', { row: Math.floor(index / 3) + 1, column: index % 3 + 1, mark: markName })
}

function restart() {
  board.value = Array(9).fill(null)
}
</script>

<template>
  <PageHeader :title="t('games.title')" />
  <main class="p-4 md:p-6 max-w-xl mx-auto space-y-5">
    <section class="rounded-2xl bg-white border border-slate-200 p-5 sm:p-6 shadow-sm">
      <p class="text-sm text-slate-600">{{ t('games.intro') }}</p>
      <div class="mt-5 rounded-2xl bg-brand-50 border border-brand-100 p-4 sm:p-5">
        <h2 class="text-lg font-semibold text-slate-900">{{ t('games.gameTitle') }}</h2>
        <p class="mt-1 text-sm text-slate-600">{{ t('games.gameHint') }}</p>

        <p class="mt-5 min-h-6 font-semibold text-brand-900" role="status" aria-live="polite">{{ status }}</p>
        <div class="mt-3 grid grid-cols-3 gap-2 max-w-80 mx-auto" role="group" :aria-label="t('games.board')">
          <button
            v-for="(mark, index) in board"
            :key="index"
            type="button"
            class="aspect-square rounded-xl bg-white border-2 border-brand-200 text-4xl sm:text-5xl font-bold text-brand-800 shadow-sm hover:bg-brand-100 disabled:cursor-default disabled:hover:bg-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-700"
            :aria-label="squareLabel(index)"
            :disabled="finished || mark !== null"
            @click="play(index)"
          >
            {{ mark }}
          </button>
        </div>
        <button
          type="button"
          class="mt-5 w-full min-h-12 rounded-xl bg-brand-700 text-white font-semibold hover:bg-brand-800 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-800"
          @click="restart"
        >
          {{ t('games.playAgain') }}
        </button>
      </div>
    </section>
  </main>
</template>
