import { describe, expect, it } from 'vitest'
import en from '../en.json'
import fr from '../fr.json'
import tw from '../tw.json'

type Tree = { [key: string]: string | Tree }

function keys(tree: Tree, prefix = ''): string[] {
  return Object.entries(tree).flatMap(([key, value]) =>
    typeof value === 'string' ? [prefix + key] : keys(value, `${prefix}${key}.`),
  )
}

function placeholders(tree: Tree, prefix = '', out: Record<string, string[]> = {}): Record<string, string[]> {
  for (const [key, value] of Object.entries(tree)) {
    if (typeof value === 'string') out[prefix + key] = (value.match(/\{\w+\}/g) ?? []).sort()
    else placeholders(value, `${prefix}${key}.`, out)
  }
  return out
}

// A key missing in one language shows its raw name on screen (e.g. "documents.paidInto"), and a
// missing {placeholder} drops a name or an amount from the sentence.
describe('translations', () => {
  const english = keys(en as Tree).sort()
  const englishPlaceholders = placeholders(en as Tree)

  for (const [name, tree] of [
    ['French', fr],
    ['Twi', tw],
  ] as const) {
    it(`${name} has every English key and no others`, () => {
      expect(keys(tree as Tree).sort()).toEqual(english)
    })

    it(`${name} keeps every {placeholder}`, () => {
      const theirs = placeholders(tree as Tree)
      const wrong = Object.keys(englishPlaceholders).filter(
        (key) => JSON.stringify(theirs[key]) !== JSON.stringify(englishPlaceholders[key]),
      )
      expect(wrong).toEqual([])
    })
  }
})
