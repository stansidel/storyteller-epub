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

## Output for each book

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

The converter prefers Apple Vision OCR and keeps the PDF and generated text on the Mac. If Apple Vision is unavailable in a restricted execution environment, it automatically uses a locally installed Tesseract executable. The package includes EPUBCheck 5.4.0; running that validator also requires a local Java runtime.

The first Terminal run may compile the included Swift source if the cached executable is missing or out of date. That requires Apple's command-line developer tools but does not require an internet connection once those tools are installed.
