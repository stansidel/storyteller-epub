# Delegated review

A lower-cost way to run the review: cheap subagents proofread the OCR text, opening page images only when the text does not settle a doubt, and scripts do the rest. Use it only when the user asks for a delegated review or for local or cheaper models.

The repair rules in `review.md` apply except where this file differs. Which pages to inspect differs: every page's text is read, flagged or not, because unflagged pages have errors too.

## Coordinator

Keep your own context small. Do not read book text or open page images yourself. Review books already converted; do not run the conversion again unless asked.

## Steps

1. **Prepare.** `scripts/review-text prepare <output-directory> --work <temporary-directory> --limit 8` picks books not yet reviewed, saves each original as `*.ocr.json.orig`, strips printed page numbers, rebuilds pages whose two columns were read across each other, and writes one task folder per book. It skips books prepared but not yet applied, so it is safe to run while proofreaders are working.
2. **Proofread.** Start one cheap subagent (Claude Haiku, or the cheapest your tool offers) per task folder, at most 8 at once, with the brief below.
3. **Apply.** `scripts/review-text apply <task-folder> [...]` applies the fixes, rebuilds, runs EPUBCheck and records each book as reviewed. Do not open `fixes.json` unless a book reports failures.
4. **Repeat** until nothing is pending. Check plan usage after each batch if your tool can, and stop before the next batch would exceed the limit. A later run resumes where this one stopped.
5. **Covers.** Check them as `SKILL.md` describes.

Word-file books have no OCR data. Check only the title, author and section list.

If subagents are unavailable, say so and ask before doing the proofreading yourself.

## Subagent brief

Give each subagent this, with the task folder filled in:

> Proofread the OCR text of one scanned book to repair OCR damage, working from the text. The book is used to align an audiobook, so the text should match what a narrator would read.
>
> Task folder: `<task-folder>`. Read all of `text.txt`, in parts if needed (`=== page N`, then `[i] paragraph`). `task.json` gives the folder of page images (`page-NNN.jpg`). Read nothing else and edit no other files.
>
> - Fix what is certain from the text: missing or broken quotation marks, `?` or `.` in place of a closing quote, stray spaces around quotes, non-words, wrong words, broken list labels, and margin labels or running titles that leaked into the text.
> - Fix obvious nonsense even if the page prints it that way, and restore an obvious hidden or clipped word. Never guess when more than one reading is possible.
> - Never reword or improve grammar or style. Keep unusual names, dialect and simple phrasing.
> - Open a page image only when the text does not settle a doubt, and for empty pages. Images are expensive.
>
> Write `fixes.json` in the task folder: `{"fixes": [...], "unsure": [{"page": N, "text": "...", "why": "..."}]}`. A fix is `{"page": N, "paragraph": i, "old": "exact substring occurring once in that paragraph", "new": "replacement"}`. Fixes in one paragraph must not overlap. For text on an empty page use `"paragraph": 0, "old": ""`. If a page's reading order is wrong, use `{"page": N, "paragraphs": [all paragraphs in order]}`.
>
> Reply with only the number of fixes, of images opened and of unsure passages.

## Headings and story-only text

Run after the fixes are applied: proofreading leaves chapter headings as ordinary paragraphs, and activities, footnotes and captions inside the story. The EPUB should hold what a narrator reads, with chapter headings.

In `*.ocr.json`, a paragraph starting `# ` is a chapter heading, `## ` a subheading, and `~ ` is kept in the file but left out of the EPUB.

1. `scripts/review-text layout <output-directory> --work <temporary-directory>` writes one task folder per unmarked book, listing its text line by line.
2. Start one cheap subagent per folder, at most 8 at once, with the brief below.
3. `scripts/review-text layout-apply <task-folder> [...]` marks the text, rebuilds and prints the chapter list. Compare that list with the book's contents page.

### Layout brief

> Mark the structure of one scanned graded reader, for an EPUB that will be aligned with its audiobook. Keep only what a narrator reads: the title of each chapter or story and its text.
>
> Task folder: `<task-folder>`. Read all of `lines.txt`, in parts if needed. After `=== page N` (one scanned page or two-page spread) each line is `id<TAB>flags<TAB>text`, one printed line per id. Flags: `R` right half of the scan, `B` larger type, `>` indented. `units.json` names the folder of page images. Open an image only when the text does not settle what something is. Read nothing else and edit no other files.
>
> Write `marks.json` in the task folder:
> `{"omit": ["1-140", 266, "310-355"], "chapters": [236, "520-521"], "subheadings": [244], "breaks": [], "moved_headings": [{"text": "Our future", "from": 273, "before": 269}], "omit_right_pages": false, "notes": []}`
>
> - `omit` (ids or ranges): cover, title, copyright and series pages; the printed contents list; author notes and introductions about the book's series; activities, exercises, answers, projects, word lists, glossaries and footnote definitions; picture captions, diagram, chart and map labels; running titles, page numbers and stray scraps; advertisements and back cover. Keep a story introduction that the book lists as a section.
> - `chapters`: one entry per chapter or story title, giving the heading lines only, never the chapter's text: `520`, or `"520-521"` for "CHAPTER" with the title under it. Include "Introduction" if kept. Where the printed heading is incomplete in the text, such as a chapter number drawn as a graphic, write it out: `{"ids": "520-521", "title": "Chapter 2 A World of Water"}`.
> - `subheadings`: section headings inside a chapter.
> - `breaks`: ids that start a new paragraph but lack `>`.
> - `moved_headings`: a subheading that landed inside a sentence: its exact words, the id holding them, and the id of the first line of the section it heads. Do not also list it under `subheadings`.
> - `omit_right_pages`: true only when every right-hand page is a translation.
> - `notes`: anything you could not settle.
>
> Never omit story text. When unsure whether something is part of the story, keep it and add a note. Reply with only the number of chapters, of omitted lines and of notes.

## Report

One short report at the end, from `scripts/review-text report <output-directory>`: books reviewed and pending, any EPUBCheck failures or failed fixes, and where the unsure passages are recorded (`*.reviewed.json`). Say that the review worked from text, so errors that read naturally, such as a dropped line or a plausible wrong word, can remain.

## Optional extra opinions

Only if the user asks:

- A local Ollama vision model can propose corrections without using plan limits. It is slow (about 16 seconds a page on one tested Mac) and its proposals need checking against the images.
- `codex exec -s read-only` can settle unsure passages. It sends those pages to OpenAI.

## Trial first

For a new set of books or a different subagent model, run one book (`--limit 1`), compare a few changed pages with their images, then report the results, time and usage before continuing.
