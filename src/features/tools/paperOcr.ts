import { createWorker, PSM, type Worker } from 'tesseract.js'
import { guessFromOcr, type PaperDraftGuess } from '@/features/tools/paperParse'
import { prepareForOcr } from '@/features/tools/paperPrepare'

let worker: Worker | null = null
let starting: Promise<Worker> | null = null

async function getWorker(): Promise<Worker> {
  if (worker) return worker
  if (!starting) {
    starting = (async () => {
      const w = await createWorker(['eng', 'fra'])
      worker = w
      return w
    })().finally(() => {
      starting = null
    })
  }
  return starting
}

type TextDetectorLike = {
  detect: (image: ImageBitmapSource) => Promise<Array<{ rawValue?: string }>>
}

async function readWithPhoneDetector(image: Blob): Promise<string> {
  const Ctor = (globalThis as { TextDetector?: new () => TextDetectorLike }).TextDetector
  if (!Ctor) return ''
  try {
    const detector = new Ctor()
    const bitmap = await createImageBitmap(image)
    const found = await detector.detect(bitmap)
    bitmap.close?.()
    return found.map((item) => item.rawValue ?? '').filter(Boolean).join('\n')
  } catch {
    return ''
  }
}

async function readWithTesseract(image: Blob): Promise<string> {
  const w = await getWorker()
  const modes = [PSM.AUTO, PSM.SPARSE_TEXT, PSM.SINGLE_BLOCK]
  let best = ''
  for (const mode of modes) {
    await w.setParameters({ tessedit_pageseg_mode: mode })
    const { data } = await w.recognize(image)
    const text = (data.text ?? '').trim()
    if (text.length > best.length) best = text
  }
  return best
}

/** Read text from a paper photo on this phone. Does not send the image anywhere else. */
export async function readPaperText(image: Blob | string): Promise<string> {
  const blob = typeof image === 'string' ? await (await fetch(image)).blob() : image
  const prepared = await prepareForOcr(blob)
  const native = await readWithPhoneDetector(prepared)
  const tess = await readWithTesseract(prepared)
  return native.length > tess.length ? native : tess
}

export async function draftFromPaper(image: Blob | string, minorUnit = 2): Promise<{
  text: string
  guess: PaperDraftGuess
}> {
  const text = await readPaperText(image)
  return { text, guess: guessFromOcr(text, minorUnit) }
}
