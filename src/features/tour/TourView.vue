<script setup lang="ts">
/**
 * A short tour in four screens: one picture, one sentence, a finger showing where to tap.
 * With a voice on the phone each screen is read aloud. It replaces reading the guide for a
 * person who would rather be shown.
 */
import { computed, onBeforeUnmount, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import AppIcon, { type IconName } from '@/components/ui/AppIcon.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { useEasyMode } from '@/features/easy/easyMode'
import { speak, speechState, stopSpeaking } from '@/utils/speak'

const { t, locale } = useI18n()
const router = useRouter()
const easy = useEasyMode()

const ALL_STEPS: { key: string; icon: IconName }[] = [
  { key: 'sale', icon: 'sale' },
  { key: 'spend', icon: 'expense' },
  { key: 'owes', icon: 'people' },
  { key: 'listen', icon: 'speaker' },
]
/** The speaker is part of Azaria Plus; a shop on the free plan is not shown that screen. */
const steps = computed(() => ALL_STEPS.filter((s) => s.key !== 'listen' || easy.hasPlus.value))
const at = ref(0)
const step = computed(() => steps.value[Math.min(at.value, steps.value.length - 1)]!)
const last = computed(() => at.value >= steps.value.length - 1)
const words = computed(() => `${t(`tour.${step.value.key}.title`)}. ${t(`tour.${step.value.key}.body`)}`)

/** Reads the screen that is showing. Called from a tap, which is what a browser needs before it speaks. */
function say() {
  if (speechState(locale.value) === 'ready') speak(words.value, locale.value)
}
function go(next: number) {
  at.value = Math.min(steps.value.length - 1, Math.max(0, next))
  say()
}
function finish(turnOn: boolean) {
  stopSpeaking()
  if (turnOn) easy.setOn(true)
  easy.finishTour()
  void router.replace({ name: 'home' })
}
onBeforeUnmount(stopSpeaking)
</script>

<template>
  <PageHeader :title="t('tour.title')" back />
  <section class="p-4 md:p-6 max-w-lg mx-auto space-y-5" data-testid="tour">
    <ol class="flex justify-center gap-2" :aria-label="t('tour.progress', { n: at + 1, total: steps.length })">
      <li v-for="(s, i) in steps" :key="s.key" class="h-2 w-8 rounded-full" :class="i <= at ? 'bg-brand-700' : 'bg-slate-300'" />
    </ol>

    <div class="rounded-3xl bg-white border border-slate-200 p-6 text-center space-y-4" aria-live="polite">
      <div class="relative mx-auto size-36 rounded-full bg-brand-50 text-brand-800 flex items-center justify-center">
        <AppIcon :name="step.icon" class="size-20" />
        <!-- The finger shows that this is something to tap. -->
        <span class="tour-finger absolute -bottom-3 -right-1 text-5xl" aria-hidden="true">👆</span>
      </div>
      <h2 class="text-2xl font-semibold text-slate-900 flex items-center justify-center gap-1">
        {{ t(`tour.${step.key}.title`) }}
        <ListenButton free :text="words" />
      </h2>
      <p class="text-lg text-slate-700">{{ t(`tour.${step.key}.body`) }}</p>
    </div>

    <div class="grid grid-cols-2 gap-3">
      <AppButton type="button" size="lg" variant="secondary" :disabled="at === 0" @click="go(at - 1)">{{ t('tour.back') }}</AppButton>
      <AppButton v-if="!last" type="button" size="lg" data-testid="tour-next" @click="go(at + 1)">{{ t('tour.next') }}</AppButton>
      <AppButton v-else type="button" size="lg" data-testid="tour-done" @click="finish(false)">{{ t('tour.done') }}</AppButton>
    </div>
    <AppButton v-if="last && easy.hasPlus.value && !easy.chosen.value" type="button" block size="lg" variant="secondary" data-testid="tour-easy" @click="finish(true)">
      {{ t('tour.turnOnEasy') }}
    </AppButton>
    <button v-if="!last" type="button" class="w-full min-h-11 text-sm text-slate-700 underline" @click="finish(false)">{{ t('tour.skip') }}</button>
  </section>
</template>

<style scoped>
.tour-finger {
  animation: tour-tap 1.4s ease-in-out infinite;
}
@keyframes tour-tap {
  0%, 100% { transform: translateY(0); }
  50% { transform: translateY(-10px); }
}
@media (prefers-reduced-motion: reduce) {
  .tour-finger { animation: none; }
}
</style>
