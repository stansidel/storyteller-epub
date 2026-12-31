---
name: storyteller-epub
description: Convert Word files (.doc, .docx), or scanned or image-based PDFs, into reflowable, text-based EPUBs for Storyteller audiobook alignment, then review OCR warnings and repair uncertain passages. Use for single books or PDF batches on macOS. Do not use for fixed-layout facsimile EPUBs.
---

# Storyteller EPUB

Use the bundled offline converter for deterministic rendering, Apple Vision OCR, EPUB construction, and validation. The converter does not send book content over the network.

## Convert

Run:

```bash
scripts/storyteller-epub --output <output-directory> <pdf-or-directory> [...]
```

The default OCR language is British English. Add `--language <Vision-language-code>` for another language. Use `--prefer-native-text` only when the PDF already contains clean, correctly ordered text.

A file named `Author - Title` sets the title and author, ahead of PDF metadata; `--title` and `--author` override it.

If the first page is a two-page cover spread, the script picks the front half. Check the cover, and pass `--cover left|right|full` (also with `--rebuild`) if it is wrong.

Each book receives its own output folder containing the EPUB, editable OCR JSON, review report, and page images.

### Local model OCR

Add `--ocr ollama` when the user asks for Ollama or better OCR. A vision model on this Mac reads the text (default `gemma4:31b`; `--ocr-model <name>` picks another installed one). It is much slower, about 20 seconds a page on an M3 Max, so run large batches in the background. If Ollama or the model is not available, the converter says so and uses Apple Vision; report that. It never downloads a model and refuses cloud models.

Apple Vision still reads every page as a cross-check. A warning that the two readings differ means the page needs comparing with its image; `lines` in the OCR JSON hold Apple's reading.

## Word files

```bash
scripts/storyteller-epub --output <output-directory> <file.doc|file.docx> [...]
scripts/storyteller-epub --word --recursive --output <output-directory> <directory>
```

No OCR or review step applies. Check the printed section list against the book's chapters, and check the title and author, which come from an `Author - Title` file or folder name. Images and italics are not kept.

## Covers

Keep token use low:

1. Run `scripts/storyteller-epub --cover-sheet <output-directory>`. View the single `covers.jpg` once. Do not open pages or covers one by one unless the sheet shows a problem.
2. Fix from the source first: `--rebuild <book.ocr.json>` with `--cover left|right|full`, `--cover-trim` or `--cover-page N`.
3. If the files hold no good cover (none at all, a plain text page, stickers or damage), including Word books, do not stop at listing them: look for one online without being asked. Give the search to a subagent, one search per book, by title, author, series and level; it returns links and downloads nothing. Show the user the candidates and their sources, and ask before downloading. Then apply each with `--cover-image`.
4. Rebuild, then check only the changed books.

## Review

Read `references/review.md` before reviewing OCR. Inspect the generated `*.review.html` or `*.ocr.json`, then visually inspect every page listed under `warnings` against its corresponding image in `pages/`.

Edit only the `paragraphs` arrays in `*.ocr.json` when correcting text. Preserve the source wording, reading order, dialogue, paragraph boundaries, and intentional truncation, apart from obvious nonsense (see `references/review.md`). Never invent physically missing text beyond an obvious word; leave a clear warning when another source is needed.

After corrections, rebuild and revalidate:

```bash
scripts/storyteller-epub --rebuild <book.ocr.json>
```

Report whether EPUBCheck passed, list any unresolved passages, and provide the final EPUB. Do not claim a clean conversion when low-confidence, clipped, empty, or suspicious pages remain unreviewed.

## Delegated review

If the user asks for a delegated review, or to use local or cheaper models, read `references/delegated-review.md` and follow it.

## Headings and non-story text

PDF books have no headings until they are marked: a paragraph in `*.ocr.json` starting `# ` is a chapter heading (listed in the contents), `## ` a subheading, and `~ ` is left out of the EPUB. For an audiobook, leave out activities, word lists, footnotes, captions and translations. `references/delegated-review.md` has a subagent pass that does this.

## Boundaries

- Apple Vision OCR and EPUB generation run locally on macOS.
- Ordinary conversion needs no network access. With `--ocr ollama`, page images go only to the Ollama server on this Mac.
- The first run compiles the bundled Swift source locally and caches the executable inside the skill.
- If EPUBCheck cannot run because Java is unavailable, report that clearly; the tool still performs structural ZIP and XML checks.

## Upload to Storyteller

Only when the user asks to upload or align books. `scripts/upload-books <books-directory>` takes one folder per book, holding the EPUB and its audio; it does not add audio to the converter's output folders. Run `--dry-run` first and report skipped folders. The real run needs a sign-in. Unless the user has saved one with `--save-login`, have them run it or type the password themselves in a terminal. Do not read or write `~/.config/storyteller-epub/login`. Use `--only <name>` to try one or two books before the whole library. `--status` shows alignment progress. `--publish-to <url> --collection <name>` sends books already aligned locally to another server; run it only when the user asks, and report books it holds back.
