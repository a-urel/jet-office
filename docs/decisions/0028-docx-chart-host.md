# 0028 — C3: the DOCX chart host, with an embedded workbook

**Status:** Accepted — 2026-12-11 (the owner accepted it with the recommended
answers to Q1 to Q6; proposed 2026-12-11)

Adds to [`0014`](0014-chart-phase-and-drawingml-layer.md), which named C3
"the DOCX host with an embedded workbook", and to
[`0015`](0015-drawingml-layer-imports.md). Supersedes these sentences, whose
records are not edited:

- [`0010`](0010-phase-4-docx-document-model.md), "Out of phase 4": "a chart
  is a picture until then, and charts in opened documents are kept". From
  C3 a chart in a document is a chart (point 1); one that is a picture in
  the file stays a picture (point 2).
- [`0014`](0014-chart-phase-and-drawingml-layer.md), Consequences: "A chart
  in a DOCX stays a picture ... until C2 and C3". Point 1.
- [`0010`](0010-phase-4-docx-document-model.md)'s "The names are fixed as of
  D6", as far as `DocxRunContent` is concerned: point 8 adds a subtype to
  that sealed class, which breaks a caller's exhaustive `switch` over it.
  The owner accepted that break (Q4).

`docs/drawingml-charts.md`, "Open for C3", which is a page and not a record,
said the embedded workbook is "built by `XlsxWriter`"; point 4 builds it
with `XlsxWorkbook` instead.

## Context

C1 (the DrawingML layer) and C2 (the XLSX host: `XlsxSheet.charts`,
`addChart`, `replaceChartAt`, `moveChartAt`, `removeChartAt`,
`writeChartData`) are done and checked in Excel. The DOCX template fill
(T1 to T3) is done and checked in Word. The owner chose C3, the DOCX
chart host, as the next milestone on 2026-12-11. Monépro's document
templates are the consumer.

What exists today (all on `main` at `62d130f`):

- A `w:drawing` whose graphic is a chart is `DocxOpaqueRunContent`,
  inline or anchored, and is saved as read, with its chart part, the
  part's relationships and anything they target
  (`test/docx/model/pictures_read_test.dart`, "anchors, charts and several
  graphics stay opaque"). Nothing under `lib/src/docx/` knows a chart.
- The template fill leaves a chart alone; an anchored chart whose alt text
  holds a tag warns `templateTagNotTyped` (0027, point 3). A repeated
  section copies a chart's drawing with a fresh `wp:docPr` id, and both
  copies name the same chart relationship.
- The DrawingML layer writes and reads `c:chartSpace` as Excel for Mac
  writes it in a workbook. It writes no `c:externalData`, and a part that
  holds one reads as a view without a typed form ("Anything else Excel
  writes is fixed by the writer; a part that differs is not typed",
  `docs/drawingml-charts.md`). Every chart Word writes holds one, so today
  no Word chart would read typed.
- `lib/src/docx/` may import nothing of `lib/src/xlsx/`
  (`test/architecture/layering_test.dart`), and only
  `lib/src/xlsx/cell_encoder.dart` writes a cell (decision 0002). The
  embedded workbook is XLSX, so the DOCX layer cannot build it itself.
- `DocxRunContent` is a sealed class (`lib/src/docx/model/run_content.dart`).
- None of the owner's Word files holds a chart (checked 2026-12-11 by
  listing each package), and no Word-made chart document is on the
  machine. What Word for Mac writes for a chart is therefore known from
  ECMA-376 and from Word files elsewhere, not from a file in the
  repository: a `wp:inline` or `wp:anchor` whose `a:graphicData`
  (`uri` `http://schemas.openxmlformats.org/drawingml/2006/chart`) holds
  one `c:chart r:id`; a part `word/charts/chartN.xml`
  (`application/vnd.openxmlformats-officedocument.drawingml.chart+xml`)
  related from the story part; beside it `word/charts/styleN.xml` and
  `colorsN.xml`; and `c:externalData r:id` with `c:autoUpdate val="0"`
  naming a relationship of type
  `http://schemas.openxmlformats.org/officeDocument/2006/relationships/package`
  to `word/embeddings/Microsoft_Excel_Worksheet.xlsx` (a `Default` content
  type for `xlsx`). The default size, the frame's name, the embedded
  workbook's sheet name and whether it holds a table are estimates until
  the owner's reference file shows them (point 11).

## Decision

1. **A chart in a document is a chart.** A `w:drawing` holding one
   `wp:inline` or one `wp:anchor` (not inside `mc:AlternateContent`) whose
   one `a:graphic/a:graphicData` holds one `c:chart` with an `r:id` naming a
   chart relationship of its own story part is a `DocxChartDrawing`, run
   content beside `DocxPicture`, in the body, a cell, a nested cell, a
   header or a footer. It gives `widthPt` and `heightPt` (`wp:extent`),
   `name` and `description` (`wp:docPr`), `floating` (anchored or not),
   `view` (the `Chart` the part shows, read in the document's theme
   colours) and `typed` (a `DocxChart`, only when writing it again gives
   the part, `xmlDifference` equal, as C2). A read chart is saved as read,
   its part byte for byte, until it is replaced.

2. **What stays as it is.** A chart in `mc:AlternateContent` (Word writes
   the Office 2016 `cx:` kinds so, with a picture fallback), a drawing of
   two graphics and a chart that is a picture in the file (a pasted chart
   image) stay what they are: the last is a `DocxPicture`, the others are
   kept as read. A chart of a kind the writer does not write lists as a view
   without a typed form, as in C2, and a chart's own parts (style, colours,
   `c:userShapes`, its embedded workbook) are kept with it. A chart in a
   footnote, endnote or comment stays opaque.

3. **The data lives in the embedded workbook.** A chart the model writes
   carries `c:externalData` naming an embedded workbook it built, so Word's
   Edit Data opens the chart's own table and redraws from it. The typed
   form carries the `c:externalData` relationship id and its `c:autoUpdate`
   as it carries the ids, so a Word part reads typed when the rest of it
   is what the writer writes. A linked chart (an external target) is read
   and kept; its data is not followed.

4. **The workbook is built by `XlsxWorkbook`.** The embedded workbook is a
   new `XlsxWorkbook` with one sheet, the chart's table written by
   `writeChartData` at A1 (a header row of series names, categories in the
   first column, a column per series, a scatter series an x and a y
   column), and the chart bound to those cells. Its sheet name, and whether
   a table covers the block, are what Word writes (point 11). `XlsxWorkbook`
   rather than `XlsxWriter`, because `writeChartData` already gives the
   chart bound to its cells, in the workbook's date system.

5. **Where that code lives.** A new folder `lib/src/office_charts/`
   may import `lib/src/docx/`, `lib/src/xlsx/` and `lib/src/drawingml/`;
   nothing under `lib/src/` but the barrel imports it. It holds the
   embedded workbook builder and the public chart members of the DOCX
   model as extensions (point 7), as `XlsxCellFormatting` extends
   `NumberFormatter`. The DOCX layer takes the built workbook as bytes and
   never imports `lib/src/xlsx/`. `test/architecture/layering_test.dart`
   gains the folder and its rule; the one cell encoder and decoder stay as
   they are.

6. **Editing.** A chart is added inline, in the body, a cell, a header or
   a footer (`addChart`); a read or added chart, inline or anchored, can be
   replaced (`replaceChartAt`: the chart part rewritten, keeping the
   drawing, the part's language, ids and automatic title when it read
   typed, as C2; and its embedded data rewritten in place: `writeChartData`
   at the top-left of the block the first series names, the old block's
   cells outside the new one cleared and a table over it resized, other
   sheets and cells kept; a new workbook, with `chartDataReplaced`, only
   when the old one is missing, linked or unreadable or no series names a
   block of it), resized
   (`resizeChartAt`: `wp:extent` and nothing else; an anchored chart keeps
   its position) and removed (`removeChartAt`). An inline chart moves with
   its run, by the inline edits that exist. An anchored chart's position
   and wrapping stay as read; adding an anchored chart and moving one are
   not in C3. Each edit is one recorded change, undone and redone
   with the save giving the same bytes.

7. **Parts are given at save, as for pictures.** An added or replaced
   chart's part (`word/charts/chart{n}.xml`, n the lowest no part has and
   no override names), its relationships, its embedded workbook
   (`word/embeddings/Microsoft_Excel_Worksheet{k}.xlsx`), the content types
   and the `wp:docPr` id are given by each save and taken back after it
   (D5's Ruling A), so save, save gives the same bytes and an undo leaves
   nothing. Ids are deterministic from n, as C2's. A removed read chart's
   part and embedded workbook stay in the package, as a template's image
   does (0026, Ruling 9 of T3); a removed added chart leaves nothing. A
   chart that a template section copies gets its own part and embedded
   workbook at save, so no two drawings name one chart part.

8. **Public names (approved by the owner).**
   - `DocxChart`: a chart to add and the typed form of a read one;
     `chart`, `widthPt`, `heightPt`, `name`, `description`, `theme`
     (Office theme by default), `language` (`en-US` by default),
     `autoTitle`. Value equality; read ids are private, as `XlsxChart`'s.
   - `DocxChartDrawing extends DocxRunContent`: what a run holds;
     `widthPt`, `heightPt`, `name`, `description`, `floating`, `view`,
     `typed`. Its text is empty.
   - `extension DocxParagraphCharts on DocxParagraph`: `addChart(DocxChart)`
     returns the `DocxChartDrawing`.
   - `extension DocxRunCharts on DocxRun`: `replaceChartAt(int index, Chart
     chart, {ChartTheme? theme})`, `resizeChartAt(int index, {required
     double widthPt, required double heightPt})`, `removeChartAt(int
     index)`, `index` into `DocxRun.content`.
   - `DocxReadLimits.maxChartPartBytes`, 32 MiB by default, as
     `XlsxReadLimits.maxChartPartBytes`.
   - `DocxWarningCode.chartInvalid` (a chart frame or part that cannot be
     read: a dangling or wrongly typed relationship, a part that is not a
     chart, a part over the cap, a number that does not read; the drawing is
     kept, opaque when its relationship is broken, else listed without a
     view), `chartValueOmitted` (as XLSX's), and
     `chartDataReplaced` (a replace found the embedded workbook missing,
     linked or unreadable and wrote a new one), each with `en`, `de` and
     `tr` messages.
   The barrel already re-exports the `jet_charts_core` types the members
   take. The `Drawing*` types stay private.

9. **The template fill does not fill charts in C3.** A chart in a
   template is kept, copied by sections as point 7 says, and a chart whose
   alt text holds a tag, inline or anchored, warns `templateTagNotTyped`.
   `fill({})` still gives the template back.

10. **Untrusted input.** The chart part is read under `maxChartPartBytes`
    (checked on the entry's declared size first), lazily, never throwing for
    the part itself (decision 0007). An embedded workbook is opened only by
    a replace, with `XlsxReadLimits`' defaults; one that throws
    `XlsxReadException` is not used, and the replace warns
    `chartDataReplaced`.

11. **Word's own file is the template.** The owner makes
    `test/fixtures/owner/docx/chart_reference.docx` in Word for Mac by the
    steps the C3 plan's first package writes in `docs/word-checks.md`; its
    frame, part and embedded workbook fix the estimates above before C3's
    typed form is final, as Excel's files did for C1 and C2.

## Consequences

- `DocxRunContent` gains a subtype: a caller's exhaustive `switch` over it
  no longer compiles until it handles `DocxChartDrawing`. The package is
  `publish_to: none` at `0.1.0-dev.1` and has one consumer; the CHANGELOG
  says so.
- The DrawingML layer learns `c:externalData` (its writer, reader and typed
  form) and its fuzz corpus takes the Word reference parts; it still knows
  neither format.
- The validation chain covers charts in documents: new `c3_*` fixtures in
  `docxFixtures()`, `tool/round_trip_docx.dart` reads every chart,
  `tool/edit_docx.dart` adds one, and `tool/fill_docx.dart` allows a copied
  chart's new parts. The Open XML SDK validates the output.
- The owner's Word check of C3 (`tool/write_c3_check.dart`,
  `docs/word-checks.md`, "C3") opens the fixtures, the owner's reference
  file round-tripped and edited, and Edit Data on an added chart.
- `docs/docx-model.md` gains "What C3 does"; `docs/drawingml-charts.md`
  gains "What C3 closed".

## The owner's answers

The owner answered on 2026-12-11 with every recommendation, relayed by the
team-lead session: Q1, a Word reference file (point 11); Q2, the folder
`lib/src/office_charts/` (point 5), not `lib/src/docx/` importing
`lib/src/xlsx/`; Q3, anchored charts read, replaced, resized and removed,
not added or moved (point 6); Q4, the names of point 8 and the sealed
subtype; Q5, the embedded data rewritten in place (point 6); Q6, template
chart placeholders in a later milestone (point 9).

## What this does not decide

- Template chart placeholders (a chart whose alt text is a tag, filled from
  a `Chart` value): a later milestone.
- Adding and moving anchored charts, and a public type for a floating
  position.
- Refreshing a chart's caches from its embedded workbook, or the
  workbook from edits elsewhere: caches stay as written, as C2's decision 5.
- Charts in PPTX, the `cx:` kinds (0017's order), and charts in
  `XlsxListExport` or `DocxListExport`.
- The exact bytes of Word's parts: the owner's reference file (point 11)
  fixes them before the typed form is final.
