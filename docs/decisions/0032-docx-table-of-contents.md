# 0032 — DOCX: the table of contents (D8)

**Status:** Accepted — 2026-12-16 (the owner accepted it after the probe in
Word for Mac; proposed 2026-12-16)

Adds to [`0022`](0022-document-features-covered-in-the-end.md), which covers
"inserting the `TOC` field and filling its result from the document's headings"
and says that such a table "shows no page numbers until Word updates the
field", and to [`0030`](0030-docx-content-controls.md), which put it second and
left its design open. It supersedes these sentences, whose records are not
edited:

- [`0025`](0025-docx-template-sections-and-fill-rules.md), point 5:
  "`comparePackages` finds differences only in the main part and in the header
  and footer parts that held a tag the fill fills, never in
  `[Content_Types].xml` or another part". A fill that updates a contents table
  may also change the settings and styles parts, and add them with their
  relationships and content types. Point 5. `fill({})` still changes nothing.
- `0025`, point 6, `maxCopies`: "the units, blocks, rows or inlines, the copies
  of all sections add" and "checked before a section is copied". The entries a
  fill writes count too, checked before the first table is written. Point 5.
- `0025`, point 7, "with one `templateRepeatDroppedAnnotation` per section",
  and [`0024`](0024-docx-template-fill.md)'s "Copies keep bookmarks, comment
  anchors and note references in the first copy only, with a warning", as far
  as the only marks dropped are `_Toc…` bookmarks and the tables were updated.
  Point 6.
- `0024`, "A fill changes only what it fills": it also changes the contents
  tables whose headings it changed. Point 5. `comparePackages` still proves the
  rest.

## Context

Word's contents table is a field over several paragraphs; the model keeps it
and knows nothing of it. A filled template therefore shows stale entries, tags
among them, and a removed heading's entry goes unnoticed. The library does no
layout.

## Decision

1. **Kept.** A contents table in a file is ordinary blocks and stays as read
   until a caller or a fill updates it. The model gives a view of it, found by
   its field and never by the gallery's name, which is localized.

2. **Entries are the document's headings**: the styles named `heading N`, and
   paragraphs with an outline level when the field asks for them. A field with
   a switch the library does not know is not updated.

3. **No page number is written**, and an update removes the old ones, and the
   list numbers shown in old entries. Automatic heading numbers are left to
   Word. A table whose entries are already right is not touched.

4. **Asking Word** is the document's setting `updateFieldsOnOpen`
   (`w:updateFields`); `w:dirty` on the field does the same in Word for Mac and
   is not written. Creating a table sets it unless told not to.

5. **A template fill updates** the contents tables when it changed, added or
   removed a heading, and asks Word then; an option turns off the asking or
   both. Copies of headings get bookmarks and entries of their own. The entries
   a fill writes count towards `maxCopies`. A table it cannot update warns
   `templateContentsNotUpdated`; a styles or settings part that cannot be read
   or written is such a case and never fails the fill.

6. **Warnings in old entries.** A tag shown in an old entry, and a `_Toc…`
   bookmark a copy dropped, are not warned about when the table is updated, and
   are as before when it is not.

7. **Created in the plain form** that Word for Mac's automatic designs have,
   without a content control.

## Consequences

- A document with `updateFieldsOnOpen` makes Word for Mac ask at each open, in
  two windows, until the document is changed and saved: updating alone is no
  change to Word, and Cmd+S then writes nothing. Automatic heading numbers come
  only when the reader picks the whole table ("Tüm tabloyu güncelleştir") in
  the second window. The probe is in `docs/word-checks.md`, "D8 probe".
- The setting asks for every field of the document, not only the contents
  table.
- Templates with a contents table fill differently than before.
- `DocxBuiltInStyle` and `DocxWarningCode` gain values.

## The owner's answers

Given on 2026-12-16:

1. Word asks at open, and a document can turn it off (point 4). Asked again
   with the probe's result, two windows at every open until the document is
   changed and saved, the owner kept it, with a note to improve it later.
2. A fill refreshes the table when headings changed, and that can be turned off
   (point 5).
3. Automatic heading numbers come when Word updates the table (point 3).
4. This record is accepted.

## What this does not decide

- Lists of figures and tables, indexes, the switches that are only kept, and
  computed list numbers.
- How to spare the reader Word's two windows: the public issue
  a-urel/jet-office#13. Marking only the page number fields was tried and
  spares neither.
