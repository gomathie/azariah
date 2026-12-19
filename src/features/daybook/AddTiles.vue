<script setup lang="ts">
/** The four things a shop records most, as soft coloured tiles: on the phone's + panel and on the Add page. */
import { RouterLink, type RouteLocationRaw } from 'vue-router'
import AppIcon from '@/components/ui/AppIcon.vue'
import { useAddChoices, type AddTone } from '@/features/daybook/addChoices'

const emit = defineEmits<{ choose: [to: RouteLocationRaw] }>()
/** The panel replaces its own history entry, so it takes the tap itself; the page lets the link work as usual. */
const props = defineProps<{ capture?: boolean }>()
const { main } = useAddChoices()

const TONES: Record<AddTone, string> = {
  sale: 'bg-emerald-100 hover:bg-emerald-200',
  expense: 'bg-orange-100 hover:bg-orange-200',
  payment: 'bg-sky-100 hover:bg-sky-200',
  invoice: 'bg-violet-100 hover:bg-violet-200',
}

function tap(event: MouseEvent, to: RouteLocationRaw) {
  if (!props.capture) return
  event.preventDefault()
  emit('choose', to)
}
</script>

<template>
  <ul class="grid grid-cols-2 gap-3">
    <li v-for="item in main" :key="item.tone" class="min-w-0">
      <RouterLink
        :to="item.to"
        class="h-full min-h-26 rounded-2xl p-4 flex flex-col justify-between gap-3 text-slate-900 motion-safe:transition-colors"
        :class="TONES[item.tone]"
        :data-testid="`add-${item.tone}`"
        @click.capture="tap($event, item.to)"
      >
        <AppIcon :name="item.icon" class="size-6" />
        <span>
          <span class="block text-lg font-bold leading-tight break-words">{{ item.label }}</span>
          <span class="block text-sm leading-snug text-slate-700">{{ item.hint }}</span>
        </span>
      </RouterLink>
    </li>
  </ul>
</template>
