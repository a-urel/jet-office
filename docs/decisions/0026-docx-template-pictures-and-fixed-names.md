# 0026 — DOCX template pictures, anchored placeholders, and the template names fixed at T3

**Status:** Accepted — 2026-12-09 (the owner chose (a) for anchored
pictures, a new owner file `template_pictures.docx` for the Word check, kept
`double` and approved the names)

Supersedes these parts of [`0024`](0024-docx-template-fill.md) and
[`0025`](0025-docx-template-sections-and-fill-rules.md), which are not edited:

- 0024, Decision, "Pictures both ways": "keeping the template's size". The
  template's picture keeps its *box*; by default the new image keeps its own
  ratio inside it, so one side of the box can shrink (point 2 below).
- 0024, What this does not decide, "Whether anchored pictures' images can be
  swapped in T3": point 4.
- 0024, What this does not decide, "Public names and signatures. Settled in
  the plan and fixed at T3": point 6.
- 0025, point 5, "never in `[Content_Types].xml` or another part": a fill
  that places a picture may add parts and relationships (point 5 below).
- 0025, point 8, "An anchored picture's alt text is not scanned": point 3.
- 0025, What this does not decide: "Pictures (T3): the alt-text attribute of a
  picture placeholder and the size rules of picture values" (points 1 and 2)
  and "A `double` is accepted as a number" (point 7).

## Context

Milestones T1 (values) and T2 (sections) of the template fill are built and
their owner's Word checks are recorded. T3 is pictures, proof and release
readiness (0024, "Milestones T1 to T3"). The design
(`docs/superpowers/specs/2026-11-12-docx-template-fill-design.md`, §7,
git-ignored) gives two picture forms: a placeholder picture whose alt text is
a tag, and a text tag whose value is a picture. The T3 plan
(`docs/superpowers/plans/2026-12-09-t3-docx-template-pictures.md`,
git-ignored) states the rules the code follows, each with its test in
`docs/docx-model.md`, "What T3 does".

A picture read from a file is written as read: the model types its size,
name, description and image and edits none of them (`docs/docx-model.md`,
"Pictures"). An anchored (floating) picture is opaque. None of the owner's
committed Word files holds a picture (checked 2026-12-09), so the owner's
sample, which 0024 waits for before deciding the anchored swap, does not
exist yet.

## Decision

**A placeholder picture keeps its place, box and formatting and shows the new
image; a picture value in a text tag becomes an inline picture as
`addPicture` makes one. What cannot be filled stays and warns. The template
fill's public names are fixed at T3.**

1. **The placeholder.** An inline picture is a placeholder when its
   `wp:docPr/@descr`, trimmed of white space, is exactly one value tag
   without a format (`{{logo}}`, `{{imza.satici}}`) or `{{.}}`; else, when `descr` is absent or holds no `{{`, when its
   `wp:docPr/@name`, trimmed, is; a `descr` holding `{{` decides alone. `descr` is what Word for Mac's Alt Text
   pane writes. `@title` is not read. An attribute holding `{{` that is not
   exactly such a tag (text around it, a format, a section tag) makes no
   placeholder and warns `templateTagMalformed`. A placeholder is looked up
   as a value tag is (0025, point 3) and counts against `maxTags`.
2. **Its size.** The template's `wp:extent` is the box; a box with a missing or zero side
   takes the image's own size, as `addPicture` computes it. By default the image
   keeps its ratio: the side that would overflow is the box's, the other is
   scaled down, the picture never grows past the box. A picture value may ask
   to fill the box exactly (stretch). The picture's `a:xfrm` extent follows
   `wp:extent`; its position, rotation, effect extent, crop, border and
   effects stay. Extensions of `a:blip` that name another image (an SVG
   version, an artistic effect layer) and `a:blip/@r:link` are removed, as
   they would show the old image. The alt text becomes the value's
   description or is removed; a name that held the tag becomes
   `Picture <id>`, the `wp:docPr` id as read. A missing name keeps the picture and warns
   `templateValueMissing`, `null` keeps it silently, and `removeMissing`
   removes nothing of a picture. A value that is not a picture, an image
   that is not a PNG or a JPEG, or a text tag's picture whose computed side
   passes 1584 points keeps the placeholder or the tag and warns
   `templateValueNotPicture`. A format on a text tag whose value is a
   picture is ignored.
3. **Placeholders the fill cannot reach are reported.** The scan of opaque
   content also reads `wp:docPr/@descr` and `@name` of drawings in text
   boxes, content controls, `mc:AlternateContent` and tracked insertions, and
   reports a tag there as it reports one in text.
4. **Anchored pictures.** A new, narrow rule of
   the DOCX model (`lib/src/docx/`, not `lib/src/drawingml/`): an anchored
   `w:drawing` whose one `wp:anchor` shows one `pic:pic` may have its image
   replaced by points 1 and 2, its anchor kept at its top-left corner; the
   rest stays opaque and is written as read; the public model does not type
   it.
5. **What the tools prove, with pictures.** Besides 0025 point 5, a fill that
   places a picture may add media parts (`/word/media/…`), may add image
   relationships to the relationships part of a story it changed (nothing
   else there may change), and may add a `Default` for `png` or `jpeg` to
   `[Content_Types].xml`. The template's own image stays in the package,
   even when no picture shows it any more.
6. **Names.** After T3, renaming or removing a public name of the
   template fill is a breaking change: `DocxTemplate` (`fill`, `tags`,
   `fillDocument`, `tagsOf`), `DocxTemplateOptions` (`locale`,
   `removeMissing`, `maxCopies`, `maxSectionDepth`, `maxTags`),
   `DocxTemplateTag` (`kind`, `name`, `format`, `text`, `part`, `location`,
   `problem`, `depth`), `DocxTemplateTagKind` (with `picture` added for
   placeholders), and the new `DocxTemplatePicture` (`image`, `widthPt`,
   `heightPt`, `fit`, `description`) and `DocxTemplatePictureFit`
   (`keepRatio`, `stretch`), as the T3 API review leaves them. A bare
   `OfficeImage` in the data is a `DocxTemplatePicture` with its defaults.
7. **`double`.** A `double` stays accepted as a number beside
   `FormatDecimal`, shown as Excel shows that double; the docs say exact
   amounts go in as `FormatDecimal`.

## Consequences

- No new warning code. `templateValueNotPicture` is raised for the first
  time; its doc and `templateValueNotText`'s change, and so do their
  messages in `en`, `de` and `tr`, which the native-speaker check covers.
- A filled document is larger than the template by each new image, and keeps
  the template's placeholder image.
- `docs/docx-model.md` gets a row for the anchored image swap,
  and the fuzz corpus an anchored placeholder.

## What this does not decide

- Pictures in a merged document of many records (its own milestone, 0024).
- A picture value in a `MERGEFIELD`: it is not text and warns
  `templateValueNotText`, as now; Word's `INCLUDEPICTURE` is not filled.
- Typing anchored pictures in the public model (0021).
