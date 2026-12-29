<script setup lang="ts">
import { useGameUsage } from '@/features/usage/usage'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import AppIcon from '@/components/ui/AppIcon.vue'
import PageHeader from '@/components/ui/PageHeader.vue'

const PLAYER_IDS = ['red', 'green', 'yellow', 'blue'] as const
type Player = (typeof PLAYER_IDS)[number]
type Point = { x: number; y: number }
type GamePieces = Record<Player, number[]>

const START: Record<Player, number> = { red: 0, green: 13, yellow: 26, blue: 39 }
const COLORS: Record<Player, { fill: string; pale: string }> = {
  red: { fill: '#dc2626', pale: '#fee2e2' },
  green: { fill: '#059669', pale: '#d1fae5' },
  yellow: { fill: '#eab308', pale: '#fef3c7' },
  blue: { fill: '#2563eb', pale: '#dbeafe' },
}
const YARDS: Record<Player, Point[]> = {
  red: [{ x: 46, y: 46 }, { x: 76, y: 46 }, { x: 46, y: 76 }, { x: 76, y: 76 }],
  green: [{ x: 324, y: 46 }, { x: 354, y: 46 }, { x: 324, y: 76 }, { x: 354, y: 76 }],
  yellow: [{ x: 324, y: 324 }, { x: 354, y: 324 }, { x: 324, y: 354 }, { x: 354, y: 354 }],
  blue: [{ x: 46, y: 324 }, { x: 76, y: 324 }, { x: 46, y: 354 }, { x: 76, y: 354 }],
}
const BASES: Record<Player, { x: number; y: number; label: string }> = {
  red: { x: 16, y: 16, label: 'games.ludo.players.red' },
  green: { x: 284, y: 16, label: 'games.ludo.players.green' },
  yellow: { x: 284, y: 284, label: 'games.ludo.players.yellow' },
  blue: { x: 16, y: 284, label: 'games.ludo.players.blue' },
}
const TRACK: Point[] = Array.from({ length: 52 }, (_, index) => {
  const side = Math.floor(index / 13)
  const step = index % 13
  const offset = step * (160 / 13)
  if (side === 0) return { x: 120 + offset, y: 120 }
  if (side === 1) return { x: 280, y: 120 + offset }
  if (side === 2) return { x: 280 - offset, y: 280 }
  return { x: 120, y: 280 - offset }
})
const SAFE = new Set([0, 8, 13, 21, 26, 34, 39, 47])
const tokenOffsets: Point[] = [
  { x: -5, y: -5 }, { x: 5, y: -5 }, { x: -5, y: 5 }, { x: 5, y: 5 },
]

const { t } = useI18n()
const turn = ref(0)
const dice = ref<number | null>(null)
const choices = ref<number[]>([])
const notice = ref<{ key: string; params?: Record<string, string | number> } | null>(null)
const pieces = ref<GamePieces>(newGame())
let computerTimer: ReturnType<typeof setTimeout> | undefined

function newGame(): GamePieces {
  return { red: [-1, -1, -1, -1], green: [-1, -1, -1, -1], yellow: [-1, -1, -1, -1], blue: [-1, -1, -1, -1] }
}

const currentPlayer = computed<Player>(() => PLAYER_IDS[turn.value] ?? 'red')
const winner = computed<Player | null>(() => PLAYER_IDS.find((player) => pieces.value[player].every((progress) => progress === 57)) ?? null)
const canRoll = computed(() => currentPlayer.value === 'red' && choices.value.length === 0 && winner.value === null)

const status = computed(() => {
  if (winner.value) return t('games.ludo.winner', { player: t(BASES[winner.value].label) })
  if (notice.value) return notice.value.params ? t(notice.value.key, notice.value.params) : t(notice.value.key)
  if (choices.value.length > 0) return t('games.ludo.choosePiece', { roll: dice.value ?? 0 })
  if (currentPlayer.value === 'red') return t('games.ludo.yourTurn')
  return t('games.ludo.computerTurn', { player: t(BASES[currentPlayer.value].label) })
})

function trackIndex(player: Player, progress: number): number {
  return (START[player] + progress) % TRACK.length
}

function homeLane(player: Player, step: number): Point {
  const start = TRACK[START[player]] ?? { x: 200, y: 200 }
  const ratio = step / 5
  return { x: start.x + (200 - start.x) * ratio, y: start.y + (200 - start.y) * ratio }
}

function positionFor(player: Player, progress: number, pieceIndex: number): Point {
  const offset = tokenOffsets[pieceIndex] ?? { x: 0, y: 0 }
  if (progress < 0) {
    const yard = YARDS[player][pieceIndex] ?? YARDS[player][0]!
    return { x: yard.x + offset.x, y: yard.y + offset.y }
  }
  const base = progress < 52 ? TRACK[trackIndex(player, progress)] : homeLane(player, progress - 52)
  return { x: (base?.x ?? 200) + offset.x, y: (base?.y ?? 200) + offset.y }
}

function possibleMoves(player: Player, roll: number): number[] {
  return pieces.value[player].flatMap((progress, index) => {
    if (progress === 57 || (progress < 0 && roll !== 6) || (progress >= 0 && progress + roll > 57)) return []
    return [index]
  })
}

function randomPick<T>(values: T[]): T {
  return values[Math.floor(Math.random() * values.length)]!
}

function scoreComputerMove(player: Player, pieceIndex: number, roll: number): number {
  const before = pieces.value[player][pieceIndex] ?? -1
  const after = before < 0 ? 0 : before + roll
  if (after === 57) return 1000
  if (after >= 0 && after < 52 && !SAFE.has(trackIndex(player, after))) {
    const landing = trackIndex(player, after)
    const capture = PLAYER_IDS.some((other) => other !== player
      && pieces.value[other].some((otherProgress) => otherProgress >= 0 && otherProgress < 52 && trackIndex(other, otherProgress) === landing))
    if (capture) return 500 + after
  }
  if (before < 0) return 200
  return after
}

function chooseComputerPiece(player: Player, legal: number[], roll: number): number {
  const highest = Math.max(...legal.map((index) => scoreComputerMove(player, index, roll)))
  return randomPick(legal.filter((index) => scoreComputerMove(player, index, roll) === highest))
}

function applyMove(player: Player, pieceIndex: number, roll: number) {
  const before = pieces.value[player][pieceIndex] ?? -1
  const after = before < 0 ? 0 : before + roll
  pieces.value[player][pieceIndex] = after

  if (after >= 0 && after < 52) {
    const landing = trackIndex(player, after)
    if (!SAFE.has(landing)) {
      for (const other of PLAYER_IDS) {
        if (other === player) continue
        pieces.value[other] = pieces.value[other].map((progress) =>
          progress >= 0 && progress < 52 && trackIndex(other, progress) === landing ? -1 : progress,
        )
      }
    }
  }
  choices.value = []
  notice.value = null
  if (winner.value) return
  if (roll !== 6) turn.value = (turn.value + 1) % PLAYER_IDS.length
}

function rollDice() {
  if (!canRoll.value) return
  const roll = Math.floor(Math.random() * 6) + 1
  dice.value = roll
  choices.value = possibleMoves('red', roll)
  if (choices.value.length === 0) {
    notice.value = { key: 'games.ludo.noMove' }
    turn.value = (turn.value + (roll === 6 ? 0 : 1)) % PLAYER_IDS.length
  }
}

function moveRedPiece(pieceIndex: number) {
  if (currentPlayer.value !== 'red' || !choices.value.includes(pieceIndex) || dice.value === null) return
  applyMove('red', pieceIndex, dice.value)
}

function computerTurn() {
  if (currentPlayer.value === 'red' || winner.value) return
  const player = currentPlayer.value
  const roll = Math.floor(Math.random() * 6) + 1
  dice.value = roll
  const legal = possibleMoves(player, roll)
  if (legal.length === 0) {
    if (roll !== 6) turn.value = (turn.value + 1) % PLAYER_IDS.length
    else computerTimer = setTimeout(computerTurn, 500)
    return
  }
  applyMove(player, chooseComputerPiece(player, legal, roll), roll)
  if (!winner.value && turn.value !== 0) computerTimer = setTimeout(computerTurn, 500)
}

watch(turn, () => {
  clearTimeout(computerTimer)
  notice.value = null
  if (currentPlayer.value !== 'red' && !winner.value) computerTimer = setTimeout(computerTurn, 600)
})

function restart() {
  recordGameStart()
  clearTimeout(computerTimer)
  pieces.value = newGame()
  turn.value = 0
  dice.value = null
  choices.value = []
  notice.value = null
}

onBeforeUnmount(() => clearTimeout(computerTimer))
const recordGameStart = useGameUsage('ludo')
</script>

<template>
  <PageHeader :title="t('games.ludo.title')" back />
  <main class="p-4 md:p-6 max-w-xl mx-auto space-y-4">
    <section class="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-sm">
      <div class="bg-brand-50 px-4 py-4 flex items-center gap-3">
        <span class="size-12 shrink-0 rounded-xl bg-white text-brand-700 flex items-center justify-center shadow-sm">
          <AppIcon name="dice" class="size-7" />
        </span>
        <div class="min-w-0">
          <h2 class="text-lg font-semibold text-slate-900">{{ t('games.ludo.title') }}</h2>
          <p class="text-sm text-slate-600">{{ t('games.ludo.hint') }}</p>
        </div>
      </div>

      <div class="p-3 sm:p-5 space-y-4">
        <svg viewBox="0 0 400 400" class="w-full max-w-[25rem] mx-auto rounded-2xl border border-slate-200 bg-white" role="img" :aria-label="t('games.ludo.board')">
          <rect x="8" y="8" width="384" height="384" rx="22" fill="#fff" />
          <g v-for="player in PLAYER_IDS" :key="player">
            <rect :x="BASES[player].x" :y="BASES[player].y" width="100" height="100" rx="16" :fill="COLORS[player].pale" />
            <rect :x="BASES[player].x + 14" :y="BASES[player].y + 14" width="72" height="72" rx="14" fill="#fff" fill-opacity=".78" />
            <circle v-for="(yard, index) in YARDS[player]" :key="`${player}-yard-${index}`" :cx="yard.x" :cy="yard.y" r="11" fill="#fff" :stroke="COLORS[player].fill" stroke-width="2" />
          </g>

          <polyline :points="[...TRACK, TRACK[0]!].map((point) => `${point.x},${point.y}`).join(' ')" fill="none" stroke="#cbd5e1" stroke-width="1.5" />
          <rect
            v-for="(point, index) in TRACK"
            :key="`track-${index}`"
            :x="point.x - 9"
            :y="point.y - 9"
            width="18"
            height="18"
            rx="3"
            :fill="SAFE.has(index) ? '#ecfdf5' : '#fff'"
            :stroke="SAFE.has(index) ? '#6ee7b7' : '#cbd5e1'"
            stroke-width="1.5"
          />

          <g v-for="player in PLAYER_IDS" :key="`${player}-lane`">
            <circle v-for="step in 5" :key="step" :cx="homeLane(player, step).x" :cy="homeLane(player, step).y" r="8" :fill="COLORS[player].pale" :stroke="COLORS[player].fill" stroke-width="1.5" />
          </g>
          <polygon points="200,174 226,200 200,226 174,200" fill="#f1f5f9" stroke="#94a3b8" stroke-width="1.5" />
          <path d="M200 174 200 200 174 200z" fill="#dc2626" />
          <path d="M200 174 226 200 200 200z" fill="#059669" />
          <path d="M226 200 200 226 200 200z" fill="#eab308" />
          <path d="M200 226 174 200 200 200z" fill="#2563eb" />

          <g v-for="player in PLAYER_IDS" :key="`${player}-pieces`">
            <circle
              v-for="(progress, pieceIndex) in pieces[player]"
              :key="`${player}-${pieceIndex}`"
              :cx="positionFor(player, progress, pieceIndex).x"
              :cy="positionFor(player, progress, pieceIndex).y"
              r="10"
              :fill="COLORS[player].fill"
              stroke="#fff"
              stroke-width="2.5"
            />
          </g>
        </svg>

        <div class="flex items-center justify-center gap-3">
          <p class="min-h-12 flex items-center rounded-xl bg-emerald-50 px-4 font-semibold text-emerald-900" role="status" aria-live="polite">
            {{ status }}
          </p>
          <span class="size-12 shrink-0 rounded-xl border-2 border-slate-300 bg-white flex items-center justify-center text-xl font-bold text-slate-900" :aria-label="t('games.ludo.diceValue', { value: dice ?? '–' })">
            {{ dice ?? '–' }}
          </span>
        </div>

        <div v-if="currentPlayer === 'red' && choices.length > 0" class="space-y-2">
          <p class="text-center text-sm text-slate-600">{{ t('games.ludo.choosePiece', { roll: dice }) }}</p>
          <div class="grid grid-cols-2 gap-2">
            <button
              v-for="pieceIndex in choices"
              :key="pieceIndex"
              type="button"
              class="min-h-11 rounded-xl border border-red-200 bg-red-50 px-3 font-medium text-red-900 hover:bg-red-100 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-red-700"
              :data-testid="`ludo-piece-${pieceIndex + 1}`"
              @click="moveRedPiece(pieceIndex)"
            >
              {{ t('games.ludo.movePiece', { piece: pieceIndex + 1 }) }}
            </button>
          </div>
        </div>

        <button
          type="button"
          class="w-full min-h-12 rounded-xl bg-emerald-700 text-white font-semibold hover:bg-emerald-800 disabled:cursor-not-allowed disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-emerald-800"
          :disabled="!canRoll"
          data-testid="ludo-roll"
          @click="rollDice"
        >
          {{ t('games.ludo.roll') }}
        </button>
        <button type="button" class="w-full min-h-11 text-sm font-medium text-brand-800 underline" data-testid="ludo-restart" @click="restart">
          {{ t('games.ludo.playAgain') }}
        </button>
      </div>
    </section>
  </main>
</template>
