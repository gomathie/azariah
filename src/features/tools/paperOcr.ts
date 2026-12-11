import { createWorker, type Worker } from 'tesseract.js'
import { guessFromOcr, type PaperDraftGuess } from '@/features/tools/paperParse'

let worker: Worker | null = null
let starting: Promise<Worker> | null = null

async function getWorker(): Promise<Worker> {
  if (worker) return worker
  if (!starting) {
    starting = (async () => {
      const w = await createWorker('eng')
      worker = w
      return w
    })().finally(() => {
      starting = null
    })
  }
  return starting
}

/** Read text from a paper photo on this phone. Does not send the image anywhere else. */
export async function readPaperText(image: Blob | string): Promise<string> {
  const w = await getWorker()
  const { data } = await w.recognize(image)
  return data.text ?? ''
}

export async function draftFromPaper(image: Blob | string, minorUnit = 2): Promise<{
  text: string
  guess: PaperDraftGuess
}> {
  const text = await readPaperText(image)
  return { text, guess: guessFromOcr(text, minorUnit) }
}
