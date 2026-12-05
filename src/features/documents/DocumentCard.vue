<script setup lang="ts">
/**
 * One invoice or receipt, as the shop sees it and as a customer sees it through a share link.
 * Everything on it comes from the document's own figures; nothing is filled in.
 */
import { computed, toRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { useDocumentDisplay, type DisplayDocument } from '@/features/documents/useDocumentDisplay'
import { safeColour, safeLogo } from '@/features/tools/logo'

const props = defineProps<{ paper: DisplayDocument }>()
const { t } = useI18n()
const { title, state, stamp, stampClass, initials, money, niceDate } = useDocumentDisplay(toRef(props, 'paper'))
// The shop's own look, only when the database sent one. Checked again here before it is used as a style.
const logo = computed(() => safeLogo(props.paper.branding?.logo))
const colour = computed(() => safeColour(props.paper.branding?.colour))
</script>

<template>
  <article
    class="relative bg-white rounded-2xl overflow-hidden border border-slate-200 shadow-[0_1px_2px_rgba(15,23,42,0.06),0_8px_24px_rgba(15,23,42,0.06)]"
  >
    <!-- Accent ribbon across the top. -->
    <div v-if="colour" class="h-2" :style="{ backgroundColor: colour }" aria-hidden="true" />
    <div v-else class="h-2 bg-gradient-to-r from-brand-700 via-emerald-600 to-brand-800" aria-hidden="true" />

    <!-- Faint watermark: the document's own name, nothing more. -->
    <div class="absolute inset-0 flex items-center justify-center pointer-events-none select-none overflow-hidden" aria-hidden="true">
      <span class="text-slate-100 font-black text-5xl tracking-widest uppercase -rotate-45 whitespace-nowrap">{{ title }}</span>
    </div>

    <div class="relative px-6 py-6 space-y-5">
      <header class="flex items-start justify-between gap-3">
        <div class="flex items-center gap-3 min-w-0">
          <img v-if="logo" :src="logo" alt="" class="size-11 shrink-0 rounded-xl object-contain border border-slate-200 bg-white" data-testid="document-logo" />
          <div
            v-else
            class="size-11 shrink-0 rounded-xl bg-brand-700 text-white flex items-center justify-center font-extrabold tracking-wide"
            :style="colour ? { backgroundColor: colour } : undefined"
            aria-hidden="true"
          >
            {{ initials }}
          </div>
          <div class="min-w-0">
            <p class="font-bold text-slate-900 leading-tight truncate">{{ paper.business_name }}</p>
            <p class="mt-1 flex flex-wrap items-center gap-2">
              <span class="text-xs font-mono font-bold text-brand-900 bg-brand-50 border border-brand-200 rounded px-2 py-0.5">
                {{ paper.display_number }}
              </span>
              <span class="text-sm text-slate-600">{{ title }}</span>
            </p>
            <p v-if="paper.business_phone" class="mt-1 text-sm text-slate-600">{{ paper.business_phone }}</p>
          </div>
        </div>
        <span class="shrink-0 text-xs font-bold border rounded-full px-2.5 py-1" :class="stampClass">{{ stamp }}</span>
      </header>

      <div class="border-t border-dashed border-slate-300" aria-hidden="true" />

      <dl class="grid grid-cols-2 gap-x-3 gap-y-4">
        <div>
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.date') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ niceDate(paper.business_date) }}</dd>
        </div>
        <div v-if="paper.paid_into">
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.paidInto') }}</dt>
          <dd class="mt-0.5 text-sm font-semibold text-slate-900">{{ paper.paid_into }}</dd>
        </div>
        <div v-if="paper.contact_name" class="col-span-2">
          <dt class="text-xs font-semibold uppercase tracking-wide text-slate-600">
            {{ paper.kind === 'invoice' ? t('documents.billTo') : t('documents.customer') }}
          </dt>
          <dd class="mt-0.5 text-sm font-bold text-slate-900 break-words">{{ paper.contact_name }}</dd>
        </div>
      </dl>

      <div v-if="paper.description" class="rounded-xl bg-slate-50 border border-slate-200 px-4 py-3.5 space-y-1">
        <p class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.details') }}</p>
        <p class="text-sm font-semibold text-slate-900 break-words">{{ paper.description }}</p>
      </div>

      <!-- The amount, in a dark card. The tick shows only when nothing is owed. -->
      <div
        class="rounded-xl text-white px-5 py-4 flex items-center justify-between gap-3 shadow-sm"
        :class="colour ? '' : 'bg-gradient-to-br from-brand-900 to-slate-900'"
        :style="colour ? { backgroundColor: colour } : undefined"
      >
        <div class="min-w-0">
          <p class="text-xs font-semibold uppercase tracking-wide" :class="colour ? 'text-white' : 'text-brand-100'">
            {{ paper.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived') }}
          </p>
          <p class="mt-0.5 text-3xl font-extrabold tracking-tight break-words">{{ money(paper.total_minor) }}</p>
        </div>
        <span
          v-if="state === 'paid'"
          class="size-10 shrink-0 rounded-full bg-white/15 flex items-center justify-center"
          :aria-label="stamp"
          role="img"
        >
          <svg class="size-5 text-emerald-300" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
            <polyline points="20 6 9 17 4 12"></polyline>
          </svg>
        </span>
      </div>

      <dl v-if="paper.kind === 'invoice'" class="space-y-2.5 text-sm">
        <div class="flex justify-between gap-3">
          <dt class="text-slate-600">{{ t('documents.moneyReceived') }}</dt>
          <dd class="font-semibold text-slate-900">{{ money(paper.received_minor) }}</dd>
        </div>
        <div v-if="paper.outstanding_minor > 0" class="flex justify-between items-baseline gap-3 pt-2.5 border-t-2 border-slate-900">
          <dt class="font-bold text-slate-900">{{ t('documents.customerOwes') }}</dt>
          <dd class="text-xl font-extrabold text-brand-800">{{ money(paper.outstanding_minor) }}</dd>
        </div>
      </dl>

      <p v-if="state === 'cancelled'" class="text-sm font-bold text-rose-800">{{ t('documents.cancelled') }}</p>

      <div class="border-t border-dashed border-slate-300" aria-hidden="true" />

      <footer class="text-center space-y-1">
        <p class="text-sm font-semibold text-slate-900">{{ t('documents.thanks') }}</p>
        <p v-if="!paper.branding?.hide_footer" class="text-xs text-slate-600" data-testid="document-made-with">{{ t('documents.madeWith') }}</p>
      </footer>
    </div>
  </article>
</template>
