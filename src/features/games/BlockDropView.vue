<script setup lang="ts">
import { useGameUsage } from '@/features/usage/usage'
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import PageHeader from '@/components/ui/PageHeader.vue'

type ShapeName = 'I' | 'O' | 'T' | 'L' | 'J' | 'S' | 'Z'
type Cell = [number, number]
type GamePiece = { shape: ShapeName; cells: Cell[]; x: number; y: number }
type Board = (ShapeName | null)[][]

const WIDTH = 10
const HEIGHT = 20
const COLORS: Record<ShapeName, string> = {
  I: '#22d3ee', O: '#facc15', T: '#a855f7', L: '#f97316', J: '#3b82f6', S: '#22c55e', Z: '#ef4444',
}
const SHAPES: Record<ShapeName, Cell[]> = {
  I: [[0, 1], [1, 1], [2, 1], [3, 1]],
  O: [[0, 0], [1, 0], [0, 1], [1, 1]],
  T: [[0, 0], [1, 0], [2, 0], [1, 1]],
  L: [[0, 0], [0, 1], [0, 2], [1, 2]],
  J: [[1, 0], [1, 1], [0, 2], [1, 2]],
  S: [[1, 0], [2, 0], [0, 1], [1, 1]],
  Z: [[0, 0], [1, 0], [1, 1], [2, 1]],
}
const EMPTY_BOARD = (): Board => Array.from({ length: HEIGHT }, () => Array<ShapeName | null>(WIDTH).fill(null))

const { t } = useI18n()
let bag: ShapeName[] = []
let timer: ReturnType<typeof setInterval> | undefined
const board = ref<Board>(EMPTY_BOARD())
const score = ref(0)
const lines = ref(0)
const gameOver = ref(false)
const active = ref<GamePiece>(makePiece(drawShape()))
const nextShape = ref<ShapeName>(drawShape())
const status = computed(() => gameOver.value ? t('games.blockDrop.gameOver') : t('games.blockDrop.playing'))

function drawShape(): ShapeName {
  if (bag.length === 0) {
    bag = Object.keys(SHAPES) as ShapeName[]
    for (let index = bag.length - 1; index > 0; index -= 1) {
      const other = Math.floor(Math.random() * (index + 1))
      ;[bag[index], bag[other]] = [bag[other]!, bag[index]!]
    }
  }
  return bag.pop() ?? 'T'
}

function makePiece(shape: ShapeName): GamePiece {
  return { shape, cells: SHAPES[shape].map(([x, y]) => [x, y]), x: 3, y: 0 }
}

function occupiedCells(piece: GamePiece): Cell[] {
  return piece.cells.map(([x, y]) => [piece.x + x, piece.y + y])
}

function canPlace(piece: GamePiece): boolean {
  return occupiedCells(piece).every(([x, y]) =>
    x >= 0 && x < WIDTH && y >= 0 && y < HEIGHT && board.value[y]?.[x] === null,
  )
}

function renderedBoard(): Board {
  const view = board.value.map((row) => [...row])
  if (!gameOver.value) {
    for (const [x, y] of occupiedCells(active.value)) {
      if (view[y] && x >= 0 && x < WIDTH) view[y]![x] = active.value.shape
    }
  }
  return view
}

const cells = computed(renderedBoard)
const previewCells = computed(() => new Set(SHAPES[nextShape.value].map(([x, y]) => `${x},${y}`)))

function move(dx: number, dy: number): boolean {
  if (gameOver.value) return false
  const candidate = { ...active.value, x: active.value.x + dx, y: active.value.y + dy }
  if (!canPlace(candidate)) return false
  active.value = candidate
  return true
}

function rotate() {
  if (gameOver.value || active.value.shape === 'O') return
  const height = Math.max(...active.value.cells.map(([, y]) => y)) + 1
  const rotated = active.value.cells.map(([x, y]) => [height - 1 - y, x] as Cell)
  const candidate = { ...active.value, cells: rotated }
  if (canPlace(candidate)) active.value = candidate
}

function lockPiece() {
  const locked = board.value.map((row) => [...row])
  for (const [x, y] of occupiedCells(active.value)) {
    if (y >= 0 && y < HEIGHT && x >= 0 && x < WIDTH) locked[y]![x] = active.value.shape
  }
  const remaining = locked.filter((row) => row.some((cell) => cell === null))
  const cleared = HEIGHT - remaining.length
  board.value = [...Array.from({ length: cleared }, () => Array<ShapeName | null>(WIDTH).fill(null)), ...remaining]
  if (cleared > 0) {
    lines.value += cleared
    score.value += [0, 100, 300, 500, 800][cleared] ?? cleared * 200
  }

  active.value = makePiece(nextShape.value)
  nextShape.value = drawShape()
  if (!canPlace(active.value)) gameOver.value = true
}

function tick() {
  if (!move(0, 1)) lockPiece()
}

function drop() {
  if (gameOver.value) return
  while (move(0, 1)) {
    // Keep moving until the piece reaches the bottom or another block.
  }
  lockPiece()
}

function newGame() {
  recordGameStart()
  board.value = EMPTY_BOARD()
  score.value = 0
  lines.value = 0
  gameOver.value = false
  bag = []
  active.value = makePiece(drawShape())
  nextShape.value = drawShape()
}

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'ArrowLeft') {
    event.preventDefault()
    move(-1, 0)
  } else if (event.key === 'ArrowRight') {
    event.preventDefault()
    move(1, 0)
  } else if (event.key === 'ArrowDown') {
    event.preventDefault()
    tick()
  } else if (event.key === 'ArrowUp' || event.key.toLowerCase() === 'x') {
    event.preventDefault()
    rotate()
  } else if (event.code === 'Space') {
    event.preventDefault()
    drop()
  }
}

onMounted(() => {
  window.addEventListener('keydown', onKeydown)
  timer = setInterval(tick, 650)
})
onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKeydown)
  if (timer) clearInterval(timer)
})
const recordGameStart = useGameUsage('block_drop')
</script>

<template>
  <PageHeader :title="t('games.blockDrop.title')" back />
  <main class="p-4 md:p-6 max-w-5xl mx-auto">
    <header class="mb-4 flex items-center gap-3">
          <span class="size-12 shrink-0 rounded-2xl bg-brand-50 text-brand-800 flex items-center justify-center"><AppIcon name="blocks" class="size-7" /></span>
      <div>
        <h2 class="text-xl font-semibold text-slate-900">{{ t('games.blockDrop.title') }}</h2>
        <p class="text-sm text-slate-600">{{ t('games.blockDrop.hint') }}</p>
      </div>
    </header>

    <section class="rounded-2xl border border-slate-200 bg-white p-3 sm:p-5 shadow-sm">
      <div class="grid grid-cols-1 md:grid-cols-[minmax(0,1fr)_13rem] gap-5 items-start">
        <div
          class="w-full max-w-[22rem] mx-auto overflow-hidden rounded-xl border border-slate-700 bg-slate-950 grid grid-cols-10 grid-rows-20 aspect-[1/2]"
          role="img"
          :aria-label="t('games.blockDrop.board', { score, lines })"
          data-testid="block-drop-board"
        >
          <span
            v-for="(cell, index) in cells.flat()"
            :key="index"
            class="border border-slate-800"
            :class="cell ? 'rounded-sm border-slate-950/40' : ''"
            :style="cell ? { backgroundColor: COLORS[cell] } : undefined"
          />
        </div>

        <aside class="space-y-3">
          <section class="rounded-2xl bg-emerald-50 p-4 flex items-center justify-between md:block">
            <h3 class="font-semibold text-slate-900">{{ t('games.blockDrop.next') }}</h3>
            <div class="mt-2 grid grid-cols-4 grid-rows-4 gap-1 size-20" :aria-label="t('games.blockDrop.nextPiece')">
              <span
                v-for="(_, index) in 16"
                :key="index"
                class="rounded-sm"
                :style="previewCells.has(`${index % 4},${Math.floor(index / 4)}`) ? { backgroundColor: COLORS[nextShape] } : undefined"
              />
            </div>
          </section>

          <section class="rounded-2xl bg-slate-900 px-4 py-3 text-white flex items-center justify-between md:block">
            <div>
              <h3 class="text-sm font-semibold text-slate-200">{{ t('games.blockDrop.score') }}</h3>
              <p class="text-3xl font-bold tabular-nums" data-testid="block-drop-score">{{ score }}</p>
            </div>
            <p class="text-sm text-slate-200">{{ t('games.blockDrop.lines', { count: lines }) }}</p>
          </section>

          <div class="grid grid-cols-3 gap-2">
            <button type="button" class="min-h-14 rounded-xl bg-emerald-50 px-2 text-sm font-semibold text-emerald-950 hover:bg-emerald-100 disabled:cursor-not-allowed disabled:opacity-50" :disabled="gameOver" :aria-label="t('games.blockDrop.rotate')" data-testid="block-drop-rotate" @click="rotate">
              <span aria-hidden="true" class="block text-xl">↻</span>{{ t('games.blockDrop.rotate') }}
            </button>
            <button type="button" class="min-h-14 rounded-xl bg-emerald-50 px-2 text-sm font-semibold text-emerald-950 hover:bg-emerald-100 disabled:cursor-not-allowed disabled:opacity-50" :disabled="gameOver" :aria-label="t('games.blockDrop.left')" data-testid="block-drop-left" @click="move(-1, 0)">
              <span aria-hidden="true" class="block text-xl">←</span>{{ t('games.blockDrop.left') }}
            </button>
            <button type="button" class="min-h-14 rounded-xl bg-emerald-50 px-2 text-sm font-semibold text-emerald-950 hover:bg-emerald-100 disabled:cursor-not-allowed disabled:opacity-50" :disabled="gameOver" :aria-label="t('games.blockDrop.right')" data-testid="block-drop-right" @click="move(1, 0)">
              <span aria-hidden="true" class="block text-xl">→</span>{{ t('games.blockDrop.right') }}
            </button>
          </div>
          <AppButton block :disabled="gameOver" data-testid="block-drop-drop" @click="drop">{{ t('games.blockDrop.drop') }}</AppButton>
          <p class="rounded-xl bg-emerald-50 px-3 py-2 text-sm font-medium text-emerald-950" role="status" aria-live="polite" data-testid="block-drop-status">
            {{ status }}
          </p>
          <AppButton block variant="secondary" data-testid="block-drop-new" @click="newGame">{{ t('games.blockDrop.newGame') }}</AppButton>
          <p class="text-xs text-slate-500">{{ t('games.blockDrop.controlsHint') }}</p>
        </aside>
      </div>
    </section>
  </main>
</template>
