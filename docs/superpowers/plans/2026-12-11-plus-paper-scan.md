# Plus paper attach and scan (early feature `paper`)

Built 2026-12-11. ADR-015 amended. Gate: team switch + Plus. Key: `paper`. Plain name: **Scan a paper**.

## What shipped

- Migration `20261216000100_paper_attachments.sql`: `early_features()` includes `paper`; private Storage bucket `papers`; Storage RLS; `rpc_create_attachment`, `rpc_link_attachment`, `rpc_list_attachments`; no direct INSERT/UPDATE on `attachments`.
- Client: shrink (`paperImage.ts`), on-phone OCR (`tesseract.js` + `paperParse.ts` heuristics), `ScanPaperView` at `/tools/paper` (review before save), `PaperAttach` on sale and expense forms, daybook detail thumbnails via signed URLs.
- Admin console picks up the ninth switch from `EARLY_FEATURES`. English, French and Twi copy. Not listed in Plus benefits.

## Honesty

OCR never calls sale or spend RPCs by itself. Handwriting often returns little; the review form still shows the photo. Attach and scan need a connection in this build.

## Verification

SQL `0038_paper_attachments.test.sql`, unit `paperParse` / tools feature list, Playwright in `e2e/plus-tools.spec.ts`.

## Out of scope (still)

Cloud vision, WhatsApp of papers, multi-page batch import, offline photo queue, making `paper` available to every Plus shop without the team switch.
