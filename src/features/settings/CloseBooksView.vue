<script setup lang="ts">
/** The owner closes past days so their figures stop changing. The database enforces it on every path. */
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import PageHeader from '@/components/ui/PageHeader.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppButton from '@/components/ui/AppButton.vue'
import AppSwitch from '@/components/ui/AppSwitch.vue'
import { closeBooks, getClosedBooks, setClosedRight, type ClosedBooks } from '@/features/settings/closedBooks'
import { useBusinessStore } from '@/stores/business'
import { addDays, dateLocale, localDate } from '@/utils/dates'
import { errorKey } from '@/utils/errorMessage'

const { t, locale } = useI18n()
const business = useBusinessStore()
const closedOn = ref<string | null>(null)
const through = ref('')
const loaded = ref(false)
const saving = ref(false)
const done = ref(false)
const error = ref<string | null>(null)
const people = ref<ClosedBooks['people']>([])
const isOwner = computed(() => business.current?.role === 'owner')
const yesterday = computed(() => addDays(localDate(new Date(), business.current?.timezone), -1))

function longDay(iso: string) {
  const [y, m, d] = iso.split('-').map(Number)
  return new Intl.DateTimeFormat(dateLocale(locale.value), { day: 'numeric', month: 'long', year: 'numeric' }).format(
    new Date(y ?? 1970, (m ?? 1) - 1, d ?? 1),
  )
}

watch(
  () => business.current?.id,
  async (id) => {
    if (!id) return
    try {
      const found = await getClosedBooks(id)
      closedOn.value = found.closed_on
      people.value = found.people
      through.value = closedOn.value ?? ''
      loaded.value = true
    } catch (e) {
      error.value = t(errorKey(e))
    }
  },
  { immediate: true },
)

async function save(next: string | null) {
  const id = business.current?.id
  if (!id || saving.value) return
  if (next && !window.confirm(t('closeBooks.confirm', { date: longDay(next) }))) return
  saving.value = true
  done.value = false
  error.value = null
  try {
    await closeBooks(id, next)
    closedOn.value = next
    through.value = next ?? ''
    done.value = true
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}

async function allow(userId: string, allowed: boolean) {
  const id = business.current?.id
  if (!id || saving.value) return
  saving.value = true
  done.value = false
  error.value = null
  try {
    await setClosedRight(id, userId, allowed)
    const person = people.value.find((p) => p.user_id === userId)
    if (person) person.allowed = allowed
  } catch (e) {
    error.value = t(errorKey(e))
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <PageHeader :title="t('closeBooks.title')" back />
  <section class="p-4 space-y-4 max-w-lg">
    <p class="text-slate-700">{{ t('closeBooks.hint') }}</p>
    <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
    <AppAlert v-if="done" kind="success">{{ t('closeBooks.saved') }}</AppAlert>
    <template v-if="loaded">
      <p class="rounded-xl border border-slate-200 bg-white px-4 py-3 font-semibold" data-testid="books-state">
        {{ closedOn ? t('closeBooks.closedThrough', { date: longDay(closedOn) }) : t('closeBooks.open') }}
      </p>
      <form v-if="isOwner" class="space-y-3" @submit.prevent="through && save(through)">
        <label class="block text-sm font-medium text-slate-700">
          {{ t('closeBooks.pick') }}
          <input v-model="through" type="date" :max="yesterday" required class="mt-1 block w-full min-h-12 rounded-xl border border-slate-300 bg-white px-4 text-base" />
        </label>
        <AppButton type="submit" block :loading="saving">{{ t('closeBooks.save') }}</AppButton>
        <AppButton v-if="closedOn" type="button" variant="secondary" block :disabled="saving" @click="save(null)">{{ t('closeBooks.reopen') }}</AppButton>
      </form>
      <template v-if="isOwner && people.length > 0">
        <h2 class="font-semibold text-slate-900">{{ t('closeBooks.who') }}</h2>
        <p class="text-sm text-slate-600">{{ t('closeBooks.whoHint') }}</p>
        <ul class="divide-y divide-slate-200 bg-white rounded-xl border border-slate-200" data-testid="closed-people">
          <li v-for="person in people" :key="person.user_id" class="px-4 py-2 flex items-center justify-between gap-3">
            <span class="min-w-0 break-words">{{ person.name }}</span>
            <AppSwitch :model-value="person.allowed" :label="t('closeBooks.allow', { name: person.name })" :disabled="saving" @toggle="(next) => allow(person.user_id, next)" />
          </li>
        </ul>
      </template>
    </template>
  </section>
</template>
