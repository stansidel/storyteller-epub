# Delegated review

A lower-cost way to run the review: local models do the first pass, cheap subagents verify it, and you coordinate. Use it only when the user asks for a delegated review or for local or cheaper models.

The criteria and repair rules in `review.md` still apply. This file only says who does what.

## Coordinator

Keep your own context small. Do not read whole OCR files or open page images unless you are settling a dispute. Review books already converted; do not run the conversion again unless asked.

## Steps

1. **First pass.** For each page `review.md` requires (all warnings, plus the first, middle and last text pages), have a local Ollama vision model compare the page image with its OCR text. Use `qwen3.8:27b` unless the user names another; confirm with `ollama show` that it lists `vision`. Run one model at a time. It returns only proposed corrections, or "no change".
2. **Verification.** Have a cheap vision subagent (Claude Haiku, or the cheapest one your tool offers) check each proposed correction against the page image before it is applied. Reject rewording, "improved" grammar and text that is not visible on the page. The same subagent checks any page the local model failed on.
3. **Second opinion.** Only for passages still unresolved, ask `codex exec -s read-only`, sending those pages and not whole books. This sends book content to OpenAI: skip it if the user wants nothing sent there, or if you are Codex.
4. **Finish.** Edit only the `paragraphs` arrays, rebuild each changed book, and check covers as `SKILL.md` describes.

Word-file books need no OCR review. Check only the title, author and section list.

If Ollama, the model or subagents are unavailable, say so and ask before doing that work yourself.

## Trial first

Unless the user says a trial has already passed, do one book only. Before applying its changes, have the subagent also check 5 pages the local model marked "no change", to see what it misses. Then stop and report the results, the time taken and whether the local model is good enough to continue.

## Report

For each book: EPUBCheck result, unresolved passages and the final EPUB path.
