/**
 * Reading text aloud with the phone's own voice (the Web Speech API). Nothing is sent
 * anywhere and it works offline when the phone has the voice installed.
 *
 * English and French use the phone's voice. No phone ships a Twi voice, and a machine voice
 * that mispronounces Twi would be worse than none, so Twi waits for recorded clips.
 */

export type SpeechState = 'ready' | 'no_voice' | 'unsupported'

const LANG: Record<string, string> = { en: 'en-GB', fr: 'fr-FR' }

function synth(): SpeechSynthesis | null {
  return typeof window !== 'undefined' && 'speechSynthesis' in window && typeof SpeechSynthesisUtterance !== 'undefined'
    ? window.speechSynthesis
    : null
}

/** Whether the listen button can work in this language on this phone. */
export function speechState(locale: string): SpeechState {
  if (!synth()) return 'unsupported'
  return LANG[locale.slice(0, 2)] ? 'ready' : 'no_voice'
}

/** Says the text, replacing anything already being said. Returns false when it cannot. */
export function speak(text: string, locale: string): boolean {
  const engine = synth()
  const lang = LANG[locale.slice(0, 2)]
  const words = text.trim()
  if (!engine || !lang || !words) return false
  try {
    engine.cancel()
    const utterance = new SpeechSynthesisUtterance(words)
    utterance.lang = lang
    // A voice in the right language when the phone has one; otherwise the phone picks from `lang`.
    const voice = engine.getVoices().find((v) => v.lang.toLowerCase().startsWith(lang.slice(0, 2)))
    if (voice) utterance.voice = voice
    utterance.rate = 0.9
    engine.speak(utterance)
    return true
  } catch {
    return false
  }
}

export function stopSpeaking(): void {
  try {
    synth()?.cancel()
  } catch {
    /* nothing was being said */
  }
}
