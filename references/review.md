# OCR review criteria

Review the converter's warnings first, then spot-check at least the first, middle, and final text pages even when no warnings were emitted.

## Must inspect

- Lines below the configured confidence threshold.
- Text boxes touching a page edge, which can indicate clipping.
- Empty pages other than intentional covers or illustration-only pages.
- Unusual symbols, broken quotation marks, isolated characters, and improbable punctuation.
- Column-order warnings and pages with irregularly placed text.
- Words joined or split at line endings.

## Preserve

- Exact wording and sentence order.
- Paragraph and dialogue breaks visible in the scan.
- Intentional ellipses, interrupted words, dialect, and unusual names.

Exception: fix obvious nonsense even when the page prints it that way, because the text is aligned with a narration. Do not guess when more than one reading is possible.
- Original page boundaries, which the EPUB records as semantic page breaks.

## Repair process

The editable source is `<book>.ocr.json`. Change only each page's `paragraphs` array. Do not edit bounding boxes, confidence data, page numbers, or source metadata. Then run `scripts/storyteller-epub --rebuild <book>.ocr.json` and require a successful validation result before delivery.

If characters are physically absent from the scan, restore them only when a single reading is obvious. Otherwise do not silently reconstruct them from context. Mark the passage unresolved and ask for a better scan or authorised reference copy.
