# 0033 — DOCX: a new table of contents stands in Word's gallery control

**Status:** Accepted — 2026-12-16

Supersedes point 7 of [`0032`](0032-docx-table-of-contents.md), "Created in the
plain form that Word for Mac's automatic designs have, without a content
control", and nothing else of it.

## Context

Point 7 was read from Word's gallery file, not from a document Word saved. The
owner then inserted the automatic design "Klasik" in Word for Mac 16.115.2 and
saved the document (`contents_reference.docx`, 2026-12-16). There the whole
table, with its title, stands in a content control.

## Decision

A table of contents the library creates stands in a block content control
(`w:sdt`) with `w:docPartObj`, the gallery `Table of Contents` and
`w:docPartUnique`; its title and its entries are in the control.

A table a file already has keeps the form it has, with or without a control. A
table is still found by its field and never by the control.
