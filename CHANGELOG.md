# Changelog

## Unreleased

### Added

#### Phase 3, the workbook model, W1 (foundation)

- `XlsxWorkbook` opens an XLSX file from bytes (`XlsxWorkbook.open`, within
  `XlsxReadLimits`) or starts an empty one (`XlsxWorkbook()`), reads cells
  (`XlsxSheet.cellAt`, `rows`), sets them (`setCell`: `String`, `num`, `bool`,
  `DateTime`, `XlsxDate`, `XlsxDecimal`, `XlsxFormula`, `null`) and saves
  (`save`, `saveTo`). A sheet loads on first use into a compact cell store;
  what the model does not type is kept as written, so an opened file saved
  without a change is semantically equal to the input (decision 0009).

#### Phase 3, the workbook model, W2 (styles and layout)

- Cell styles (`styleAt`, `setStyle`, `XlsxCell`), rows (`XlsxRowFormat`),
  columns, merges, views and panes, tab colours, the active sheet and colour
  resolution, with the writer's types. Styles are append-only.

#### Phase 3, the workbook model, W3 (sheet and workbook features)

- Defined names, print settings, auto filters, sheet and workbook protection,
  hyperlinks, data validations, conditional formats (Excel 2010's too) and
  document properties, typed with the writer's types and checks.

#### Phase 3, the workbook model, W4 (objects)

- Rich text cells, notes, pictures and tables (`richTextAt`, `setNote`,
  `addPicture`, `addTable`, `setTableStyle`, `resizeTable`, `removeTable`);
  charts, shapes, form controls and threaded comments beside them are kept as
  written.

#### Phase 3, the workbook model, W5 (structural editing)

- `insertRows`, `deleteRows`, `insertColumns`, `deleteColumns`, `renameTable`,
  `renameSheet`, `moveSheet` and `addSheet(position:)`, rewriting every
  reference to what moved as Excel does; `transaction`, `undo` and `redo` with
  `XlsxChangeSet` and `XlsxChange` (no undo stack in the library); the public
  formula lexer `lexFormula`. Two warning codes: `referenceNotShifted` and
  `formulaUnlexable`.

#### Phase 3, the workbook model, W6 (proof and release; the names are fixed)

- A shape's `textlink` is a held reference and shifts with structural edits;
  anchors inside `mc:AlternateContent` move like bare ones (a mixed or
  anchorless alternate content stays whole and warns `referenceNotShifted`).
- A table's totals cell that holds its column's `SUBTOTAL` over the body keeps
  covering the body when rows or columns are inserted or deleted; before, rows
  inserted at the edges of the body left it on the old range and Excel
  repaired the table.
- Writer parity holds over every fixture of `allFixtures()` except `c1_kinds`
  and `c1_options`, whose charts come with C2.
- Benchmarks of generating workbooks with the model: 100,000 rows of 12
  columns in 3.7 s on the VM and 6.8 s in Chrome (the writers 1.7 s and
  3.9 s), 1,000,000 rows in 38.6 s and 72.1 s, about 30.7 bytes per cell
  retained (`docs/benchmark.md`, "Model generation figures").
- The README has a "Workbook model" section and the example opens, edits and
  generates a workbook with the model.
- The model's names are fixed as of W6: a rename later is a breaking change.
  Known gaps that remain: nothing is compacted, there is no `removeSheet`,
  charts stay opaque until C2. The rules, each with its test, are in
  `docs/xlsx-model.md`.

#### Phase 4, DOCX, D1 (foundation)

- `DocxDocument` opens a DOCX file from bytes (`DocxDocument.open`, within
  `DocxReadLimits`), reads and edits the paragraphs of its body, and saves
  (`save`, `saveTo`) with nothing lost: a body never accessed or never
  edited is copied byte for byte, an edited one is written from the model,
  and what the model does not type (tables, content controls, tracked changes, hyperlinks, drawings,
  fields, the final section) is kept as written in `DocxOpaqueBlock`,
  `DocxOpaqueInline` and `DocxOpaqueRunContent`.
- Typed: `DocxBody`, `DocxParagraph`, `DocxRun` and `DocxRunContent`
  (`DocxText`, `DocxTab`, `DocxBreak`, `DocxCarriageReturn`), with the
  paragraph and run style. Edits are atomic.
- Text rules: `\t` and `\n` become a tab and a break, characters XML forbids
  are removed with a `DocxWarning` (`invalidCharactersRemoved`),
  `xml:space` is set only for text set through the API.
- `DocxDocument()` starts a document like Word for Mac's blank one: A4
  portrait, Aptos 12 through the theme, Word's en-US style ids, no locale and
  no document properties yet.
- The file is untrusted input: `DocxReadException` with a `DocxReadFailure`
  (`notZip`, `corruptZip`, `encrypted`, `legacyDoc`, `unsupportedFormat` for
  Strict OOXML, XLSX and PPTX, `missingDocument`, `malformedXml`,
  `limitExceeded`). Warnings come in English, German and Turkish.
- `pPr` and `rPr` children are written in schema order. Once a part is
  written from the model that holds for every container in it, not only the
  one edited; a document with no edit saves its main part as it was.
- Known gaps: the visible text of an opaque inline holding
  `mc:AlternateContent` or a text box is empty; tables are opaque until D3;
  the final section is opaque until D4; new documents have no `docProps`
  until D5. Whether the Word XML in a new document may ship under the
  package's licence is an open question (`NOTICE`).
- Verification: round trips of generated files, LibreOffice's re-save,
  packaging variants of other producers and the owner's Word for Mac files;
  Open XML SDK validation and LibreOffice's text export in CI; a seeded fuzz
  test in the gate. The owner's Word check is recorded in
  `docs/word-checks.md`; the rules are in `docs/docx-model.md`.

#### Phase 4, DOCX, D2 (formatting, styles and lists)

- Run and paragraph properties are typed: `DocxRun.properties`
  (`DocxRunProperties`: fonts, bold, italic, caps, small caps, strike,
  underline, colour, highlight, shading, size, vertical alignment, character
  spacing, language) and `DocxParagraph.properties`
  (`DocxParagraphProperties`: alignment, indentation, spacing, keep options,
  outline level, borders, shading, tab stops, numbering), with the values
  `DocxColor`, `DocxFonts`, `DocxUnderline`, `DocxShading`, `DocxBorder`,
  `DocxIndentation`, `DocxSpacing`, `DocxTabStop` and their enumerations.
  Lengths are points at the API; a value out of range throws before
  anything changes. A property the model does not understand, or a value it
  cannot read, is kept as written and reads `null`.
- `DocxDocument.styles` (`DocxStyles`): the document defaults and every
  style by id or name, `add` for a custom style, and Word's built-in styles
  (`DocxBuiltInStyle`, `idOf`, `ensure`) added on demand with Word's own
  definitions. Built-ins are recognized by their English name, so
  `style = 'Heading1'` lands on `Balk1` or `berschrift1` in a Turkish or
  German document and adds no second heading.
- `DocxDocument.numbering` (`DocxNumbering`): definitions and instances,
  `addBulletList`, `addNumberedList` and `addInstance` (with start
  overrides) with the lists Word's toolbar writes, and `DocxBody.addListItem`.
- Two warnings, for references set through the API or moved in from another
  document: `styleNotFound` and `numberingNotFound`, in English, German and
  Turkish.
- A styles or numbering part that was loaded and not changed is saved with
  its original bytes; a part with a change is written from the model, which
  drops comments directly under its root and its definitions, and those
  between the children of a properties container. A theme colour
  is written with `w:val="auto"` beside its theme attributes (the Open XML
  SDK accepts it; a reader that ignores `themeColor` shows automatic).
- Known gaps: the paragraph mark's `rPr`, table style parts, `...Chars` and
  universal measures (read as `null`), complex-script formatting and art
  borders are not typed; a dangling reference read from a file is not
  reported; `numberingNotFound` does not check a style's `numPr`.
- Verification: four D2 fixtures validated by the Open XML SDK and compared
  with LibreOffice's text export and re-save, the owner's `builtins.docx`,
  edited owner files validated in CI, and a fuzz test aimed at typed
  attributes. The owner's Word check is in `docs/word-checks.md`; the rules,
  each with its test, are in `docs/docx-model.md`.

#### Phase 4, DOCX, D3 (tables)

- `DocxTable`, `DocxTableRow` and `DocxTableCell` type a `w:tbl` in the body or
  in a cell, so tables nest. `DocxTable.gridColumnsPt` is the grid in points
  and `DocxTableCell.text` the text of a cell; what lies between the typed
  `w:tr` and `w:tc` is kept as written.
- Typed properties, each a nullable get and set: `DocxTable.properties`
  (`style`, `width`, `layout`, `alignment`, `indentationPt`, `borders`,
  `cellMargins`, `look`), `DocxTableRow.properties` (`height`, `cantSplit`,
  `repeatAsHeader`, and `isHeader` on the row) and `DocxTableCell.properties`
  (`width`, `gridSpan`, `verticalMerge`, `verticalAlignment`, `shading`,
  `borders`, `textDirection`), with the values `DocxTableWidth`,
  `DocxTableBorders`, `DocxCellBorders`, `DocxTableMargins`, `DocxTableLook`,
  `DocxRowHeight` and their enumerations.
- Building: `DocxBody.addTable` writes what Word's Insert Table writes (the
  style `Table Grid`, an automatic width, the look `04A0`, equal column
  widths); `DocxTable.addRow` adds a row of text, `DocxTableCell.addTable`
  nests a table, and `DocxTable.new`, `DocxTableRow.new` and
  `DocxTableCell.new` build parts to insert later. Editing: rows, cells and the
  blocks of a cell, and `DocxTable.mergeCells`, which merges across and down as
  Word does. Each edit is atomic.
- Kept as written, never typed: floating tables, table cell spacing, a table's
  own shading, captions, `w:cnfStyle`, `w:hMerge` and the revision children.
- Verification: five D3 fixtures, a table that ends a body
  (`tool/write_table_last.dart`, for Word alone), edited owner files with a
  table, and a fuzz corpus entry with every element of the table values. The
  rules and the known gaps are in `docs/docx-model.md`; the owner's Word check
  is in `docs/word-checks.md`.

#### Phase 4, DOCX, D4 (sections, headers, footers and fields)

- `DocxDocument.sections` lists each `DocxSection`: its `pageSize`, `margins`,
  `columns`, `start`, `titlePage`, `verticalAlignment`, `pageNumbering` and
  `lineNumbering`, each a nullable get and set, and `textWidthPt`.
  `DocxBody.addSection` ends the last section and starts a new one, as Word's
  Insert Break does; the final `w:sectPr`, opaque in D1, is typed.
- Headers and footers: a section's `header`, `firstHeader`, `evenHeader`,
  `footer`, `firstFooter` and `evenFooter` give a `DocxHeaderFooter`, its own
  story or the nearest previous section's (`isInherited`); it is a `DocxStory`
  like the body, so tables and lists go in it. `ownHeader`, `ownFooter`,
  `removeHeader` and `removeFooter` unlink and link a section, and
  `DocxDocument.evenAndOddHeaders` is the one typed child of `settings.xml`.
  Story parts, their relationships and content types are created at save.
- `DocxField` types a complex field of one paragraph (`instruction`, `name`,
  `result`, `resultText`, `properties`), with `.page()`, `.numPages()`,
  `.sectionPages()`, `.date()` and `.time()` and `DocxParagraph.addField`;
  `DocxFieldMark` and `DocxFieldInstruction` are the run content around it.
  The model does not evaluate a field: its text is the cached result.
- No new warning code and no new read limit.
- Verification: three D4 fixtures (`d4_sections`, `d4_headers`, `d4_fields`),
  a document whose last block carries a section break (for Word alone), the
  stories in the round trip and in LibreOffice's re-save text, edited owner
  files with a footer and a landscape section, and a fuzz corpus entry of
  every section child and six stories. The rules and the known gaps are in
  `docs/docx-model.md`; the owner's Word check is in `docs/word-checks.md`.

#### Phase 4, DOCX, D5 (pictures, hyperlinks, bookmarks and properties)

- `DocxDocument.properties`: the core, extended and custom document
  properties as `OfficeProperties`, the type `XlsxWorkbook.properties` gives
  too, with `revision` and `application` added. Found by their package
  relationships, loaded on first use; a part nothing changed is saved byte
  for byte, a set re-encodes only what it changes, and a new document gets
  `docProps` only once a property is set.
- `DocxPicture`: an inline picture, typed run content with its size, name,
  description and image; `DocxParagraph.addPicture` adds a PNG or JPEG in the
  body, a cell, a header or a footer, at its pixel size or a size given, with
  media shared by equal bytes. Floating pictures and charts stay opaque.
- `DocxHyperlink`: an inline holding inlines, with `url`, `anchor` and
  `tooltip`; `DocxParagraph.addHyperlink` adds an external or internal link
  in the `Hyperlink` style.
- `DocxBookmarkStart` and `DocxBookmarkEnd`, with `addBookmarkStart`,
  `addBookmarkEnd` and `repairBookmarkName`.
- Media parts, relationships, drawing ids and bookmark ids are allocated at
  each save and never stored in the model, so two saves agree and an undo
  leaves nothing behind.
- Two warnings: `propertyValueInvalid` and `bookmarkNameRepaired`, in
  English, German and Turkish.
- Verification: three D5 fixtures, the tools reading pictures, links,
  bookmarks and properties and encoding the properties parts, edited owner
  files with a picture, two links, a bookmark and a title, and a fuzz corpus
  entry of broken pictures, links and properties. The rules, each with its
  test, and the known gaps are in `docs/docx-model.md`; the owner's Word check
  is in `docs/word-checks.md`.

#### Phase 4, DOCX, D6 (the list export; the names are fixed)

- `DocxListExport` and `DocxListColumn`: the Word counterpart of
  `XlsxListExport`. `writeTo(document, rows, {totals})` writes a list into the
  last section of a document, `toDocx(rows, {totals, properties})` returns a
  document of its own. Every page has a header (a logo at the left, the
  report's name centred in bold, the date at the right) and a footer with the
  page number and the number of pages (`Page 2 of 3`, or the caller's text);
  an optional caption stands above the table. The table is `Table Grid`, with a
  header row that is bold, shaded, repeated on every page and never split, the
  data rows and a totals row; a column with a number format is aligned to the
  end. The page is A4 portrait with Word's blank-document margins unless the
  caller gives others. In a document that is opened, the last section's even
  header and footer are written too when the document has odd and even
  headers, and a section of several text columns is set to one.
- Values show as Excel shows them: a `num`, `FormatDecimal` (so an
  `XlsxDecimal`), `DateTime`, `Duration` or `bool` goes through jet_core's
  `NumberFormatter` with the column's number format code and the export's
  locale. The totals are the caller's values (Word has no formulas), and the
  date is fixed text, not a `DATE` field. A bad column, header, width, number
  or date format code, logo height, header shading, totals value, row that is
  too long or value that cannot be shown throws `ArgumentError` naming the
  field, and always before the document changes: every row is turned into its
  cell texts first, so a bad row leaves the document as it was. The one error
  that can come after the document changed is the `DocxReadException` of a
  header or footer part of an opened file that cannot be read. No new warning
  code.
- `OfficeProperties.copyWith` replaces the given fields and keeps the others
  (settles D5's gap; `tool/edit_docx.dart` and `tool/edit_model.dart` use it).
- Renamed, with no aliases (none had been released): `DocxTable.insertRowAt` is
  now `insertRow`, `DocxTableRow.insertCellAt` is now `insertCell`, and
  `DocxCellAlignment` is now `DocxCellVerticalAlignment`. The dartdoc review of
  the whole DOCX surface found no other change; `DocxVerticalAlign`, the short
  `DocxTextDirection` values and `DocxAlignment` keep their names, with the
  reasons in `docs/docx-model.md`. Update uses. The names are fixed as of D6.
- Verification: two D6 fixtures (`d6_list`, a Turkish list of 120 rows with a
  logo, a date, a totals row and `Sayfa 1 / 3`; `d6_list_landscape`, twelve
  columns on landscape A4), a benchmark that opens, changes and saves a Word
  document of about 40,000 paragraphs (figures in `docs/benchmark.md`), and a
  fuzz run of 900 cases a seed. The rules and the known gaps are in
  `docs/docx-model.md`; the owner's Word check is in `docs/word-checks.md`,
  which also holds the German and Turkish check of the DOCX warning messages.

#### Phase 4, DOCX template fill, T1 to T3

- `DocxTemplate` fills a Word template with data (decisions 0024, 0025 and
  0026): open the template once, list its tags (`tags`, `tagsOf`), and
  `fill(data, {options})` it into a new document as often as needed, or
  `fillDocument` a held `DocxDocument` in place as one edit, one undo.
  `DocxTemplateOptions` gives the locale, `removeMissing` and the limits of
  one fill (`maxCopies`, `maxSectionDepth`, `maxTags`); `DocxTemplateTag` and
  `DocxTemplateTagKind` describe each tag listed.
- Values (T1): `{{path}}` and `{{path:format}}` tags in the body, its tables,
  headers and footers, split over runs as Word splits them, take a `String`,
  `num`, `FormatDecimal`, `bool`, `DateTime` or `Duration`, shown through
  jet_core's `NumberFormatter` with the tag's Excel format code, as Excel for
  Mac shows them; the text keeps the formatting of the run holding `{{`.
  Word's `MERGEFIELD`s, complex or `w:fldSimple`, are filled from the same
  data, with `\b`, `\f`, `\*` and `\@` honoured.
- Sections (T2): `{{#name}}` … `{{/name}}` repeats a table row, a run of
  blocks or inline content once per item of a list, shows or removes content
  by a condition (`{{^name}}` for the opposite), or makes a map the scope of
  the names inside, nested up to `maxSectionDepth`; `{{.}}` is the current
  item. Copies get fresh drawing, revision and content control ids.
- Pictures (T3): a picture whose alternative text (or name) is one
  `{{path}}` tag is a placeholder, inline or floating, and shows the data's
  image in its box (`DocxTemplatePicture`, `DocxTemplatePictureFit.keepRatio`
  or `stretch`; a bare `OfficeImage` too), keeping its place, crop, border
  and effects; a picture given to a text tag becomes an inline picture. A
  fill that places a picture adds its media part and relationship; the
  template's own image stays.
- What cannot be filled stays as written and warns: 14 `template` warning
  codes, with messages in `en`, `de` and `tr`. Data with a value of another
  kind, a list or map that contains itself, or a limit below 1 throws
  `ArgumentError` before anything changes; data nested however deep is
  checked without a stack overflow.
- A tag in a content control, or a `w:customXml`, around a table's row or cell
  is listed by `DocxTemplate.tags` and warned by the fill, in a header, a
  footer and a nested table too; before, neither mentioned it. It is still not
  filled.
- Verification: the `t1_*`, `t2_*` and `t3_*` fixtures (an invoice, a
  contract, every kind of picture placeholder, floating placeholders, a
  removed comment), `tool/fill_docx.dart` in CI on the fixtures and the
  owner's templates, a fuzz run of the fill, and a benchmark of the fill
  (`docs/benchmark.md`). The rules, each with its test, are in
  `docs/docx-model.md`; the owner's Word checks are in `docs/word-checks.md`
  (T1, T2 and T3 recorded). The template fill's names are fixed as of
  T3.
- Renamed at the T3 API review, with no aliases (none had been released):
  `DocxWarningCode.templatePlaceholderInRevision` is now
  `templateTagInRevision`, `templatePlaceholderInContentControl` is now
  `templateTagInContentControl` and `templatePlaceholderNotTyped` is now
  `templateTagNotTyped`, since "placeholder" now means a picture
  placeholder. The design spec still uses the old names.

#### Phase 4, DOCX charts, C3

- Charts in Word documents (decision 0028): a chart in the body, a cell, a
  header or a footer reads as a `DocxChartDrawing` with its size, name, alt
  text, whether it floats, the `Chart` it shows (`view`, in the document
  theme's colours) and, when writing it again loses nothing, a typed
  `DocxChart`. `DocxParagraphCharts.addChart` adds an inline chart with an
  embedded workbook built by `XlsxWorkbook`, which Word's Edit Data opens;
  `DocxRunCharts.replaceChartAt`, `resizeChartAt` and `removeChartAt` edit
  one as one recorded edit, rewriting its embedded data in place when it
  can. `DocxReadLimits.maxChartPartBytes` caps a chart part; two warning
  codes, `chartInvalid` and `chartDataReplaced`. The template fill leaves
  charts alone, and a repeated block gives each copy a chart part and
  workbook of its own.
- Word's chart parts, settled against the owner's `chart_reference.docx`: a
  chart the model adds to a document writes no `c:printSettings`, as Word
  does (an XLSX chart still writes Excel's), and its embedded workbook's
  table has no filter and no style, as Word's.
- Verification: the `c3_*` fixtures, charts in `tool/round_trip_docx.dart`,
  `tool/edit_docx.dart` and `tool/fill_docx.dart` in CI, chart cases in the
  DOCX, chart and template fuzz runs, and `tool/write_c3_check.dart` for the
  owner's Word check (`docs/word-checks.md`, "C3", recorded 2026-12-14).

#### Phase 4, DOCX content controls, D7 (verification)

- The `d7_*` fixtures, content controls in `tool/round_trip_docx.dart`,
  `tool/edit_docx.dart` and `tool/fill_docx.dart` in CI and in the DOCX and
  template fuzz runs, a fuzz of random nested templates
  (`tool/fuzz_docx.dart --grammar`), and `tool/write_d7_check.dart` for the
  owner's Word check (`docs/word-checks.md`, "D7", recorded 2026-12-16).

#### Phase 4, DOCX content controls, D7 (editing and creating)

- A `DocxContentControl` is given a value with `setText`, `isChecked`,
  `selectItem` and `setDate`. Each is one edit, ends the placeholder state and
  removes a data binding, with a `contentControlBindingRemoved` warning at each
  save. A date is shown by the control's own format, with Turkish, German or
  English names.
- `title`, `tag` and `lock` can be set, and a `DocxBlockContentControl` has
  `addParagraph`, `addTable`, `insertBlock`, `removeBlockAt` and
  `replaceBlockAt`.
- `DocxParagraph.addContentControl` adds a `DocxNewContentControl`: plain text,
  rich text, a check box, a drop-down list, a combo box or a date.
  `addContentControl` of a body, a header, a footer or a cell adds a rich text
  control among its blocks.

#### Phase 4, DOCX content controls, D7 (reading)

- Content controls (`w:sdt`, decision 0030) read typed: `DocxContentControl`,
  in its forms `DocxInlineContentControl` and `DocxBlockContentControl`, with
  `type`, `title`, `tag`, `id`, `lock`, `isShowingPlaceholder`, `isBound`,
  `text`, `items`, `isChecked` and `date`; `contentControls` of a body, a
  header or a footer lists every one. What they hold is typed and edited as it
  is elsewhere. What the model does not type in one is kept as written, and
  copies get ids of their own. One around a table row or a cell stays opaque.
- The template fill works inside typed content controls: value tags, merge
  fields and picture placeholders are filled and the control stays, sections
  repeat and go inside and around them, and copies get ids of their own. A
  filled prompt is no longer marked as one, and a bound control that was filled
  loses its binding, with a `contentControlBindingRemoved` warning. A tag across
  an inline control's edge, or in a control around a row or a cell, stays and
  warns.
- A content control whose `w:tag` is a value tag, such as `{{firma.unvan}}`, is
  a template placeholder: a text, combo box or date control takes the value's
  text, a drop-down the item it names, a date control a `DateTime` as its date,
  a check box is checked or not, and a picture control takes an image. The
  filled control keeps the bare name as its tag. `DocxTemplate.tags` lists it.
- Two warning codes: `contentControlBindingRemoved`, which the setters and the
  template fill report, and `templateValueNotInList`, for a value a drop-down
  does not list.

#### Phase 4, DOCX table of contents, D8 (verification)

- The `d8_*` fixtures, tables of contents in `tool/round_trip_docx.dart`,
  `tool/edit_docx.dart` and `tool/fill_docx.dart` in CI and in the DOCX and
  template fuzz runs, random documents around a table
  (`tool/fuzz_docx.dart --contents`), and `tool/write_d8_check.dart` for the
  owner's Word check (`docs/word-checks.md`, "D8", recorded 2026-12-17).

#### Phase 4, DOCX table of contents, D8 (the template fill)

- A `DocxTemplate` fill makes the entries of a table of contents anew when it
  changed the headings the table lists, and has Word ask to update the page
  numbers. `DocxTemplateOptions.contentsUpdate` (`DocxContentsUpdate`) chooses
  only the entries, or neither. The entries count against `maxCopies`, and a
  table that cannot be updated warns `templateContentsNotUpdated`.

#### Phase 4, DOCX table of contents, D8 (creating and updating)

- `DocxBody.insertTableOfContents` adds a table of contents of the document's
  headings, with an optional title, inside the content control Word's gallery
  uses (decision 0033).
- `DocxTableOfContents.updateEntries` makes the entries of a table anew from the
  headings. No page number is written: Word fills them in when it updates the
  fields, which `DocxDocument.updateFieldsOnOpen` makes it ask for.

#### Phase 4, DOCX table of contents, D8 (reading)

- `DocxBody.tablesOfContents` lists the body's `TOC` fields as
  `DocxTableOfContents` (`instruction`, `entries`, `canUpdate`), each entry a
  `DocxContentsEntry` (`text`, `level`, `anchor`, `pageText`). It is a view:
  the paragraphs stay as they are (decision 0032).
- `DocxDocument.updateFieldsOnOpen` (`w:updateFields`) makes Word ask whether
  to update the fields when it opens the file.
- `DocxBuiltInStyle.toc1` to `toc9` and `tocHeading`.

#### J5, a pie's label threshold in files

- A pie's or doughnut's `ChartDataLabels.minShare` is written to XLSX and
  DOCX chart parts (decision 0029, point 4): each slice the screen leaves
  without a label (a share under `minShare`, a missing value or a zero) gets
  a deleted `c:dLbl` in Excel's own form (`chart_reference_j5.xlsx`), with a
  `c16:uniqueId` shared with its `c:dPt` when the series has an id. Reading
  takes the smallest labelled share as `minShare` when every deleted label is
  below it (1 when every label is deleted); any other pattern of deleted
  labels reads as a view only. A label hidden on screen only because it
  collides is not deleted.
- Verification: the `j5_charts` fixture (a pie and a donut with a threshold
  and a column chart in an app theme with rounded ends, square in the file),
  the owner's J5 part in the chart fuzz corpus, and a test that the deletes
  equal the slices the layout draws without a label.

#### J5, the owner's check and the migration guide

- `tool/write_j5_check.dart` writes the files of the owner's J5 Excel check
  E4: the `j5_charts` workbook, the same charts in a Word document, and the
  owner's `chart_reference_j5.xlsx` saved unchanged and edited (its pie
  replaced at `minShare` 0.2, a chart added). `docs/excel-checks.md` gains
  the "J5" section the owner fills.
- `test/docs/migrating_export_doc_test.dart` mirrors the export code of
  `packages/jet_charts_flutter/docs/migrating.md` and writes it to XLSX and
  DOCX.

#### Manual page breaks in the workbook model

- `XlsxSheet.rowBreaks` and `XlsxSheet.columnBreaks` read and set the manual
  page breaks of a sheet, as the 0-based rows and columns that start a page
  (`sheet.rowBreaks = [10]` starts one above row 11). Automatic breaks and what
  else a file says of a break are kept, and the breaks shift with inserted and
  deleted rows and columns. More than Excel's 1,026 in one direction
  (`XlsxLimits.maxPageBreaks`) throws `XlsxLimitError`. Excel for Mac applies row
  breaks on a sheet fitted to one page wide with a free height, though
  Microsoft documents that Fit to ignores manual breaks
  (`docs/excel-checks.md`, "Manual page breaks").

### Changed

- **Breaking for an app's pubspec:** this package names `jet_core` and
  `jet_charts_core` by version, so an app no longer lists them by git alone:
  by version from pub.dev, or, while a commit needs an unreleased core, by git
  with both overridden (decision 0031;
  `packages/jet_charts_flutter/docs/migrating.md`, "Depending on it").
- XLSX model: a page break whose row or column becomes the sheet's first by a
  deletion goes; before, it stayed in the file with the id 0. A break without
  a `max` no longer goes with the sheet's first row or column, and an `id` of 0
  or past the sheet no longer shifts into a real break.
- DOCX: a `/` in a `MERGEFIELD`'s `\@` date picture is filled as a slash in
  every language, as Word shows it; before, Turkish and German showed a dot. A
  `{{name:format}}` tag holds an Excel format code and is filled as before.
- DOCX: a merge field that shows nothing (an empty result, or none) right
  before an inline section's closing tag is in the section, filled from each
  item and gone with a removed section; before, it counted as after the tag, and
  the fill of a complex field there threw a `StateError`. `DocxTemplate.tags`
  lists such a field before the tag that follows it.
- DOCX: a repeated inline section whose closing tag is in several runs, as Word
  splits one, is filled from its own item in every copy; before, the marks
  Word leaves between those runs shifted the copies, so tags stayed unfilled or
  an item was lost, with no warning.
- DOCX (D7): a template tag inside a typed content control is filled; before,
  it stayed and warned `templateTagInContentControl`. A typed control whose own
  `w:tag` holds `{{` is a placeholder, or is warned; before, its tag was not
  read.
- DOCX (D7): a section that is removed with every ordinary row of a table keeps
  the table when a row of it is in a content control or a `w:customXml`; before,
  that row went too.
- DOCX: sections that together remove every row of a table inside a shown
  section over those rows remove the table; before, its last row stayed with
  its tags as written and no warning.
- XLSX and DOCX charts: the shown data labels of a line series, in a line
  chart or a combination, are written with their position, above the point
  (`c:dLblPos t`), where the app draws them; without one Excel draws them
  right of it. A chart read from a file keeps its own position, or none, and one
  without still reads typed. `replaceChartAt` keeps the labels of such a chart
  without a position while lines still show them, and else writes it.
- DOCX (D7): `DocxBlock` has a new subtype, `DocxBlockContentControl`, and
  `DocxInline` one, `DocxInlineContentControl`; a content control that read as
  `DocxOpaqueBlock` or `DocxOpaqueInline` before reads as one now, so an
  exhaustive `switch` over either needs a case for it.
- DOCX (D7): `DocxTableCell.text` includes the text of a block content control
  in the cell, which it left out before.
- DOCX (C3): `DocxRunContent` has a new subtype, `DocxChartDrawing`; a chart
  that read as `DocxOpaqueRunContent` before reads as one now, so an
  exhaustive `switch` over `DocxRunContent` needs a case for it.
- Workbook model (W6): `XlsxSheet.removePicture` is now `removePictureAt`,
  `XlsxSheet.movePicture` is now `movePictureAt`,
  `XlsxFormulaTokenKind.open` and `close` are now `parenOpen` and
  `parenClose`, and `XlsxChange`'s constructor is private, with no aliases
  (none had been released). The workbook model's names are fixed as of W6.
- Renamed the format-neutral public types, with no aliases: `XlsxLocale` is
  now `OfficeLocale`, `XlsxImage` is now `OfficeImage`, `XlsxImageFormat`
  is now `OfficeImageFormat` and `XlsxProperties` is now `OfficeProperties`
  (D5). Update imports and uses. One behaviour changed with it: setting the
  properties of an XLSX workbook to a value whose `revision` or `application`
  is null now removes `cp:revision` and `Application`, which were kept, untyped,
  before.
- DOCX (D6): `DocxTable.insertRowAt` is now `insertRow`,
  `DocxTableRow.insertCellAt` is now `insertCell` and `DocxCellAlignment` is
  now `DocxCellVerticalAlignment`, with no aliases; the DOCX names are fixed.
- The number format engine moved to the new package `jet_core` (decision
  0012), with neutral names and no aliases: `XlsxNumberFormatter` is now
  `NumberFormatter`, `XlsxFormatLocale` is `FormatLocale`,
  `XlsxFormattedValue` is `FormattedValue` (`color` is a `FormatColor?`,
  `warning` a `FormatWarning?`), `XlsxFormatPart` and its kin are
  `FormatPart`, `FormatText`, `FormatPadding` and `FormatFill`.
  `jet_office` re-exports them. `XlsxDecimal` and `XlsxErrorValue` extend
  `FormatDecimal` and `FormatErrorValue`, so values from the reader go to the
  formatter as they are. `formatCell` is an extension on `NumberFormatter`,
  and `FormatWarning.xlsxCode` and `FormatColor.xlsxColor` map the warning and
  the colour back to `XlsxWarningCode` and `XlsxColor`. What Excel shows is
  unchanged. `jet_core` is a package of this repository's workspace (`packages/jet_core`). (decision 0013)

## 0.1.0-dev.1 (unreleased)

Phase 1, the XLSX writer, and phase 2, the XLSX reader. Not published yet.

### Phase 2: the XLSX reader

#### R1, foundation

- `XlsxReader` reads an XLSX file from bytes: the sheet list
  (`XlsxReadSheet`, with its visibility) and the date system on opening,
  then each sheet's rows lazily, as `XlsxReadRow`s of `XlsxReadCell`s.
- Cell values: text (shared and inline), numbers as `XlsxDecimal` with the
  file's digits, booleans and formula text with its cached result.
- The file is untrusted input: ZIP entries are inflated within
  `XlsxReadLimits` (entry count and size, total size, compression ratio,
  shared strings, XML depth, text length, sheets) with CRC checks, and the
  XML parser refuses a `DOCTYPE` and anything but UTF-8.
- A file that cannot be read throws `XlsxReadException`, whose
  `XlsxReadFailure` says why (`notZip`, `corruptZip`, `encrypted`,
  `legacyXls`, `unsupportedFormat` for Strict OOXML and `.xlsb`,
  `missingWorkbook`, `malformedXml`, `limitExceeded`).
- A cell or sheet that cannot be read exactly is a warning in
  `XlsxReader.warnings`, with the writer's `XlsxWarning` type and messages
  in English, German and Turkish.
- Every phase 1 fixture reads back to what the writer stored.

#### R2, types

- Number formats and cell formats from the styles part: each cell carries
  `numberFormatId`, `numberFormat` and `isDate`.
- A number in a date format reads as a UTC `DateTime`, one in a time format
  as a `Duration`, in the 1900 and 1904 date systems; ISO dates (`t="d"`)
  and inline strings are read.
- Error values (`XlsxErrorValue`), shared, array and data-table formula
  groups (`XlsxFormulaGroup`) and merged ranges (`XlsxReader.merges`,
  `mergesAt`).
- `XlsxDecimal.toDouble()` and `XlsxDecimal.toIntOrNull()`.

#### R3, other producers and hostile files

- Packages shaped like those of LibreOffice, Google Sheets, the .NET Open
  XML SDK and an ERP export are read, and CI reads LibreOffice's re-save of
  every fixture against the expected values.
- A hostile-file test per limit and per kind of damage, and a seeded fuzz
  test that requires the reader to throw nothing but `XlsxReadException`.
- A harness for files saved by Excel and Google Sheets, with values the
  owner confirms; the files themselves are still pending.
- `XlsxReadException`'s constructor is no longer `const` (it was in R1):
  its `part` is shortened and cleaned for display.

#### R4, release

- A read benchmark of the 100,000-row workload and of the largest single
  sheet the default limits accept (`docs/benchmark.md`). Reading is slower
  than writing on the VM (2.7 s against 1.5 s on the machine measured).
- The public API review, the README's "Reading" section, the example's read
  back and this changelog.

#### Changed since the M5 merge

- `XlsxWarning` gains `detail`, the parameter of a code that has one (the
  number format id of `unresolvedNumberFormat`); warnings of one code on one
  sheet are kept apart by detail, up to ten details.
- `XlsxWarningCode` gains the reader's 18 codes, from `sheetPartMissing` to
  `mergeRangeInvalid`, each with a message in English, German and Turkish.
- A warning may name no cell: `sheetPartMissing` concerns a whole sheet and
  `mergeRangeInvalid` counts skipped ranges, not cells.
- `XlsxDecimal` gains `toDouble()` and `toIntOrNull()`.

### Phase 1: the XLSX writer

#### M1, foundation

- `XlsxWriter` (in memory) and `XlsxStreamWriter` (to a sink), with the same
  calls and the same bytes on one platform.
- Cell values: text, numbers, booleans, `DateTime`, `XlsxDate`,
  `XlsxDecimal`, empty cells and `XlsxFormula` with a cached value.
- Sheets with sanitized, unique names, tab order and the active sheet.
- Document properties.
- Warnings for data the writer repairs, in English, German and Turkish.

#### M2, styling and layout

- Fonts, pattern and gradient fills, borders, alignment, protection and
  number formats, merged in the order column, row, cell.
- Column widths, row heights, hidden rows and columns, outlines.
- Sheet views, freeze and split panes, tab colors, hidden sheets.
- Merged cells and the auto filter.

#### M3, sheet and workbook features

- Defined names, print areas and print titles.
- Hyperlinks to web, e-mail, sheet and location targets.
- Data validation and conditional formatting (including data bars and icon
  sets).
- Page setup, headers and footers.
- Sheet and workbook protection.
- More document properties: manager, content status and custom properties.

#### M4, objects

- Rich text cells, notes, PNG and JPEG pictures and tables with totals.

#### M5, release

- `XlsxListExport`: a caption, a frozen header repeated on every printed
  page, an auto filter or an Excel table, and a totals row, in one call.
  A Count total is shown as a plain number, whatever the column format.
- A benchmark of 100,000 rows on the VM and in Chrome (`docs/benchmark.md`).
- The README, an example and this changelog.
- Phase 1 writes XLSX only; phase 2 above adds the reader. Modifying files,
  and DOCX, are later phases.

#### Changed since the M4 merge

- Style errors: a bad fill, border or alignment in a style is now named
  `fill.<field>`, `border.<field>` or `alignment.<field>`. It was the bare
  field (`foreground`, `left`, `indent`). A bad font in a row or cell style
  is named `font.<field>` (`font.size`, `font.name`); on main it was the bare
  field (`size`, `name`). Column styles name
  `columns[i].style.font.<field>`, `columns[i].style.fill.foreground` and so
  on (was `columns[i].style.<field>`). The name now says which part failed.
- Conditional format style errors: `rules[i].style.<field>` is now
  `rules[i].style.<part>.<field>`. For example `rules[0].style.foreground`
  became `rules[0].style.fill.foreground`, `rules[2].style.size` became
  `rules[2].style.font.size` and `rules[0].style.left` became
  `rules[0].style.border.left`. `rules[i].style.numFmt`, `.alignment` and
  `.protection` are unchanged.
- A `DateTime` is cut to whole seconds, with no warning. Excel shows a serial
  rounded to the second, so 23:59:59.999 used to show as the next day. To keep
  milliseconds, write the serial as a `double` with an `ss.000` format.
- A finite `double` is written in its shortest form (5.0 as 5), the same on
  the VM and the web.
- A table without a header row is refused once its totals row is written, and
  huge picture offsets and sizes throw `ArgumentError`.
- A data bar without `negativeBorderColor` writes none, so Excel draws the
  negative border in the positive border color; the `XlsxDataBar` dartdoc
  says so.
