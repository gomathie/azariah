<script setup lang="ts">
/**
 * A speaker button that reads a piece of text aloud in the chosen language (Azaria Plus).
 * Shown only where it can work: hidden without Plus, until the person switches it on in
 * Settings (under Azaria Plus), or on a phone that cannot speak;
 * shown but switched off in Twi, with the reason, until recorded Twi clips exist.
 */
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import AppIcon from '@/components/ui/AppIcon.vue'
import { useEasyMode } from '@/features/easy/easyMode'
import { speak, speechState } from '@/utils/speak'

const props = defineProps<{
  /** What to say. For money, pass words from `moneyForSpeech`, not the figure. */
  text: string
  /** Works for everyone, with or without Plus (the upgrade screen and the tour use this). */
  free?: boolean
  /** On a dark background. */
  light?: boolean
}>()

const { t, locale } = useI18n()
const { listening } = useEasyMode()
const state = computed(() => speechState(locale.value))
const shown = computed(() => (props.free || listening.value) && state.value !== 'unsupported' && props.text.trim() !== '')
const off = computed(() => state.value === 'no_voice')
</script>

<template>
  <button
    v-if="shown"
    type="button"
    class="inline-flex shrink-0 items-center justify-center size-11 rounded-full disabled:opacity-50"
    :class="light ? 'text-white hover:bg-white/15' : 'text-brand-800 hover:bg-brand-50'"
    :aria-label="off ? t('listen.noVoice') : t('listen.label')"
    :title="off ? t('listen.noVoice') : t('listen.label')"
    :disabled="off"
    data-testid="listen"
    @click.stop.prevent="speak(text, locale)"
  >
    <AppIcon name="speaker" class="size-6" />
  </button>
</template>
