import { describe, expect, it, vi } from 'vitest'
import { readImageWithVision } from '../../../../supabase/functions/_shared/vision.ts'
import { loadTestVisionKey, readPaperWithTestKey, saveTestVisionKey } from '@/features/tools/paperApi'

describe('vision helper', () => {
  it('returns the document text from a Vision answer', async () => {
    const fetchMock = vi.fn<(input: string, init?: RequestInit) => Promise<{ ok: boolean; json: () => Promise<unknown> }>>()
    fetchMock.mockResolvedValue({
      ok: true,
      json: async () => ({ responses: [{ fullTextAnnotation: { text: 'TOTAL 45.00' } }] }),
    })
    vi.stubGlobal('fetch', fetchMock)
    await expect(readImageWithVision('key', 'abc')).resolves.toEqual({ text: 'TOTAL 45.00' })
    vi.unstubAllGlobals()
  })

  it('throws when Vision answers with a failure', async () => {
    const fetchMock = vi.fn<(input: string, init?: RequestInit) => Promise<{ ok: boolean; json: () => Promise<unknown> }>>()
    fetchMock.mockResolvedValue({ ok: false, json: async () => ({}) })
    vi.stubGlobal('fetch', fetchMock)
    await expect(readImageWithVision('key', 'abc')).rejects.toThrow('vision_http')
    vi.unstubAllGlobals()
  })

  it('stores and reads with a temporary test key in browser memory', async () => {
    saveTestVisionKey('  AIzaTestKey  ')
    expect(loadTestVisionKey()).toBe('AIzaTestKey')
    saveTestVisionKey('')
    expect(loadTestVisionKey()).toBe('')

    const fetchMock = vi.fn<(input: string, init?: RequestInit) => Promise<{ ok: boolean; json: () => Promise<unknown> }>>()
    fetchMock.mockResolvedValue({
      ok: true,
      json: async () => ({ responses: [{ fullTextAnnotation: { text: 'Sold rice 120' } }] }),
    })
    vi.stubGlobal('fetch', fetchMock)
    const blob = new Blob(['fake'], { type: 'image/png' })
    await expect(readPaperWithTestKey(blob, 'AIzaTestKey')).resolves.toBe('Sold rice 120')
    expect(fetchMock.mock.calls[0]?.[0]).toContain('key=AIzaTestKey')
    vi.unstubAllGlobals()
  })
})
