# Storyteller EPUB: quick start

`storyteller-epub` is a Codex skill that converts scanned PDFs locally into reflowable EPUBs and creates a review package for correcting uncertain OCR. To install it, see the [README](README.md).

## Convert locally and then use the Skill

1. Run conversion in Terminal, outside Codex's restricted environment:
   ```bash
   ~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
     --output "$HOME/Documents/Converted Books" \
     "/path/to/your/PDFs"
   ```
2. Confirm the generated `*.ocr.json` contains:
   ```
   "sourceMode" : "apple-vision"
   ```
3. Give Codex the entire generated book folder, or zip it first. Include:
   - `*.ocr.json`
   - `*.review.html`
   - `pages/`
   - `*.epub`
   - `*.validation.txt`
4. Ask:
   ```
   Use $storyteller-epub in review-only mode on this generated folder. Do not repeat OCR. Compare the OCR paragraphs against the page images, correct only the paragraphs arrays in the JSON, rebuild the EPUB, and confirm EPUBCheck passes.
   ```

## From Codex

Attach one or more PDFs, or put them in a folder, then ask:

> Use `$storyteller-epub` to convert these PDFs into Storyteller-ready EPUBs. Review every flagged OCR passage and rebuild the corrected books.

## From Terminal

Convert one PDF:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --output "$HOME/Documents/Converted Books" \
  "/path/to/Book.pdf"
```

Convert every PDF in a folder:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --output "$HOME/Documents/Converted Books" \
  "/path/to/PDF folder"
```

Add `--recursive` to include PDFs in subfolders. Add `--language fr-FR`, `de-DE`, or another Apple Vision language code for non-English books.

## Better OCR with a local model

Add `--ocr ollama` to read scanned text with a vision model in [Ollama](https://ollama.com) instead of Apple Vision. On the pages tested it was much better at quotation marks and punctuation.

```bash
ollama pull gemma4:31b   # once, about 19 GB
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --ocr ollama --output "$HOME/Documents/Converted Books" \
  "/path/to/PDF folder"
```

- It is slow: about 20 seconds a page on an M3 Max, and it needs plenty of memory.
- `--ocr-model <name>` picks another installed vision model. Cloud models are refused and nothing is downloaded for you.
- If Ollama is not running or the model is missing, Apple Vision is used and the script says so. A page the model fails on also uses Apple Vision, with a warning.
- Apple Vision still reads every page. Where the two readings differ a lot, the page gets a warning: models can drop or invent text.
- In `*.ocr.json`, `sourceMode` is `ollama:<model>` for these pages, and `lines` holds Apple's reading.

## Title and author

Name a PDF or Word file `Author - Title` to set both. The name is split at the first ` - `, and a trailing note in parentheses is ignored. This takes priority over PDF metadata; `--title` and `--author` override it. Other PDF names use the PDF metadata, with the file name as the title if there is none.

## Covers

The cover comes from the first PDF page. If that page is wider than it is tall (an opened-out cover), the script uses the half with less text, or the half that is not blank. If it picks wrongly, rebuild with the side you want; this keeps your OCR corrections:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --cover left --rebuild "/path/to/book.ocr.json"
```

`--cover` accepts `auto`, `left`, `right` or `full` (the whole page), and also works when converting.

### Checking and replacing covers

The script warns about a cover that looks like a text page, has blank margins or is small. These checks run locally. To see every cover at once:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub --cover-sheet "$HOME/Documents/Converted Books"
```

This writes `covers.jpg` in that folder. Fix a book with `--rebuild` plus `--cover-trim`, `--cover-page N` or `--cover-image picture.jpg`. A Word book has a cover only if you convert it with `--cover-image`.

## Word files

Pass a `.doc` or `.docx` file to build an EPUB from its text. No OCR is involved.

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --output "$HOME/Documents/Converted Books" \
  "/path/to/Author - Title.doc"
```

To convert every Word file in a folder and its subfolders, add `--word --recursive`. Without `--word`, a folder input takes only PDFs.

- Without an `Author - Title` file name, a matching `Author - Title` folder name is used. Otherwise the title is the file name. Word's own title and author properties are ignored.
- Lines such as `Introduction`, `Chapter 1 ...` and `Activities` start new chapters. `Part One` is kept above the chapter that follows it.
- Only text is kept: images and italics are dropped. There is no cover unless you pass `--cover-image`.
- Each book gets `<book>.epub` and `<book>.validation.txt`. There is no review page or OCR JSON; to correct the text, edit the Word file and run the command again.

## Output for each book

The output folder and its files are named `Author - Title`, or just the title when there is no author. Books converted earlier keep their names when rebuilt.

- `<book>.epub` - reflowable EPUB for Storyteller.
- `<book>.review.html` - page image and recognised text shown side by side.
- `<book>.ocr.json` - editable review source.
- `<book>.validation.txt` - EPUBCheck result.
- `pages/` - page images used during review.

After correcting only the `paragraphs` entries in the OCR JSON, rebuild with:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --rebuild "/path/to/book.ocr.json"
```

## Offline behaviour

The converter uses Apple Vision OCR unless you pass `--ocr ollama`, and keeps the PDF and generated text on the Mac. If Apple Vision is unavailable in a restricted execution environment, it automatically uses a locally installed Tesseract executable. The package includes EPUBCheck 5.4.0; running that validator also requires a local Java runtime.

The first Terminal run may compile the included Swift source if the cached executable is missing or out of date. That requires Apple's command-line developer tools but does not require an internet connection once those tools are installed.
