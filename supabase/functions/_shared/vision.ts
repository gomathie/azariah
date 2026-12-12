/** Google Cloud Vision: DOCUMENT_TEXT_DETECTION. The key never leaves the Edge Function. */

export interface VisionRead {
  text: string
}

export async function readImageWithVision(apiKey: string, base64: string): Promise<VisionRead> {
  const response = await fetch(`https://vision.googleapis.com/v1/images:annotate?key=${encodeURIComponent(apiKey)}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      requests: [
        {
          image: { content: base64 },
          features: [{ type: 'DOCUMENT_TEXT_DETECTION' }],
          imageContext: { languageHints: ['en', 'fr'] },
        },
      ],
    }),
  })
  if (!response.ok) throw new Error('vision_http')
  const body = (await response.json()) as {
    responses?: Array<{ fullTextAnnotation?: { text?: string }; textAnnotations?: Array<{ description?: string }>; error?: { message?: string } }>
  }
  const first = body.responses?.[0]
  if (first?.error?.message) throw new Error('vision_error')
  const text = (first?.fullTextAnnotation?.text ?? first?.textAnnotations?.[0]?.description ?? '').trim()
  return { text }
}
