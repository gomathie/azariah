<script setup lang="ts">
/**
 * Shops that look like copies: the same owner made two or more shops with the same name. One quiet notice at the
 * top of the shop list; Review shows each set with its entries. A superadmin can tick copies and delete them; the
 * empty copies are ticked already, and the shop with the most entries never is.
 */
import { computed, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import AppButton from '@/components/ui/AppButton.vue'
import BulkDeleteShops from '@/features/support/BulkDeleteShops.vue'
import { duplicateShops, type DuplicateGroup } from '@/features/support/api'
import { useBusinessStore } from '@/stores/business'
import { dateLocale } from '@/utils/dates'

const emit = defineEmits<{ deleted: [ids: string[]] }>()
const { t, locale } = useI18n()
const business = useBusinessStore()

const groups = ref<DuplicateGroup[]>([])
const open = ref(false)
const confirming = ref(false)
const chosen = ref<string[]>([])
const copies = computed(() => groups.value.reduce((sum, g) => sum + g.shops.length - 1, 0))
const day = (iso: string) => new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'short', year: 'numeric' }).format(new Date(iso))

/** The one to keep in each set: most entries, then the oldest. */
const keepOf = (g: DuplicateGroup) => [...g.shops].sort((a, b) => b.entries - a.entries || a.created_at.localeCompare(b.created_at))[0]?.id

async function load() {
  try {
    groups.value = (await duplicateShops()) ?? []
  } catch {
    // An admin limited to their own shops, or an older database: no notice.
    groups.value = []
  }
  chosen.value = groups.value.flatMap((g) => g.shops.filter((s) => s.id !== keepOf(g) && s.entries === 0).map((s) => s.id))
}

function toggle(id: string) {
  chosen.value = chosen.value.includes(id) ? chosen.value.filter((x) => x !== id) : [...chosen.value, id]
}

function deleted(ids: string[]) {
  confirming.value = false
  emit('deleted', ids)
  void load()
}

onMounted(load)
</script>

<template>
  <section v-if="groups.length" class="rounded-xl border border-amber-200 bg-amber-50 p-3 space-y-3" data-testid="duplicates">
    <div class="flex items-center justify-between gap-3">
      <p class="text-sm text-slate-900">{{ t('support.dupes.notice', { n: copies }, copies) }}</p>
      <button type="button" class="text-sm font-medium text-brand-800 underline min-h-11 shrink-0" :aria-expanded="open" @click="open = !open">
        {{ open ? t('support.dupes.hide') : t('support.dupes.review') }}
      </button>
    </div>
    <template v-if="open">
      <ul class="space-y-2">
        <li v-for="g in groups" :key="g.shops[0]?.id" class="rounded-lg bg-white border border-slate-200 divide-y divide-slate-100">
          <p class="px-3 py-2 text-sm text-slate-600 truncate">{{ g.owner_email ?? '—' }}</p>
          <label v-for="s in g.shops" :key="s.id" class="flex items-center gap-3 px-3 min-h-12" :data-testid="`dupe-${s.id}`">
            <input
              v-if="business.superAdmin && s.id !== keepOf(g)"
              type="checkbox"
              class="size-5 accent-red-700"
              :checked="chosen.includes(s.id)"
              @change="toggle(s.id)"
            />
            <span v-else class="size-5 shrink-0" aria-hidden="true"></span>
            <span class="min-w-0 flex-1">
              <span class="block font-medium text-slate-900 truncate">{{ s.name }}</span>
              <span class="block text-sm text-slate-600">{{ day(s.created_at) }} · {{ t('support.dupes.entries', { n: s.entries }, s.entries) }}</span>
            </span>
            <span v-if="s.id === keepOf(g)" class="text-xs font-medium text-emerald-800">{{ t('support.dupes.keep') }}</span>
          </label>
        </li>
      </ul>
      <template v-if="business.superAdmin">
        <BulkDeleteShops v-if="confirming" :ids="chosen" @deleted="deleted" @cancel="confirming = false" />
        <AppButton v-else type="button" variant="danger" :disabled="chosen.length === 0" data-testid="dupes-delete" @click="confirming = true">
          {{ t('support.bulk.deleteChosen', { n: chosen.length }, chosen.length) }}
        </AppButton>
      </template>
    </template>
  </section>
</template>
