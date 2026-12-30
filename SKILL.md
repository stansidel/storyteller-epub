---
name: storyteller-epub
description: Convert scanned or image-based PDFs into reflowable, text-based EPUBs for Storyteller audiobook alignment, then review OCR warnings and repair uncertain passages. Use for single books or PDF batches on macOS. Do not use for fixed-layout facsimile EPUBs.
---

# Storyteller EPUB

Use the bundled offline converter for deterministic rendering, Apple Vision OCR, EPUB construction, and validation. The converter does not send book content over the network.

## Convert

Run:

```bash
scripts/storyteller-epub --output <output-directory> <pdf-or-directory> [...]
```

The default OCR language is British English. Add `--language <Vision-language-code>` for another language. Use `--prefer-native-text` only when the PDF already contains clean, correctly ordered text.

Each book receives its own output folder containing the EPUB, editable OCR JSON, review report, and page images.

## Review

Read `references/review.md` before reviewing OCR. Inspect the generated `*.review.html` or `*.ocr.json`, then visually inspect every page listed under `warnings` against its corresponding image in `pages/`.

Edit only the `paragraphs` arrays in `*.ocr.json` when correcting text. Preserve the source wording, reading order, dialogue, paragraph boundaries, and intentional truncation. Never invent physically missing text; leave a clear warning when another source is needed.

After corrections, rebuild and revalidate:

```bash
scripts/storyteller-epub --rebuild <book.ocr.json>
```

Report whether EPUBCheck passed, list any unresolved passages, and provide the final EPUB. Do not claim a clean conversion when low-confidence, clipped, empty, or suspicious pages remain unreviewed.

## Boundaries

- Apple Vision OCR and EPUB generation run locally on macOS.
- Ordinary conversion needs no network access.
- The first run compiles the bundled Swift source locally and caches the executable inside the skill.
- If EPUBCheck cannot run because Java is unavailable, report that clearly; the tool still performs structural ZIP and XML checks.
