<script setup lang="ts">
/**
 * The About page. The words are the only copy in docs/ABOUT.md (and ABOUT.fr.md); this screen lays them out.
 *
 * The file has eight parts in a fixed order and each gets its own look, chosen by its place in the file:
 * the story, the name, the five questions, what we believe, record today, who it is for, what it is not,
 * learn more. A part added later, or one whose shape is not what its look expects, is drawn plainly, so
 * nothing written in the file is ever left off the screen.
 */
import { computed, h, ref, watch, type FunctionalComponent } from 'vue'
import { RouterLink } from 'vue-router'
import { useI18n } from 'vue-i18n'
import BrandMark from '@/components/BrandMark.vue'
import AppAlert from '@/components/ui/AppAlert.vue'
import AppIcon from '@/components/ui/AppIcon.vue'
import PageHeader from '@/components/ui/PageHeader.vue'
import { parseGuide, type Block, type Guide, type GuideSection, type Span } from '@/features/guide/markdown'
import { useAuthStore } from '@/stores/auth'

type Kind = 'story' | 'name' | 'questions' | 'beliefs' | 'band' | 'audience' | 'not' | 'more' | 'plain'
const KINDS: Kind[] = ['story', 'name', 'questions', 'beliefs', 'band', 'audience', 'not', 'more']

const SOURCES: Record<string, () => Promise<{ default: string }>> = {
  en: () => import('../../../docs/ABOUT.md?raw'),
  fr: () => import('../../../docs/ABOUT.fr.md?raw'),
}

const { t, locale } = useI18n()
const auth = useAuthStore()
const about = ref<Guide | null>(null)
const error = ref<string | null>(null)
/** True when the reader's language has no copy yet and the English one is shown. */
const fallback = ref(false)

watch(
  locale,
  async (now) => {
    error.value = null
    try {
      const own = SOURCES[now]
      fallback.value = !own
      about.value = parseGuide((await (own ?? SOURCES.en!)()).default)
    } catch {
      about.value = null
      error.value = t('guide.loadError')
    }
  },
  { immediate: true },
)

/** Text with its **bold** parts. Drawn as elements, never as HTML from the file. */
const Rich: FunctionalComponent<{ spans: Span[]; strong?: string }> = (props) =>
  props.spans.map((span) => (span.bold ? h('strong', { class: props.strong ?? 'font-semibold text-slate-900' }, span.text) : span.text))
Rich.props = ['spans', 'strong']

type ListBlock = Extract<Block, { type: 'list' }>
const firstList = (section: GuideSection) => section.blocks.find((b): b is ListBlock => b.type === 'list')
const paragraphs = (section: GuideSection) => section.blocks.filter((b): b is Extract<Block, { type: 'paragraph' }> => b.type === 'paragraph')

/** The look for each part, falling back to plain when the part is not shaped the way its look needs. */
const parts = computed(() =>
  (about.value?.sections ?? []).map((section, index) => {
    let kind: Kind = KINDS[index] ?? 'plain'
    const list = firstList(section)
    if ((kind === 'questions' || kind === 'beliefs' || kind === 'audience') && !list) kind = 'plain'
    if ((kind === 'band' || kind === 'not' || kind === 'name' || kind === 'story') && list) kind = 'plain'
    if (section.blocks.some((b) => b.type === 'table' || b.type === 'heading')) kind = 'plain'
    return { section, kind, list, paragraphs: paragraphs(section) }
  }),
)

/** A belief is written "**Short title.** The rest." The title is lifted out when it is there. */
const belief = (item: Span[]) => (item[0]?.bold ? { title: item[0].text, rest: item.slice(1) } : { title: '', rest: item })
</script>

<template>
  <div class="min-h-dvh bg-slate-50">
    <PageHeader :title="t('about.title')" back />
    <main class="mx-auto max-w-3xl px-4 py-5 md:py-8 space-y-8" data-testid="about-page">
      <AppAlert v-if="error" kind="error">{{ error }}</AppAlert>
      <p v-else-if="!about" class="text-slate-600">{{ t('app.loading') }}</p>

      <template v-if="about">
        <AppAlert v-if="fallback" kind="info">{{ t('guide.englishOnly') }}</AppAlert>

        <!-- Who we are, in one look. -->
        <header class="relative overflow-hidden rounded-3xl bg-gradient-to-br from-brand-700 to-brand-900 text-white p-6 md:p-8 shadow-lg shadow-brand-900/20">
          <span aria-hidden="true" class="pointer-events-none absolute -top-20 -right-12 size-56 rounded-full bg-white/5"></span>
          <span aria-hidden="true" class="pointer-events-none absolute -bottom-24 -left-12 size-48 rounded-full bg-white/5"></span>
          <div class="relative flex items-center gap-4">
            <BrandMark class="size-16 shrink-0 rounded-2xl ring-4 ring-white/15" />
            <div class="min-w-0">
              <p class="text-3xl font-bold leading-tight">Azaria</p>
              <p class="text-brand-100">{{ t('app.tagline') }}</p>
            </div>
          </div>
          <p v-for="(line, i) in about.intro" :key="i" class="relative mt-5 text-lg leading-relaxed text-white">
            <Rich :spans="line" strong="font-semibold text-white" />
          </p>
        </header>

        <section v-for="part in parts" :id="part.section.id" :key="part.section.id" :aria-labelledby="`${part.section.id}-title`" :data-kind="part.kind">
          <!-- Record today, grow tomorrow: one thought, set apart. -->
          <div v-if="part.kind === 'band'" class="rounded-3xl bg-gradient-to-br from-brand-700 to-brand-900 text-white p-6 md:p-8">
            <h2 :id="`${part.section.id}-title`" class="text-2xl font-bold leading-tight">{{ part.section.title }}</h2>
            <p v-for="(p, i) in part.paragraphs" :key="i" class="mt-3 text-lg leading-relaxed text-brand-50">
              <Rich :spans="p.spans" strong="font-semibold text-white" />
            </p>
          </div>

          <!-- What Azaria is not: said plainly, in a quiet box. -->
          <div v-else-if="part.kind === 'not'" class="rounded-2xl border border-slate-200 bg-slate-100 p-5 flex gap-4">
            <span class="size-11 shrink-0 rounded-xl bg-white text-slate-700 flex items-center justify-center" aria-hidden="true">
              <AppIcon name="shield" class="size-6" />
            </span>
            <div class="min-w-0">
              <h2 :id="`${part.section.id}-title`" class="text-lg font-semibold text-slate-900">{{ part.section.title }}</h2>
              <p v-for="(p, i) in part.paragraphs" :key="i" class="mt-1 leading-relaxed text-slate-700"><Rich :spans="p.spans" /></p>
            </div>
          </div>

          <template v-else>
            <h2 :id="`${part.section.id}-title`" class="text-2xl font-bold text-slate-900 leading-tight">{{ part.section.title }}</h2>

            <!-- The story: easy to read, the question it began with standing out. -->
            <div v-if="part.kind === 'story'" class="mt-3 space-y-4 text-slate-700 leading-relaxed">
              <p v-for="(p, i) in part.paragraphs" :key="i" :class="i === 0 ? 'text-lg border-l-4 border-brand-600 pl-4' : ''">
                <Rich :spans="p.spans" :strong="i === 0 ? 'font-semibold text-brand-800' : undefined" />
              </p>
            </div>

            <!-- The name: the mark with its flame beside the story it comes from. -->
            <div v-else-if="part.kind === 'name'" class="mt-3 rounded-2xl border border-amber-200 bg-amber-50 p-5 md:flex md:gap-6">
              <BrandMark class="size-20 shrink-0 rounded-2xl shadow-md" />
              <div class="mt-4 md:mt-0 space-y-4 text-slate-800 leading-relaxed">
                <p v-for="(p, i) in part.paragraphs" :key="i"><Rich :spans="p.spans" /></p>
              </div>
            </div>

            <!-- Five questions: each one its own numbered card. -->
            <template v-else-if="part.kind === 'questions' && part.list">
              <ol class="mt-4 grid gap-3 sm:grid-cols-2">
                <li
                  v-for="(item, i) in part.list.items"
                  :key="i"
                  class="flex items-start gap-3 rounded-2xl border border-slate-200 bg-white p-4 shadow-sm"
                  :class="part.list.items.length % 2 === 1 && i === part.list.items.length - 1 ? 'sm:col-span-2' : ''"
                >
                  <span class="size-9 shrink-0 rounded-full bg-brand-700 text-white font-semibold flex items-center justify-center tabular-nums" aria-hidden="true">{{ i + 1 }}</span>
                  <span class="pt-1 font-medium text-slate-900 leading-snug"><Rich :spans="item" /></span>
                </li>
              </ol>
              <p v-for="(p, i) in part.paragraphs" :key="i" class="mt-4 text-slate-700 leading-relaxed"><Rich :spans="p.spans" /></p>
            </template>

            <!-- What we believe: a short title and one sentence each. -->
            <template v-else-if="part.kind === 'beliefs' && part.list">
              <p v-for="(p, i) in part.paragraphs" :key="i" class="mt-3 text-slate-700 leading-relaxed"><Rich :spans="p.spans" /></p>
              <ul class="mt-4 grid gap-3 sm:grid-cols-2">
                <li v-for="(item, i) in part.list.items" :key="i" class="rounded-2xl border border-slate-200 bg-white p-4 shadow-sm">
                  <p v-if="belief(item).title" class="flex items-start gap-2 font-semibold text-slate-900 leading-snug">
                    <span class="mt-0.5 size-6 shrink-0 rounded-full bg-brand-50 text-brand-700 flex items-center justify-center" aria-hidden="true">
                      <AppIcon name="check" class="size-4" />
                    </span>
                    {{ belief(item).title }}
                  </p>
                  <p class="text-slate-700 leading-relaxed" :class="belief(item).title ? 'mt-1' : ''"><Rich :spans="belief(item).rest" /></p>
                </li>
              </ul>
            </template>

            <!-- Who it is for: a ticked list. -->
            <template v-else-if="part.kind === 'audience' && part.list">
              <p v-for="(p, i) in part.paragraphs" :key="i" class="mt-3 text-slate-700 leading-relaxed"><Rich :spans="p.spans" /></p>
              <ul class="mt-4 rounded-2xl border border-slate-200 bg-white shadow-sm divide-y divide-slate-200">
                <li v-for="(item, i) in part.list.items" :key="i" class="flex items-start gap-3 px-4 py-3 text-slate-900 leading-snug">
                  <span class="mt-0.5 size-6 shrink-0 rounded-full bg-emerald-50 text-emerald-700 flex items-center justify-center" aria-hidden="true">
                    <AppIcon name="check" class="size-4" />
                  </span>
                  <span><Rich :spans="item" /></span>
                </li>
              </ul>
            </template>

            <!-- Learn more, and any part this screen has no special look for: everything in the file, drawn plainly. -->
            <div v-else class="mt-3 space-y-4 text-slate-700 leading-relaxed">
              <template v-for="(block, i) in part.section.blocks" :key="i">
                <h3 v-if="block.type === 'heading'" class="font-semibold text-slate-900">{{ block.text }}</h3>
                <p v-else-if="block.type === 'paragraph'"><Rich :spans="block.spans" /></p>
                <component :is="block.ordered ? 'ol' : 'ul'" v-else-if="block.type === 'list'" class="pl-6 space-y-1" :class="block.ordered ? 'list-decimal' : 'list-disc'">
                  <li v-for="(item, j) in block.items" :key="j"><Rich :spans="item" /></li>
                </component>
                <div v-else-if="block.type === 'table'" class="overflow-x-auto" tabindex="0" role="region" :aria-label="part.section.title">
                  <table class="w-full text-sm">
                    <thead>
                      <tr><th v-for="cell in block.head" :key="cell" scope="col" class="text-left px-2 py-1 font-semibold text-slate-900">{{ cell }}</th></tr>
                    </thead>
                    <tbody>
                      <tr v-for="(row, r) in block.rows" :key="r" class="border-t border-slate-200">
                        <td v-for="(cell, c) in row" :key="c" class="px-2 py-1">{{ cell }}</td>
                      </tr>
                    </tbody>
                  </table>
                </div>
              </template>
            </div>
          </template>
        </section>

        <!-- Where to go next. -->
        <div class="grid gap-3 sm:grid-cols-2 pb-6">
          <template v-if="auth.isSignedIn">
            <RouterLink
              :to="{ name: 'guide', params: { which: 'user' } }"
              class="flex items-center justify-center rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4 min-h-14 text-center"
              >{{ t('guide.readUser') }}</RouterLink
            >
            <RouterLink
              :to="{ name: 'privacy' }"
              class="flex items-center justify-center rounded-xl border border-slate-300 bg-white hover:bg-slate-50 text-slate-900 font-semibold px-4 min-h-14 text-center"
              data-testid="about-privacy"
              >{{ t('settings.privacy') }}</RouterLink
            >
          </template>
          <template v-else>
            <RouterLink
              :to="{ name: 'signup' }"
              class="flex items-center justify-center rounded-xl bg-brand-700 hover:bg-brand-800 text-white font-semibold px-4 min-h-14 text-center"
              data-testid="about-signup"
              >{{ t('auth.signUp') }}</RouterLink
            >
            <RouterLink
              :to="{ name: 'login' }"
              class="flex items-center justify-center rounded-xl border border-slate-300 bg-white hover:bg-slate-50 text-slate-900 font-semibold px-4 min-h-14 text-center"
              >{{ t('auth.signIn') }}</RouterLink
            >
          </template>
        </div>
      </template>
    </main>
  </div>
</template>
