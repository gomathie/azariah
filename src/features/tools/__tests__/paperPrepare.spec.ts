import { describe, expect, it } from 'vitest'
import { prepareForOcr } from '@/features/tools/paperPrepare'

describe('paperPrepare', () => {
  it('returns the same blob when the browser cannot decode the photo', async () => {
    const blob = new Blob(['not-an-image'], { type: 'image/jpeg' })
    await expect(prepareForOcr(blob)).resolves.toBe(blob)
  })
})
