# 0030 — DOCX: the order of the features of 0022, and content controls (D7)

**Status:** Accepted — 2026-12-15 (the owner accepted it with the recommended
answers to Q1 to Q8; proposed 2026-12-15)

Adds to [`0022`](0022-document-features-covered-in-the-end.md), which
covers tracked changes, comments, notes, content controls and a table of
contents "in an order the owner sets", and to
[`0024`](0024-docx-template-fill.md), which left controls as placeholders to
this milestone. It supersedes these sentences, whose records are
not edited:

- [`0024`](0024-docx-template-fill.md), Decision, Syntax: "Content controls
  are not placeholders in this phase." Point 7.
- `0024`, Decision, 0022's preservation: "A tag inside one of them, or in a
  part the model keeps opaque (footnotes, endnotes, comments, text boxes,
  anchored pictures), is not filled and warns", as far as "one of them" is a
  typed content control. Point 6. For every other place it stands.
- [`0025`](0025-docx-template-sections-and-fill-rules.md), point 7: "*Inline*:
  both tags in one paragraph and one inline list (the paragraph's runs, or one
  hyperlink's)." A typed inline control's content is a third such list.
  Point 6.
- `0025`, point 10: "in a paragraph's own runs and inside a typed hyperlink,
  not only in the paragraph's own runs". A `MERGEFIELD` in a typed control is
  typed too. Point 6.
- [`0026`](0026-docx-template-pictures-and-fixed-names.md), point 3, as
  [`0027`](0027-docx-template-pictures-as-built.md), point 3, widened it: the
  words "content controls" in the list of places whose picture placeholders
  are reported and not filled, for a typed control. Point 6.
- [`0010`](0010-phase-4-docx-document-model.md), What this does not decide:
  the names are "Settled milestone by milestone and fixed at D6", as far as
  the sealed classes `DocxBlock` and `DocxInline` are concerned: each gains a
  subtype. Point 2.

`0024`'s "A tag that crosses anything else (a tab, a picture, a field, a
tracked insertion, a content control, a link's edge) is not filled, and warns"
stands: a control's edge is still an edge.

## Context

Template fill, the first of the document features, is done (T1 to T3), and so
are charts in documents (C3). The five features of 0022 are next, and 0022
asks that templates lead.

What existed when this was proposed:

- A `w:sdt` was opaque: an opaque block or inline with its visible text, or a
  kept child of a table or a row. It was saved as read, and a copy of it got
  a fresh id.
- A tag in a block or inline control was reported with
  `templateTagInContentControl` and not filled.
- A tag in a control around a table row or a cell was **neither filled nor
  reported**, against `0024` and 0022's "no edit may drop or break it
  silently". Found while planning, and fixed on its own, before D7; point 5.
- The owner's `template_invoice.docx` had a block control in both footers,
  Word's page number gallery. No owner file had any other kind.

## Decision

1. **The order.** Content controls (D7), the table of contents (D8),
   footnotes and endnotes (D9), comments with replies (D10), tracked changes
   (D11). Controls come first because they mark placeholders, and because
   their container is what the later features reuse; tracked changes come
   last because they are largest and templates need them least.

2. **A control is a typed container.** `DocxBlockContentControl` is a
   `DocxBlock` that holds blocks, `DocxInlineContentControl` a `DocxInline`
   that holds inlines; both are a `DocxContentControl`. The tree is not
   flattened: a control is one item where it stands. A `w:sdt` of any other
   form than the schema's stays opaque, and what the model does not type in
   `w:sdtPr` stays in place.

3. **Every kind is read; six are created**: plain text, rich text, checkbox,
   drop-down list, combo box and date. Text, item, check and date can be set;
   setting one ends the placeholder state. Locks guard a user in Word, not
   this API, and stay.

4. **A bound control is unbound when written.** Word shows the value of the
   bound store, so a write removes the control's data binding and warns
   `contentControlBindingRemoved` at save. The store is not changed.

5. **Controls around rows and cells stay opaque in D7**, outside `rows` and
   `cells` as today. Tags in them are reported with
   `templateTagInContentControl` and not filled. That reporting is the fix of
   the defect above, made on its own before D7; D7 keeps it.

6. **The template fill goes into typed controls.** A tag, a merge field or a
   picture placeholder inside one is filled in place by the rules of 0024 to
   0027, and the control stays around it. An inline section's two
   tags must be in the same inline control, and a block section's in the same
   block control, or both outside; a section over table rows is chosen by the
   cells its tags are in, whether or not inline controls stand around them.

7. **A control can be the placeholder.** One whose `w:tag` is a value tag in
   braces, `{{firma.unvan}}`, is filled by its kind: text, the list item with
   that value or text, the check by the truth rule of sections, the date, or
   the picture. Names, formats, scopes and missing values are 0024's. A value
   a drop-down does not list warns `templateValueNotInList` and changes
   nothing. A tag without braces is an ordinary control's and is never read.
   A filled control keeps the bare name as its `w:tag`.

8. **Word's own file comes first.** The owner makes
   `content_controls_reference.docx` in Word before setting and creating
   controls is built, as for C3 (0028, point 11). Reading them does not wait.

## Consequences

- An exhaustive `switch` over `DocxBlock` or `DocxInline` no longer compiles
  until it handles a control. The package is unpublished and has one consumer;
  the CHANGELOG says so.
- A template whose control holds a tag, which only warned, is filled.
- `DocxTableCell.text` includes the text of a block control in the cell, as
  Word shows it.
- Two warning codes need messages in `en`, `de` and `tr` and the
  native-speaker check.
- New `d7_*` fixtures, both DOCX fuzz corpora and the validation chain cover
  controls, and D7 is done when the owner's Word check is recorded in
  `docs/word-checks.md`.

## The owner's answers

Asked with their options on 2026-12-15 and all answered as recommended:

1. The order: content controls, table of contents, notes, comments, tracked
   changes (point 1).
2. The names of point 2, with a new subtype in each of the two sealed classes.
3. A control says it is a placeholder by a `w:tag` in braces, never by a bare
   name (point 7).
4. Writing to a bound control writes the value, removes the binding and warns
   (point 4).
5. The owner makes the reference file, before controls are written or created
   (point 8; the steps are in `docs/word-checks.md`, "D7 reference file").
6. Controls around rows and cells stay opaque in D7 (point 5). If the
   reference file shows that Word makes cell controls in ordinary use, typing
   them is put to the owner again.
7. The library creates plain text, rich text, checkbox, drop-down list, combo
   box and date (point 3).
8. This record is accepted.

## What this does not decide

- The design of D8 to D11: each has its own plan and record.
- Sections marked by a control (`{{#name}}` in `w:tag`) and Word's repeating
  section as a section.
- Writing custom XML stores, and the glossary part a new control's own prompt
  text needs.
