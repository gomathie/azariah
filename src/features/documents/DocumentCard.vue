<script setup lang="ts">
/**
 * One invoice or receipt, as the shop sees it and as a customer sees it through a share link.
 * The phone-slip look (owner's pick, 2026-12-14): centred shop, the amount large, the real stamp,
 * plain rows, a torn bottom edge. The PDF uses the letterhead look with the same words in the same order.
 * Everything on it comes from the document's own figures; nothing is filled in.
 */
import { computed, toRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { useDocumentDisplay, type DisplayDocument } from '@/features/documents/useDocumentDisplay'
import { safeColour, safeLogo } from '@/features/tools/logo'

const props = defineProps<{ paper: DisplayDocument }>()
const { t, locale } = useI18n()
const { title, state, stamp, stampClass, paidBy, payTo, discountLabel, initials, money, niceDate } = useDocumentDisplay(toRef(props, 'paper'))
// The shop's own look, only when the database sent one. Checked again here before it is used as a style.
const logo = computed(() => safeLogo(props.paper.branding?.logo))
const accent = computed(() => safeColour(props.paper.branding?.colour) ?? '#0f766e')
const lines = computed(() => props.paper.lines ?? [])
// With lines, the saved description is usually just their names; show it only when the shop wrote something else.
const details = computed(() => {
  const text = props.paper.description
  if (!text || lines.value.length === 0) return text
  return text === lines.value.map((l) => l.name).join(', ').slice(0, 240) ? null : text
})
const howMany = (value: number) => new Intl.NumberFormat(locale.value, { maximumFractionDigits: 2 }).format(Number(value))
</script>

<template>
  <article class="drop-shadow-[0_10px_24px_rgba(15,23,42,0.10)]">
    <div class="bg-white rounded-t-2xl px-6 pt-8 pb-5 flex flex-col items-center gap-5 text-center tabular-nums">
      <header class="flex flex-col items-center gap-2 min-w-0 max-w-full">
        <img v-if="logo" :src="logo" alt="" class="size-14 rounded-full object-contain bg-white border border-slate-200" data-testid="document-logo" />
        <div v-else class="size-14 rounded-full text-white flex items-center justify-center text-lg font-bold" :style="{ backgroundColor: accent }" aria-hidden="true">
          {{ initials }}
        </div>
        <p class="font-semibold text-slate-900 break-words">{{ paper.business_name }}</p>
        <p v-if="paper.business_phone" class="text-sm text-slate-600">{{ paper.business_phone }}</p>
      </header>

      <div class="flex flex-col items-center gap-2 max-w-full">
        <p class="text-sm text-slate-600">{{ paper.kind === 'invoice' ? t('documents.saleAmount') : t('documents.moneyReceived') }}</p>
        <p class="text-4xl font-bold tracking-tight text-slate-900 break-words" :class="state === 'cancelled' ? 'line-through decoration-2' : ''">
          {{ money(paper.total_minor) }}
        </p>
      </div>

      <div class="w-full border-t border-dashed border-slate-300" aria-hidden="true" />

      <dl class="w-full space-y-3 text-left text-sm">
        <div class="flex justify-between gap-4">
          <dt class="text-slate-600">{{ title }}</dt>
          <dd class="font-semibold text-slate-900">{{ paper.display_number }}</dd>
        </div>
        <div class="flex justify-between gap-4">
          <dt class="text-slate-600">{{ t('documents.date') }}</dt>
          <dd class="font-medium text-slate-900">{{ niceDate(paper.business_date) }}</dd>
        </div>
        <div v-if="paper.contact_name" class="flex justify-between gap-4">
          <dt class="text-slate-600 shrink-0">{{ paper.kind === 'invoice' ? t('documents.billTo') : t('documents.customer') }}</dt>
          <dd class="font-semibold text-slate-900 text-right break-words min-w-0">{{ paper.contact_name }}</dd>
        </div>
        <div v-if="details" class="flex justify-between gap-4">
          <dt class="text-slate-600 shrink-0">{{ t('documents.details') }}</dt>
          <dd class="font-medium text-slate-900 text-right break-words min-w-0">{{ details }}</dd>
        </div>
      </dl>

      <template v-if="lines.length > 0">
        <div class="w-full border-t border-dashed border-slate-300" aria-hidden="true" />
        <section class="w-full text-left" data-testid="document-lines">
          <h2 class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.items') }}</h2>
          <ul class="mt-2 divide-y divide-slate-100">
            <li v-for="(line, index) in lines" :key="index" class="py-2.5 flex justify-between gap-4" data-testid="document-line">
              <span class="min-w-0">
                <span class="block font-medium text-slate-900 break-words">{{ line.name }}</span>
                <span class="block text-xs text-slate-600">{{ howMany(line.quantity) }} × {{ money(line.unit_price_minor) }}</span>
              </span>
              <span class="shrink-0 font-semibold text-slate-900">{{ money(line.line_minor) }}</span>
            </li>
          </ul>
          <template v-if="paper.discount">
            <p class="pt-2.5 border-t border-slate-200 flex justify-between gap-4 text-sm">
              <span class="text-slate-600">{{ t('documents.subtotal') }}</span>
              <span class="text-slate-900">{{ money(paper.discount.subtotal_minor) }}</span>
            </p>
            <p class="pt-1.5 flex justify-between gap-4 text-sm" data-testid="document-discount">
              <span class="text-slate-600">{{ discountLabel }}</span>
              <span class="text-slate-900">−{{ money(paper.discount.discount_minor) }}</span>
            </p>
          </template>
          <p class="pt-2.5 border-t border-slate-200 flex justify-between gap-4 text-sm">
            <span class="font-semibold text-slate-900">{{ t('documents.total') }}</span>
            <span class="font-semibold text-slate-900">{{ money(paper.total_minor) }}</span>
          </p>
        </section>
      </template>

      <!-- A discount on a sale without items: subtotal, money off and total on their own. -->
      <template v-if="paper.discount && lines.length === 0">
        <div class="w-full border-t border-dashed border-slate-300" aria-hidden="true" />
        <dl class="w-full space-y-1.5 text-left text-sm">
          <div class="flex justify-between gap-4">
            <dt class="text-slate-600">{{ t('documents.subtotal') }}</dt>
            <dd class="text-slate-900">{{ money(paper.discount.subtotal_minor) }}</dd>
          </div>
          <div class="flex justify-between gap-4" data-testid="document-discount">
            <dt class="text-slate-600">{{ discountLabel }}</dt>
            <dd class="text-slate-900">−{{ money(paper.discount.discount_minor) }}</dd>
          </div>
          <div class="flex justify-between gap-4 border-t border-slate-200 pt-1.5">
            <dt class="font-semibold text-slate-900">{{ t('documents.total') }}</dt>
            <dd class="font-semibold text-slate-900">{{ money(paper.total_minor) }}</dd>
          </div>
        </dl>
      </template>

      <template v-if="paper.kind === 'invoice'">
        <div class="w-full border-t border-dashed border-slate-300" aria-hidden="true" />
        <dl class="w-full space-y-2.5 text-left">
          <div class="flex justify-between gap-4 text-sm">
            <dt class="text-slate-600">{{ t('documents.moneyReceived') }}</dt>
            <dd class="text-slate-900">{{ money(paper.received_minor) }}</dd>
          </div>
          <div v-if="paper.outstanding_minor > 0" class="flex justify-between items-baseline gap-4">
            <dt class="font-semibold text-slate-900">{{ t('documents.customerOwes') }}</dt>
            <dd class="text-xl font-bold" :style="{ color: accent }">{{ money(paper.outstanding_minor) }}</dd>
          </div>
        </dl>
      </template>

      <!-- How it was paid, with the stamp from the real figures beside it, low on the slip as on the PDF. -->
      <div
        class="w-full rounded-xl border border-slate-200 px-4 py-3 flex items-center gap-3"
        :class="paidBy ? 'justify-between' : 'justify-center'"
        data-testid="document-paid"
      >
        <p v-if="paidBy" class="text-sm font-semibold text-slate-900 text-left break-words min-w-0">{{ paidBy }}</p>
        <span class="shrink-0 text-xs font-semibold border rounded-full px-3 py-1" :class="stampClass">{{ stamp }}</span>
      </div>

      <p v-if="state === 'cancelled'" class="text-sm font-bold text-rose-800">{{ t('documents.cancelled') }}</p>

      <!-- Where to pay: the shop's bank and Mobile Money, while the invoice still has money owed on it. -->
      <section v-if="payTo.length" class="w-full text-left space-y-1" data-testid="document-pay-to">
        <h3 class="text-xs font-semibold uppercase tracking-wide text-slate-600">{{ t('documents.payTo') }}</h3>
        <p v-for="row in payTo" :key="row" class="text-sm text-slate-900 break-words">{{ row }}</p>
      </section>

      <footer class="space-y-1 pt-1">
        <p class="text-sm font-medium text-slate-900">{{ t('documents.thanks') }}</p>
        <p v-if="!paper.branding?.hide_footer" class="text-xs text-slate-600" data-testid="document-made-with">{{ t('documents.madeWith') }}</p>
      </footer>
    </div>
    <!-- The torn edge of a paper slip. -->
    <div class="-mt-px h-2.5 bg-[radial-gradient(circle_at_8px_100%,transparent_6px,#ffffff_6.5px)] bg-[length:16px_10px] bg-repeat-x" aria-hidden="true" />
  </article>
</template>
