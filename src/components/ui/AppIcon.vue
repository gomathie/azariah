<script setup lang="ts">
/**
 * Line icons drawn for Azaria, inline so they cost no extra request and work offline.
 * Icons are decoration: the text next to them carries the meaning, so they are hidden from screen readers.
 */
export type IconName =
  | 'home'
  | 'book'
  | 'plus'
  | 'people'
  | 'report'
  | 'settings'
  | 'sale'
  | 'expense'
  | 'stock'
  | 'payment'
  | 'transfer'
  | 'owner'
  | 'undo'
  | 'flag'
  | 'paper'
  | 'logout'
  | 'shield'
  | 'speaker'
  | 'check'
  | 'cash'
  | 'phone'
  | 'clock'
  | 'half'
  | 'backspace'
  | 'menu'
  | 'games'
  | 'dice'
  | 'blocks'

defineProps<{ name: IconName }>()

const PATHS: Record<IconName, string[]> = {
  home: ['M3 11.5 12 4l9 7.5', 'M5.5 10v9.5h13V10', 'M10 19.5v-5h4v5'],
  book: ['M5 4.5h12a2 2 0 0 1 2 2v13H7a2 2 0 0 1-2-2z', 'M5 17.5a2 2 0 0 1 2-2h12', 'M9 8.5h6', 'M9 11.5h4'],
  plus: ['M12 5v14', 'M5 12h14'],
  people: ['M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z', 'M2.5 20c0-3.3 2.9-5.5 6.5-5.5s6.5 2.2 6.5 5.5', 'M16 4.3a3.5 3.5 0 0 1 0 6.4', 'M18 14.8c2 .7 3.5 2.4 3.5 5.2'],
  report: ['M4.5 20V4', 'M4.5 20h15', 'M8.5 16v-4', 'M12.5 16V8', 'M16.5 16v-6'],
  settings: [
    'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
    'M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z',
  ],
  sale: ['M4 12.5 11.5 5H19v7.5L11.5 20z', 'M15 9h.01'],
  expense: ['M5 6.5h14v11H5z', 'M5 10h14', 'M8 14h3'],
  stock: ['M4 8.5 12 4l8 4.5v7L12 20l-8-4.5z', 'M4 8.5l8 4.5 8-4.5', 'M12 13v7'],
  payment: ['M12 4v12', 'M7 11l5 5 5-5', 'M5 20h14'],
  transfer: ['M4 8.5h14', 'M14.5 5 18 8.5 14.5 12', 'M20 15.5H6', 'M9.5 12 6 15.5 9.5 19'],
  owner: ['M12 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z', 'M5 20c0-3.3 3-5.5 7-5.5s7 2.2 7 5.5'],
  undo: ['M8 5 4 9l4 4', 'M4 9h10a5 5 0 0 1 0 10h-3'],
  flag: ['M6 21V4', 'M6 5h11l-2 4 2 4H6'],
  paper: ['M7 3.5h7l4 4v13H7z', 'M14 3.5v4h4', 'M10 12h5', 'M10 15.5h5'],
  logout: ['M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4', 'M16 17l5-5-5-5', 'M21 12H9'],
  shield: ['M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z'],
  speaker: ['M4 9.5v5h3.5L12 18.5v-13L7.5 9.5z', 'M15.5 9a4 4 0 0 1 0 6', 'M18 6.5a7.5 7.5 0 0 1 0 11'],
  check: ['M5 12.5 10 17.5 19 7'],
  cash: ['M3 7h18v10H3z', 'M12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z', 'M6 10v4', 'M18 10v4'],
  phone: ['M8 3h8a1.5 1.5 0 0 1 1.5 1.5v15A1.5 1.5 0 0 1 16 21H8a1.5 1.5 0 0 1-1.5-1.5v-15A1.5 1.5 0 0 1 8 3z', 'M11 18h2'],
  clock: ['M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z', 'M12 7.5V12l3 2'],
  half: ['M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z', 'M12 3v18', 'M12 7.5h6.7', 'M12 12h9', 'M12 16.5h6.7'],
  menu: ['M4 7h16', 'M4 12h16', 'M4 17h16'],
  games: ['M5 5h14v14H5z', 'M9.7 5v14', 'M14.3 5v14', 'M5 9.7h14', 'M5 14.3h14'],
  dice: ['M7 3.5h10a3.5 3.5 0 0 1 3.5 3.5v10a3.5 3.5 0 0 1-3.5 3.5H7A3.5 3.5 0 0 1 3.5 17V7A3.5 3.5 0 0 1 7 3.5z', 'M8 8h.01', 'M16 8h.01', 'M12 12h.01', 'M8 16h.01', 'M16 16h.01'],
  blocks: ['M4 5h7v6H4z', 'M13 5h7v6h-7z', 'M8.5 13h7v6h-7z'],
  backspace: ['M8.5 5H20v14H8.5L3 12z', 'M12 9.5l5 5', 'M17 9.5l-5 5'],
}
</script>

<template>
  <svg
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    stroke-width="1.8"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
    focusable="false"
  >
    <path v-for="d in PATHS[name]" :key="d" :d="d" />
  </svg>
</template>
