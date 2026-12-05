import type { IconName } from '@/components/ui/AppIcon.vue'

/**
 * What Azaria Plus gives today. The app must sell only what exists: add an entry here in the same
 * change that ships the feature, with its `plus.benefits.<key>.title` and `.body` in every language.
 */
export const PLUS_BENEFITS: { key: string; icon: IconName }[] = [
  { key: 'listen', icon: 'speaker' },
  { key: 'easy', icon: 'sale' },
  { key: 'customerLinks', icon: 'paper' },
]
