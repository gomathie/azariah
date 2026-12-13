<script setup lang="ts">
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import ListenButton from '@/components/ui/ListenButton.vue'
import ProfileMenu from '@/components/ui/ProfileMenu.vue'
import { useAuthStore } from '@/stores/auth'

// wide: the Admin console's wider column (72rem), so the title lines up with its content.
defineProps<{ title: string; back?: boolean; wide?: boolean }>()
const router = useRouter()
const { t } = useI18n()
const auth = useAuthStore()
</script>

<template>
  <header class="no-print bg-white border-b border-slate-200 sticky top-0 z-10 px-4 py-3">
    <div
      class="min-h-12 md:px-2 mx-auto flex items-center gap-3 w-full"
      :class="wide ? 'max-w-6xl md:max-w-[70rem]' : 'max-w-4xl md:max-w-[54rem]'"
    >
      <button
        v-if="back"
        type="button"
        class="min-h-12 min-w-12 -ml-2 rounded-xl flex items-center justify-center hover:bg-slate-100"
        :aria-label="t('app.back')"
        @click="router.back()"
      >
        <span aria-hidden="true" class="text-2xl leading-none">‹</span>
      </button>
      <BrandMark v-if="!back" class="size-9 shrink-0 md:hidden" />
      <h1 class="text-lg font-semibold text-slate-900 truncate flex-1">{{ title }}</h1>
      <ListenButton v-if="auth.isSignedIn" :text="title" />
      <slot name="actions" />
      <ProfileMenu v-if="auth.isSignedIn" />
    </div>
  </header>
</template>
