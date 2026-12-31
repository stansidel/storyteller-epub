# Storyteller EPUB

A Codex skill that converts Word files, and scanned or image-based PDFs, into reflowable, text-based EPUBs for [Storyteller](https://storyteller-platform.gitlab.io/storyteller/) audiobook alignment, then helps review OCR warnings and repair uncertain passages. OCR and EPUB generation run locally on your Mac.

## Requirements

- macOS with Apple's command-line developer tools (`xcode-select --install`)
- Java, for EPUBCheck validation (optional)
- [Ollama](https://ollama.com) with a vision model, only for `--ocr ollama` (optional, better text but slower)
- Tesseract, used only if Apple Vision OCR is unavailable (optional, `brew install tesseract`)

## Install

```bash
git clone https://github.com/stansidel/storyteller-epub.git ~/.codex/skills/storyteller-epub
```

## Use

In Codex:

> Use `$storyteller-epub` to convert these PDFs into Storyteller-ready EPUBs.

In Terminal:

```bash
~/.codex/skills/storyteller-epub/scripts/storyteller-epub \
  --output "$HOME/Documents/Converted Books" \
  "/path/to/Book.pdf"
```

Word files (`.doc`, `.docx`) work the same way; see the [quick start](Storyteller-EPUB-Quick-Start.md#word-files).

The first run compiles the Swift source. See the [quick start](Storyteller-EPUB-Quick-Start.md) for the review workflow and options.

Generated EPUBs, OCR JSON and review pages record the full path of the source PDF, which may include your macOS user name. Check this before sharing them.

Only convert books you have the right to copy.

## Upload to Storyteller

`scripts/upload-books` uploads book folders to a running Storyteller server and starts alignment. Each folder in the directory you give it needs one EPUB and its audio files, in that folder or below it.

```bash
~/.codex/skills/storyteller-epub/scripts/upload-books "/path/to/Books" --dry-run
~/.codex/skills/storyteller-epub/scripts/upload-books "/path/to/Books"
```

It needs Python 3.9 or later, and `ffmpeg` for `.wma` audio, which Storyteller does not accept. The server is `http://localhost:8007` unless you pass `--url`. It asks for your Storyteller sign-in in the terminal. To stop it asking, run `upload-books --save-login` once: it stores the sign-in as plain text in `~/.config/storyteller-epub/login`, readable only by your user. Delete that file to undo it. Run it with `--help` for the other options.

To send books aligned on one server to another, so the second one never has to align them:

```bash
~/.codex/skills/storyteller-epub/scripts/upload-books --publish-to "https://books.example.com" --collection "Graded readers"
```

The collection must already exist. Add `--dry-run` to check the books without contacting the second server, and `--only <title>` to try one first. Books with fewer than half their sentences synced are held back. `--save-login --url <server>` stores a separate sign-in for each server.

## Licence

The code in this repository is released under the [MIT licence](LICENSE). The bundled EPUBCheck 5.4.0 in `vendor/` and its dependencies keep their own licences: see [`LICENSE.txt`](vendor/epubcheck-5.4.0/LICENSE.txt) and [`THIRD-PARTY.txt`](vendor/epubcheck-5.4.0/THIRD-PARTY.txt).
