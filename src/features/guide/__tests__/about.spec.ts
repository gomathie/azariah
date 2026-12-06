import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it } from 'vitest'
import { i18n } from '@/i18n'
import AboutView from '@/features/guide/AboutView.vue'
import { parseGuide } from '@/features/guide/markdown'

const stubs = { PageHeader: true, BrandMark: true, RouterLink: { props: ['to'], template: '<a :data-to="JSON.stringify(to)"><slot /></a>' } }
const squash = (text: string) => text.replace(/\s+/g, ' ').trim()

async function open(lang: 'en' | 'fr') {
  i18n.global.locale.value = lang
  const wrapper = mount(AboutView, { global: { plugins: [i18n], stubs } })
  // The words are fetched as a separate file.
  for (let i = 0; i < 20 && !wrapper.find('[data-kind]').exists(); i++) {
    await new Promise((done) => setTimeout(done, 25))
    await flushPromises()
  }
  return wrapper
}

describe('the About screen', () => {
  beforeEach(() => setActivePinia(createPinia()))

  for (const [lang, file] of [['en', 'ABOUT.md'], ['fr', 'ABOUT.fr.md']] as const) {
    it(`shows every word of ${file}, whatever look each part gets`, async () => {
      const wrapper = await open(lang)
      const shown = squash(wrapper.text())
      const source = parseGuide(readFileSync(resolve(process.cwd(), 'docs', file), 'utf8'))
      const pieces = [
        ...source.intro.map((line) => line.map((s) => s.text).join('')),
        ...source.sections.flatMap((section) => [
          section.title,
          ...section.blocks.flatMap((block) =>
            block.type === 'paragraph'
              ? [block.spans.map((s) => s.text).join('')]
              : block.type === 'list'
                ? block.items.flatMap((item) => item.map((span) => span.text))
                : [],
          ),
        ]),
      ].map(squash)
      expect(pieces.length).toBeGreaterThan(30)
      for (const piece of pieces) expect(shown).toContain(piece)
      i18n.global.locale.value = 'en'
    })
  }

  it('gives each part of the English page its own look', async () => {
    const wrapper = await open('en')
    expect(wrapper.findAll('[data-kind]').map((s) => s.attributes('data-kind'))).toEqual([
      'story', 'name', 'questions', 'beliefs', 'band', 'audience', 'not', 'more',
    ])
    expect(wrapper.findAll('[data-kind="questions"] ol > li')).toHaveLength(5)
  })

  it('offers a visitor a way to start, and no guide they cannot open', async () => {
    const wrapper = await open('en')
    expect(wrapper.find('[data-testid="about-signup"]').exists()).toBe(true)
    expect(wrapper.find('[data-testid="about-privacy"]').exists()).toBe(false)
  })
})
