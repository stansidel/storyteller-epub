# Storyteller EPUB Converter Short Instructions

The following documents describe essential commands to prepare Penguin books for alignment.

- [Prepare documents](#prepare-documents)
- [Run local OCR](#run-local-ocr)
- [Review and fix errors with cloud AI](#run-ai-agent)
- [Put epubs to the source dir](#put-epubs-to-the-source-dir)
- [Setup local Storyteller instance](#setup-local-storyteller-instance)
- [Align books in local Storyteller](#align-books-in-local-storyteller)
- [Upload aligned ePubs to the remote Storyteller](#upload-aligned-epubs-to-the-remote-storyteller)

## Prepare documents

Copy the best PDF or Word (DOC and DOCX) files from each book's folder into a single folder, let's call it `penguin-pdfs`.
The best PDF file is the one that contains a cover on the first page, and story text only on the following pages.
If there are several PDFs present in a book's folder, chose the one with less images and exercises.
Prefer files with a single column layout.

Rename each file to `Author - Title`.

## Run local OCR

Run:

`./scripts/storyteller-epub --ocr ollama --output "$HOME/Desktop/Converted Books" $HOME/Desktop/penguin-pdfs/*`

This will process each file in the directory, both Word and PDF, as a separate book.

You can also create a symlink `pdf2epub` to run the command from anywhere: 

The `--ocr ollama` param makes the app use `gemma4:31b` from Ollama for better quality.
You can change the model with the `--ocr-model` param.
Without the `--ocr` param or when Ollama is not available, the script uses Apple Vision. It is faster but less accurate.

```bash
cd ~/bin # Or whatever local bin folder you use
ln -s ~/scripts/storyteller-epub/scripts/storyteller-epub pdf2epub
```

## Run AI Agent

Using Claude with Sonnet Medium:

`Use the storyteller-epub skill to do a delegated review of "~/Desktop/Converted Books"`.

Make sure that the skill is linked to your `~/.claude` folder.

It starts with a trial run on a small selection of books to see if the local model performs well.

Check the epubs with [BookPeek](https://github.com/arytek/epub-quicklook-extension). Ask AI to fix any issues found.
The most likely issues would be exercises/activities and image descriptions mixed with texts, missing heading markings.

## Put epubs to the source dir

Put each epub back to the folders of the books with audio files.

Or ask a simple AI model to do it:

```
Could you copy all epubs from `~/Desktop/Converted Books` to the corresponding folders in `~/Desktop/Penguin Level X`?
```

## Setup local Storyteller instance

Run a local copy of Storyteller (see its [compose.yaml](#storyteller-composeyml) below).

Install `ghost-story` if it's not installed yet:

```bash
npm install -g @storyteller-platform/ghost-story
ghost-story install binary
ghost-story install model large-v3 # or medium.en, which also worked quite well for me
```

Launch the local Whispersync server:

```bash
ghost-story server -m large-v3 -p 9080
# Or ghost-story server -m medium.en -p 9080
```

Tell the local Storyteller to use your local Whispersync in [its Settings](http://localhost:8007/settings),
section "Transcription settings":
- Transcription engine: `whisper.cpp (remote)`
- Server URL: `http://host.docker.internal:9080`
- API Key: \<empty\>

Open it at http://localhost:8007. Create an admin login if the instance is new.

Save login to your local instance for the upload script:

```bash
./scripts/upload-books --save-login
```

## Align books in local Storyteller

Upload all books with the script:

```bash
./scripts/upload-books ~/Desktop/"Penguin Level X" --retry
```

Check the alignment status on Storyteller and using the script:

```bash
./scripts/upload-books ~/Desktop/"Penguin Level X" --status --wait
```

When everything's finished, continue to the next step.

### OR upload each book MANUALLY:

Add books one by one with "Add books" button. Drag the folder with audio files onto the Audio pane and the epub file onto the ePub pane.
Open the book and check that its metadata (title, authors) is correct.

Select all uploaded books in Storyteller by clicking "Edit" and either Select -> Select All or by selecting them individually.
Then click Actions -> Begin processing. Then "Continue where you left off", Start.

## Upload aligned ePubs to the remote Storyteller

Open `~/Documents/Storyteller` and backup all aligned ePub files.

Upload all local Storyteller's files to remote:

```bash
./scripts/upload-books --publish-to https://your.storyteller.instance --collection "Collection Name"
```

## Additional Info

### Storyteller compose.yml

A local Storyteller instance `compose.yaml` file:

```yaml
services:
  web:
    image: registry.gitlab.com/storyteller-platform/storyteller:latest
    volumes:
      - ~/Documents/Storyteller:/data:rw
    environment:
      - STORYTELLER_SECRET_KEY_FILE=/run/secrets/secret_key
    ports:
      - "8007:8001"
    secrets:
      - secret_key

secrets:
  secret_key:
    file: ./STORYTELLER_SECRET_KEY.txt
```
