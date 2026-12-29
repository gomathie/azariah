<script setup lang="ts">
import { useFeatureUsage } from '@/features/usage/usage'
import { useI18n } from 'vue-i18n'
import { RouterLink } from 'vue-router'
import AppIcon from '@/components/ui/AppIcon.vue'
import PageHeader from '@/components/ui/PageHeader.vue'

const { t } = useI18n()
const games = [
  { id: 'ludo', route: 'game-ludo', icon: 'dice', title: 'games.ludo.title', hint: 'games.ludo.hint' },
  { id: 'blockDrop', route: 'game-block-drop', icon: 'blocks', title: 'games.blockDrop.title', hint: 'games.blockDrop.hint' },
  { id: 'ticTacToe', route: 'game-tic-tac-toe', icon: 'games', title: 'games.gameTitle', hint: 'games.gameHint' },
] as const
useFeatureUsage('games')
</script>

<template>
  <PageHeader :title="t('games.title')" />
  <main class="p-4 md:p-6 max-w-xl mx-auto space-y-5">
    <p class="text-slate-600">{{ t('games.intro') }}</p>
    <nav class="space-y-3" :aria-label="t('games.title')">
      <RouterLink
        v-for="game in games"
        :key="game.id"
        :to="{ name: game.route }"
        class="flex items-center gap-4 rounded-2xl border border-slate-200 bg-white p-4 min-h-24 shadow-sm hover:border-brand-300 hover:bg-brand-50 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-700"
        :data-testid="`game-${game.id}`"
      >
        <span class="size-14 shrink-0 rounded-2xl bg-brand-50 text-brand-700 flex items-center justify-center">
          <AppIcon :name="game.icon" class="size-8" />
        </span>
        <span class="min-w-0 flex-1">
          <span class="block font-semibold text-slate-900">{{ t(game.title) }}</span>
          <span class="block text-sm text-slate-600">{{ t(game.hint) }}</span>
        </span>
        <span aria-hidden="true" class="text-slate-400 text-xl leading-none">›</span>
      </RouterLink>
    </nav>
  </main>
</template>
