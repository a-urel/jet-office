# Working in jet-office

`jet_office` is a pure-Dart library that generates, reads and modifies XLSX and
DOCX files. It has no editors, no rendering and no PDF. It is ported from
`quds_office_engine` (MIT); see `docs/decisions/0001`, `0002`, `0003`,
`0004` (which supersedes part of `0003`), `0005` (which supersedes ruling
R10 in `docs/xlsx-writer.md`), `0006` (ZIP bytes may differ by platform),
`0007` (phase 2: a fast reader for import; files are untrusted input),
`0008` (a number format engine that shows values as Excel for Mac does) and
`0009` (phase 3: a workbook model that opens, generates, edits and saves
without loss; supersedes part of `0002`) and `0010` (phase 4: a DOCX document
model, on the same fidelity standard), `0011` (a new document's parts are
this library's own, with Word's values) and `0012` (the number format engine
lives in `jet_core`; supersedes `0001`'s one runtime dependency and `0008`'s
location and names) and `0013` (one repository: a pub workspace, with
`jet_core` under `packages/`) and `0014` (the chart phase: `jet_charts_core`
under `packages/`, and a DrawingML layer here) and `0015` (what the DrawingML
layer may import; supersedes that sentence of `0014`) and `0016`
(`jet_charts_flutter`, the Flutter backend, is a member of the workspace, so
resolving it needs Flutter's SDK) and `0017` (every Excel chart kind is
covered in the end, Monépro's first; supersedes the design's chart non-goals)
and `0018` (what phase 3 leaves opaque, formula evaluation and encryption are
covered in the end; macros and other formats stay out; supersedes part of
`0009`) and `0019` (equations are covered in the end; level, order and
editor undecided; supersedes 0010's "equations stay opaque") and `0020` (ink
from the Draw tab is covered in the end; level, order and drawing surface
undecided) and `0021` (shapes, text boxes and icons are covered in the end;
level and order undecided; supersedes 0010's "text boxes and floating
pictures stay opaque") and `0022` (what phase 4 leaves opaque, tracked
changes, comments, notes, content controls and a table of contents, is
covered in the end; template fill first; macros stay out; supersedes part of
`0010`) and `0023` (zooming and scrolling a chart on screen are covered in
the end; level, model and order undecided; files and PDF keep the whole
chart) and `0024` (DOCX template fill: `{{}}` tags and `MERGEFIELD`, filled in
place on the model, one document per record, milestones T1 to T3; settles what
`0010` left to its own record) and `0025` (T2: DOCX template sections, scopes
and the three fill limits, and the rules of `0024` a review found wrong;
supersedes six sentences of `0024`: a missing section name, which problems
throw, how tags and merge fields look names up, what a fill consumes, what
`comparePackages` proves and the limits; it also fixes the fill rules a spec
review found loose) and `0026` (T3: DOCX template pictures, a placeholder
found by its alt text or name and filled in its box, anchored placeholders
swapped too, and the template fill's public names fixed; supersedes parts of
`0024` and `0025`) and `0027` (where the built T3
departs from `0026`, the template warning codes fixed too, and the owner's
T3 Word check rulings on a kept crop and a comment left without range or
reference; supersedes parts of `0026`) and `0028` (C3: the DOCX chart
host; charts in documents read typed, added inline, replaced, resized and
removed, with an embedded workbook built by `XlsxWorkbook` in
`lib/src/office_charts/`; the template fill leaves charts alone; supersedes
parts of `0010` and `0014`) and `0029` (J5's jet side:
rounded bar ends on screen only, a pie's label threshold in files, font
loading, `JetChartDefaults`, a git dependency at one full commit sha for
every listed package with a tag as its label, and a migration guide; scatter
styles and a bar chart's secondary axis move to J6; the consumer's move is
its own scope; supersedes 0014's J5 sentence and its export-look sentence
for rounded ends, and 0017's "J4 and J5 keep their scope") and `0030`
(the order of the features of `0022`: content controls, table of contents,
notes, comments, tracked changes; and D7, DOCX content controls as typed
containers, six kinds created, a bound one unbound when written, filled by a
template inside and by a `w:tag` in braces, those around rows and cells
opaque; supersedes parts of `0010` and `0024` to `0027`) and `0031`
(`jet_core` and `jet_charts_core` are on pub.dev, since 2026-12-16 as `0.1.0`,
and every pubspec here names them by version; an app takes them from pub.dev and the
other two by git at one sha; a version number promises the layout and the
formatted text; only the owner publishes; supersedes parts of `0013` and
`0029`) and `0032` (D8: a table of contents read as a view of its `TOC` field,
created and its entries made anew from the headings, by a template fill too; the
library writes no page number, Word asks to fill them in) and `0033` (a created
table stands in the content control of Word's gallery; supersedes point 7 of
`0032`) before any design change.

Phase 3, the workbook model, is complete at W6 (proof and release readiness):
its names are fixed, so a rename of a public name of `XlsxWorkbook` is breaking
(`docs/xlsx-model.md`, "What W6 does").

`packages/jet_charts_core` is the pure-Dart chart core (decision 0014); it has
its own `AGENTS.md`; milestone J3 is done (the Flutter renderer, ids, hit
testing, tooltip and summary), and J4 is done (the kinds pie, donut,
sparkline, scatter, combination, the secondary axis, smooth lines), its Excel
checks E1 and E2 recorded and their values followed
(`packages/jet_charts_core/docs/excel-checks.md`, "J4 values"; E3, the
secondary axis and a numeric scatter, recorded there in the owner's C2
check), and this package depends on it from C1.
Milestone C1 (the DrawingML chart layer, `docs/drawingml-charts.md`) is done
(the owner's Excel check is in `docs/excel-checks.md`); every chart of the
owner's `chart_reference.xlsx` but one reads typed.
Milestone C2 (the XLSX chart host: `XlsxSheet.charts`, `addChart`,
`replaceChartAt`, `moveChartAt`, `removeChartAt`, `writeChartData`, and the
pie, donut, scatter, combination and secondary axis in the DrawingML layer;
`docs/xlsx-model.md`, "What C2 adds") is done: the owner's Excel check
(`tool/write_c2_check.dart`, `test/fixtures/owner/charts/TALIMATLAR_C2.md`) is
recorded in `docs/excel-checks.md`, "C2" (2026-11-14), with E3.
Milestone T1 (DOCX template fill, values: `DocxTemplate`, `{{}}` tags and
`MERGEFIELD`, decision 0024; `docs/docx-model.md`, "What T1 does") is done:
the owner's Word check (`tool/write_t1_check.dart`, `docs/word-checks.md`,
"T1") of its fixtures and of the owner's `template_invoice.docx` and
`template_letter.docx` filled is recorded completely (2026-12-09). Milestone T2 (sections: repeated rows and blocks,
conditions, scopes, nesting, decision 0025; `docs/docx-model.md`, "What T2
does") is built: the owner's Word check of its fixtures
(`tool/write_t2_check.dart`) and of the owner's `template_invoice.docx` filled
is recorded completely in `docs/word-checks.md`, "T2" (2026-11-18).
Milestone T3 (pictures: placeholders by alt text, inline and anchored, and
picture values in text tags; the invoice and contract proof set, the template
benchmark and the template fill's names fixed, decision 0026;
`docs/docx-model.md`, "What T3 does") is built: the owner's Word check
(`tool/write_t3_check.dart`, `docs/word-checks.md`, "T3") is recorded
completely (2026-12-09); the Turkish check of its changed warning messages
is recorded (2026-12-10), and their German reader is not named yet.
Milestone C3 (the DOCX chart host: `DocxChartDrawing`, `DocxChart`,
`addChart`, `replaceChartAt`, `resizeChartAt`, `removeChartAt`, the embedded
workbook built in `lib/src/office_charts/`, decision 0028;
`docs/docx-model.md`, "What C3 does") is done, its Word values settled
against the owner's `chart_reference.docx`: its Word check
(`tool/write_c3_check.dart`, `docs/word-checks.md`, "C3") is recorded
completely (2026-12-14).
Milestone D7 (DOCX content controls: `DocxContentControl`, typed in a
paragraph and among blocks, edited, six kinds created, and filled by a
template inside and by a `w:tag` in braces, decision 0030;
`docs/docx-model.md`, "What D7 does") is done: the owner's Word check
(`tool/write_d7_check.dart`, `docs/word-checks.md`, "D7") is recorded
completely (2026-12-16).
Milestone D8 (DOCX tables of contents: `DocxBody.tablesOfContents`,
`DocxTableOfContents` with `updateEntries`, `insertTableOfContents`,
`DocxDocument.updateFieldsOnOpen`, and a template fill that makes a table's
entries anew when it changed its headings, `DocxContentsUpdate`; decisions
0032 and 0033; `docs/docx-model.md`, "What D8 does") is done: the owner's
Word check (`tool/write_d8_check.dart`, `docs/word-checks.md`, "D8") is recorded
completely (2026-12-17); the native check of the German and Turkish message of
`templateContentsNotUpdated` is open. Word asks twice at every open until the
document is changed and saved; ways around it are in "What D8 does" and the
public issue a-urel/jet-office#13.
Milestone J5 (decision 0029: rounded bar ends on screen only, a pie's
`minShare` written as deleted labels and read back as the smallest labelled
share, font loading, `JetChartDefaults`, a git dependency at one full commit
sha, a migration guide) is built; its Excel check E4
(`tool/write_j5_check.dart`, the steps in
`packages/jet_charts_flutter/example/TALIMATLAR_J5.md`, the results in
`docs/excel-checks.md`, "J5", and the core's `docs/excel-checks.md`, "J5
values") is recorded (2026-12-15). An app takes `jet_core` and
`jet_charts_core` from pub.dev by version and `jet_charts_flutter` and
`jet_office` by git at one full 40-character sha, each with its own `path:`;
at a commit that needs an unreleased core, all four by git with both cores
overridden to that sha (decision 0031, point 3). `tool/consume_check.sh <sha>`
proves the overridden form in a throwaway app, before a push too, and
`tool/consume_check.sh --published <sha>` the newest released one
(`--pubspec <overrides|hosted|git> <sha>` prints a pubspec;
`test/tool/consume_check_script_test.dart` tests it).
Publishing the cores is the owner's alone: `docs/publishing.md` is the release
checklist. `tool/released_packages.txt` holds the digest of each core's
`lib/` at its version, and `test/architecture/published_packages_test.dart`
fails when `lib/` changes without a new version (decision 0031, point 6): after
a release the first change gives the core its next `-dev.1` version and every
dependent that constraint, in the same commit. Each core's
`published_files_test.dart` guards what its archive holds.
`packages/jet_charts_flutter` is its Flutter backend (decision 0016), with its
own `AGENTS.md`; milestones J3 and J4 are done, J5 is built. This
package never depends on it. `packages/jet_charts_flutter/docs/app-themes.md`
is the guide for an app's themes and charts, and
`packages/jet_charts_flutter/docs/migrating.md` for an app that moves its
charts there from another library (its export code is mirrored by
`test/docs/migrating_export_doc_test.dart`).

Consumers: Monépro (list and dashboard export, spreadsheet import, document
templates) and later `jet_print` (report export to XLSX/DOCX). `jet_office`
knows nothing about either of them.

## The quality gate

Run from the repository root. A clean checkout must pass all of it:

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart test -p chrome
(cd packages/jet_core && dart test && dart test -p chrome)
(cd packages/jet_charts_core && dart test && dart test -p chrome)
(cd packages/jet_charts_flutter && flutter test && flutter test --platform chrome --exclude-tags golden)
(cd packages/jet_charts_flutter/example && flutter test)
```

`tool/gate.sh` runs these commands in order, every one even after a failure,
and exits 1 if any failed (`test/tool/gate_script_test.dart` keeps its list
equal to the block above). Before every `dart` of a command, the second `dart
test` of a package's leg too, it runs `flutter --version`. Flutter's
launcher deletes `bin/cache/flutter.version.json` from the SDK when its tool
stamp does not match, for instance when another process runs Flutter's `dart`
while git cannot read the SDK; until a `flutter` command writes the file back,
`dart test` fails with "Because jet_charts_gallery requires the Flutter SDK,
version solving failed." If you run the commands by hand and see that, run
`flutter --version` and run the command again.

The workspace has a Flutter package, so resolving it (`flutter pub get` or
Flutter's `dart pub get` at the root) needs Flutter's SDK, 3.50.0 in CI, and
`dart` must be Flutter's (decision 0016). `jet_charts_flutter`'s tests need
Flutter's engine and run with `flutter test`. Its golden image tests (tag
`golden`) run on macOS only: the local `flutter test` runs them, and CI and the
Chrome leg skip them.

CI's `sdk-floor` job runs the tests of `jet_core` and `jet_charts_core` on
Flutter 3.35.0 (Dart 3.9, the bound their pubspecs promise on pub.dev), with a
workspace of only those two: the chart gallery app needs a newer Dart, so the
gate itself cannot run there.

The Chrome leg runs every test that is not marked `@TestOn('vm')` in a
browser, which proves the library is web-safe at run time and not only by its
imports. It needs a local Chrome.

Never report work as done without running these and reading the output.

## Validation

CI's `validate` job runs after the quality gate and is required. Locally it is
optional. The Open XML SDK step runs whenever `dotnet` (8 or later) is
installed; the LibreOffice steps need LibreOffice as well. The fixtures come
from `allFixtures()` (`test/fixtures/fixtures.dart`), so a fixture added to a
milestone list is validated without further wiring:

```bash
dart run tool/write_fixtures.dart build/fixtures
dotnet run --project tool/ooxml_validate -- build/fixtures
LC_ALL=C.UTF-8 soffice --headless \
  --convert-to 'csv:Text - txt - csv (StarCalc):44,34,UTF8,1,,0,false,true,false,false,false,-1' \
  --outdir build/fixtures build/fixtures/*.xlsx
dart run tool/compare_csv.dart build/fixtures
mkdir -p build/resaved
LC_ALL=C.UTF-8 soffice --headless --convert-to 'xlsx:Calc MS Excel 2007 XML' \
  --outdir build/resaved build/fixtures/*.xlsx
dart run tool/compare_resaved.dart build/fixtures build/resaved
dart run tool/round_trip_model.dart build/fixtures build/model
dart run tool/round_trip_model.dart build/resaved build/model-resaved
dotnet run --project tool/ooxml_validate -- build/model
dotnet run --project tool/ooxml_validate -- --libreoffice-resave build/model-resaved
dart run tool/edit_model.dart build/fixtures build/model-edited
dotnet run --project tool/ooxml_validate -- build/model-edited
(ulimit -f 500000; LC_ALL=C.UTF-8 soffice --headless \
  --convert-to 'txt:Text (encoded):UTF8' \
  --outdir build/fixtures build/fixtures/*.docx)
dart run tool/compare_text.dart build/fixtures
mkdir -p build/resaved-docx
LC_ALL=C.UTF-8 soffice --headless --convert-to 'docx:MS Word 2007 XML' \
  --outdir build/resaved-docx build/fixtures/*.docx
dart run tool/compare_resaved_docx.dart build/fixtures build/resaved-docx
dart run tool/round_trip_docx.dart build/fixtures build/model-docx-fixtures
dart run tool/round_trip_docx.dart build/resaved-docx build/model-docx
dart run tool/round_trip_docx.dart test/fixtures/owner/docx build/model-docx-owner
dotnet run --project tool/ooxml_validate -- build/model-docx-fixtures
dotnet run --project tool/ooxml_validate -- --libreoffice-resave build/model-docx
dotnet run --project tool/ooxml_validate -- build/model-docx-owner
dart run tool/edit_docx.dart build/fixtures build/edited-docx-fixtures
dart run tool/edit_docx.dart build/resaved-docx build/edited-docx
dart run tool/edit_docx.dart test/fixtures/owner/docx build/edited-docx-owner
dotnet run --project tool/ooxml_validate -- build/edited-docx-fixtures
dotnet run --project tool/ooxml_validate -- --libreoffice-resave build/edited-docx
dotnet run --project tool/ooxml_validate -- build/edited-docx-owner
dart run tool/fill_docx.dart build/fixtures build/filled-docx-fixtures
dart run tool/fill_docx.dart test/fixtures/owner/docx build/filled-docx-owner
dotnet run --project tool/ooxml_validate -- build/filled-docx-fixtures
dotnet run --project tool/ooxml_validate -- build/filled-docx-owner
dart run packages/jet_charts_flutter/example/tool/write_excel_gallery.dart build/excel_gallery
dotnet run --project tool/ooxml_validate -- build/excel_gallery
```

- `tool/write_fixtures.dart` writes each fixture of `allFixtures()`
  (`test/fixtures/fixtures.dart`, which joins the milestone lists) as
  `<name>.xlsx` and its expected values as `<name>.expected.json`, the C1
  chart fixtures among them (`c1_kinds`, the sheet `Data` with the 12 column,
  bar, line and area charts in the three groupings, Office theme; `c1_options`,
  the sheet `O'Brien` with six charts of the options: title, the four legend
  positions and a hidden legend, axis titles, a fixed range, format codes, data
  labels, hidden axes, literal data, date categories, an automatic title and
  eight series in an app theme with fixed colours) and the C2 ones
  (`c2_kinds`, the sheet `Data` with a pie, a donut of two series, a numeric
  scatter, two column and line combinations, one with the line on the
  secondary axis, a column, area and line combination and a smooth line, each
  beside its data, Office theme; `c2_data`, the data on `O'Brien` written by
  `writeChartData` with dates and format codes and on `Pano` three charts
  bound to it, one in an app theme with fixed colours, one of literal data)
  and the J5 one (`j5_charts`, the sheet `Veri` in Turkish with a pie and a
  donut whose small slices' labels are deleted by `minShare`, and a column
  chart in an app theme with rounded ends, square in the file),
  every chart added by `XlsxWorkbook`'s `addChart` (the C1 parts as C1 wrote
  them), and each
  DOCX fixture of `docxFixtures()` (`test/fixtures/docx_fixtures.dart`) as
  `<name>.docx` and its expected text as `<name>.expected.txt`: the D1
  documents (`d1_*`), the D2 ones (`d2_*`), the D3 tables (`d3_basic`,
  `d3_header_row`, `d3_merges`, `d3_formatting`, `d3_nested`), the D4
  sections, headers and fields (`d4_sections`, four sections with a Letter one
  last; `d4_headers`; `d4_fields`) and the D5 pictures, links and properties
  (`d5_pictures`, a PNG in the body, a JPEG in a cell and the PNG as a header
  logo; `d5_links`, a bookmark, an external and an internal link and a footer
  link; `d5_properties`, every core property, the company and the
  application) and the D6 lists written by `DocxListExport` (`d6_list`, Turkish
  with a logo, a caption, a date, an amount and a share column, 120 rows over
  three A4 pages and a totals row; `d6_list_landscape`, English on landscape A4
  with 1.27 cm margins, twelve columns and 40 rows) and the T1 template fill's
  (`t1_values`, a Turkish template written by hand as Word for Mac splits its
  tags, with `{{firma.unvan}}` split over runs and its first brace bold, a date
  and an amount tag with formats, a coloured tag, a header and a footer tag, a
  table of three rows with a tag per cell and the missing `{{yok}}` left
  visible, filled by `DocxTemplate.fill` with `fillDocxData()` in Turkish;
  `t1_merge_fields`, complex `MERGEFIELD`s with `\b`, `\f`, `\*` and `\@`, a
  `w:fldSimple` and a field inside a sentence, filled the same way;
  `t1_template` and `t1_merge_fields_template`, those two templates unfilled,
  so LibreOffice and the SDK see the tags and fields as written, and
  `tool/fill_docx.dart` fills both kinds in CI) and the T2 template fill's
  (`t2_template`, an invoice template with a map section, paid and unpaid
  inline conditions, a repeated table row with a bookmark under a header row,
  a block list of notes with `{{.}}`, two discount blocks sharing a bookmark
  and a missing section; `t2_values` and `t2_empty`, it filled with
  `fillDocxData()` and `fillDocxEmptyData()`; `t2_nested_template`, groups
  repeating blocks that hold a tracked insertion, a comment, a picture, a
  content control and a table whose row repeats with an inline condition;
  `t2_nested`, it filled) and the T3 proof set's (`t3_invoice_template`, a
  Turkish invoice with a header logo placeholder (`descr="{{logo}}"`), a
  commented number, a customer map section, a line table repeating
  `kalemler` with three totals rows, paid and unpaid conditions, notes, bank
  details, a signature placeholder (`descr="{{imza}}"`) and a page number
  footer; `t3_contract_template`, a service contract with two party map
  sections, clauses repeating a `Heading2` heading and a paragraph, an
  optional confidentiality block with a tracked insertion and a bookmark, a
  payment table, a `MERGEFIELD` date and a signature table whose
  placeholders are named by `name`; `t3_removed_comment_template`, a
  section holding a whole comment; `t3_pictures_template`, every kind of
  picture placeholder and value: by `descr` and by `name`, a wide and a tall
  image in a square box, a stretch, a crop, an `svgBlip`, one in the header
  and in a cell, a repeated row of product pictures, two text tags of
  pictures, a text value, a missing `{{yok_resim}}` and one in a tracked
  insertion; `t3_anchored_template`, anchored placeholders: a floating
  header logo (`{{logo}}`, "In Front of Text") and a square-wrapped body
  picture (`{{genis}}`); and `t3_invoice`, `t3_contract`, `t3_pictures`,
  `t3_anchored` and `t3_removed_comment`, them filled with
  `fillDocxInvoiceData()`, `fillDocxContractData()`, `fillDocxData()`
  (twice) and `{'ek': false}`, their placeholders filled with the data's
  images, the anchored ones at their top-left) and the C3 charts'
  (`c3_charts`, Turkish, a column chart, a pie, a line chart in a table cell,
  a combination with a secondary axis and a scatter chart in the body and a
  bar chart in the header, each with its embedded workbook; `c3_options`, a
  line chart of eight series in an app theme with fixed colours;
  `c3_floating`, an anchored chart with square wrapping, replaced and
  resized; `c3_template`, a chart in a repeated block, and
  `c3_template_filled`, it filled with `fillDocxData()`, a chart part per
  copy) and the D7 content controls' (`d7_controls`, written by hand in Word's
  form, each of the seven kinds that have a value (text, rich text, check
  box, drop-down, combo box, date, picture) in a sentence, and controls
  around blocks, in another control, in a cell, around a cell and a row, in the header and bound to a
  custom XML part; `d7_built`, each kind the model makes, as made and edited,
  one among the body's blocks, in a cell and in the header; `d7_template`, a
  Turkish form whose controls are placeholders by their `w:tag`, one row
  repeating, with a `MERGEFIELD` date and a section removed in a control; and
  `d7_template_filled`, it filled with `fillDocxData()` in Turkish) and the D8
  tables of contents' (`d8_contents`, made by the library: six headings of three
  levels over two sections, a titled table of levels 1 to 3 on the first page
  and one of level 1 alone on the landscape page, Word asked to update;
  `d8_contents_word`, written by hand in Word's form, a table in a content
  control, a loose one of levels 1 and 2 and one with a `\t` switch that cannot
  be updated, all with page numbers; `d8_template`, a Turkish contract whose
  headings hold tags, repeat with `gruplar` and `kalemler` and go with
  `iskonto`; and `d8_template_filled`, it filled with `fillDocxData()` in
  Turkish). A fixture with a
  `DocxFixture.headerFooterText` (`d4_headers`, `d4_fields`, `d5_pictures`,
  `d5_links`, `d6_list`, `d6_list_landscape`, the four `t1_*`, `t2_template`,
  `t2_values`, `t2_empty`, the eight `t3_invoice*`, `t3_contract*`,
  `t3_pictures*`, `t3_anchored*`, `c3_charts`, the four `d7_*` and the four
  `d8_*`) also gets
  `<name>.stories.txt`,
  what its headers and footers show. No fixture ends in a table, because
  LibreOffice's text export of one never ends (see below), or in a section
  break, as the model adds no block after one.
  `--corrupt` adds a deliberately broken `m1_corrupt.xlsx`, `c1_corrupt.xlsx`,
  `c1_corrupt_labels.xlsx` and `d1_corrupt.docx`, to prove every check still
  fails on a bad file. The
  `validate` job's negative-control step writes `m1_corrupt.xlsx` to
  `build/corrupt` and requires every check to reject it, except the model round
  trip (`tool/round_trip_model.dart`), which passes on it: the model keeps the
  file's stray content faithfully, so the Open XML SDK must reject the model's
  output instead, and the round trip must reject a truncated copy. The same step
  moves `c1_corrupt.xlsx` (`c1_kinds` whose first chart's
  `c16r3:dataDisplayOptions16` holds two `dispNaAsBlank`) to
  `build/corrupt-chart` and requires `tool/ooxml_validate` to reject it, so the
  validator's ignore of that extension (below) stays narrow, and
  `c1_corrupt_labels.xlsx` (`c1_options` whose line chart's first leader line
  extension holds two `c15:showLeaderLines`) beside it, for the leader line
  ignore. A second step does
  the same for `d1_corrupt.docx` in `build/corrupt-docx` (a `w:r` directly under
  `w:body`, and "first" spelled "firzt"), with `tool/compare_text.dart`,
  `tool/compare_resaved_docx.dart` and `tool/round_trip_docx.dart` in place of
  their XLSX counterparts.
- `tool/write_fixtures.dart` imports test helpers that use `package:archive`.
  That is allowed: the archive rule covers `lib/` only.
- `tool/ooxml_validate` validates every `.xlsx` and `.docx` with the Open XML
  SDK against the Microsoft 365 schemas and fails on any error. An error there
  is a writer or model bug.
  `--libreoffice-resave` is for a directory that came from LibreOffice's
  re-save, or from the model's round trip or edit of one (`build/resaved-docx`,
  `build/model-docx`, `build/edited-docx`): LibreOffice writes a repeating
  header row as `<w:tblHeader w:val="true"/>`, which the SDK refuses (it takes
  only `on` and `off` there) and the model keeps as read. `w:cantSplit` has the
  same type, so the flag covers `w:val="true"` there too, though the
  LibreOffice checked writes it bare. The flag ignores that one error on those
  two elements, matched on the element and its exact value. For
  `build/model-resaved` it covers LibreOffice's chart style parts
  (`xl/charts/styleN.xml`), which LibreOffice writes beside every chart it
  re-saves and the model keeps as read: a `cs:dataPointMarkerLayout` with
  children and a `cs:fontRef` holding `cs:schemeClr` for `a:schemeClr`, the
  two errors matched on their ids, the part's content type and the element.
  The `d1_corrupt.docx` negative control must still fail with it.
  One error pair is ignored in every run, with or without the flag: the SDK
  3.5.1 refuses the `c:chart/c:extLst` extension
  `{56B9EC1D-385E-4148-901F-78D8002777C0}` (`c16r3:dataDisplayOptions16`) that
  Excel itself writes in every chart part (the owner's `chart_defaults.xlsx`
  fails the same way), so the tool ignores its `Sch_UndeclaredAttribute` and
  `Sch_InvalidElementContentExpectingComplex` only on the `c:ext` at
  `/c:chartSpace[1]/c:chart[1]/c:extLst[1]/c:ext[1]` of a chart part whose
  only attribute is `uri` with exactly that value, whose only child is one
  `c16r3:dataDisplayOptions16`, whose only child is one `c16r3:dispNaAsBlank`,
  whose only attribute is an unqualified `val` of `1`, `0`, `true` or `false`
  (Excel writes `1`). Anything else there (another attribute, a second or no
  `dispNaAsBlank`, another value) still counts; `c1_corrupt.xlsx` (below) is
  its negative control. One more error is ignored in every run: the SDK
  refuses the data label leader lines Excel writes in each series' shown
  labels (the owner's `chart_reference.xlsx`, charts 20 and 21, fails the same
  way), so the tool ignores `Sch_UnexpectedElementContentExpectingComplex`
  only on a `c:ext` at `.../c:ser[n]/c:dLbls[1]/c:extLst[1]/c:ext[1]` of a
  bar, line or area group whose only attribute is `uri`
  `{CE6537A1-D6FC-4f65-9D91-7224C49458BB}` and whose children are exactly one
  `c15:showLeaderLines` (only `val` of `1`, `0`, `true` or `false`) and one
  `c15:leaderLines` holding one `c:spPr`; `c1_corrupt_labels.xlsx` (two
  `showLeaderLines`) is its negative control. Every other error counts, in
  every run.
- LibreOffice's text export of a document whose body ends in a table never
  ends: it writes the file without bound. No fixture may end in a table (the
  fixture list says so), and the CI step and the command above cap the file
  size with `ulimit -f` so a runaway fails instead of filling the disk.
- `DocxFixture.libreOfficeTextSkip` (a reason; `d3_nested`, whose text
  LibreOffice writes differently by version) makes `tool/write_fixtures.dart`
  write `<name>.libreoffice-skip.txt`, and `tool/compare_text.dart` skip that
  document and print `<name>: skipped: <reason>`. Its re-save is still
  compared.
- `tool/compare_csv.dart` compares LibreOffice's CSV export of every sheet
  with the expected values on raw values. Its doc comment explains the filter
  options; `tool/src/csv_compare.dart` holds the comparison and its contract.
  On a Mac LibreOffice takes the system's locale, not `LC_ALL`, so on a Turkish
  system this check fails on `3,14159` and `DOĞRU`: use a profile of its own
  (`-env:UserInstallation=file:///<dir>`) whose `registrymodifications.xcu` sets
  `ooSetupSystemLocale` to `en-US`.
- `tool/compare_resaved.dart` reads LibreOffice's XLSX re-save of every
  fixture with `XlsxReader` and compares it with the expected values; any
  reader warning is a mismatch unless `resaveAllowedWarnings` in
  `tool/src/read_compare.dart` names it with a reason. If a LibreOffice
  instance is already running, add `-env:UserInstallation=file:///<dir>` to
  the `soffice` call.
- `tool/round_trip_model.dart` opens every `.xlsx` of a directory with
  `XlsxWorkbook`, loads all sheets, saves to the second directory and
  prints each `comparePackages` difference (with `ignoreBookkeeping`:
  the model recomputes `dimension` and `spans`) as `<file>: <line>`; it
  exits 1 on any difference or error, 2 on unusable arguments. CI runs it
  on the fixtures and on LibreOffice's re-save, then validates both
  outputs with the Open XML SDK. The model keeps what it does not
  understand, so the `--corrupt` workbook round-trips (exit 0) and the
  SDK rejects the output; a truncated copy is the round trip's own
  negative control.
- `tool/edit_model.dart` opens every `.xlsx` of a directory with
  `XlsxWorkbook`, sets a `DateTime`, an `XlsxDate`, a formula and a string
  in the row after the first sheet's last row, gives those cells a bold
  style with a red fill, sets column B's width, the new row's height, a
  merge of the two cells right of them, a frozen first row and a tab
  colour, defines the workbook name `Model_edit` (a number added when
  taken), links the new string cell, adds a list validation, a cell-value
  rule and a data bar on free cells of the new row, sets a landscape A4 page
  setup that fits one page wide, a footer, a manual page break above the new row
  and one left of column C (`rowBreaks`, `columnBreaks`), an auto filter over the new row
  (when no filter or table is in the way) and the workbook's title
  (`OfficeProperties`; no protection: it would lock the owner's review), sets a
  rich text cell, a note and a 4 by 2 pixel PNG picture on the next free columns
  of the new row, adds a table `Model_table` (a number added when taken) over
  the two rows below it, adds a sheet, then (W5) sets a probe text and a
  formula using it on a free row, (C2) writes a two-series, three-category
  block with `writeChartData` two rows below it and adds a labelled column
  and line combination over it (`addChart`), inserts two rows above the sheet's last row
  and a column at B and renames the sheet `Model edit` (a number added when
  taken), then (C2) gives the first sheet's first typed chart the title
  `Model chart` (`replaceChartAt`) and moves it one row down (`moveChartAt`),
  saves to the second directory, and checks the edits read back with
  `XlsxReader` and the model (the added chart typed, moved with its cells and
  bound to them on the renamed sheet); it also writes the
  generated workbooks of `tool/write_model_sample.dart`, `w1_generated.xlsx`,
  `w2_generated.xlsx`, `w3_generated.xlsx` (a `Report` sheet with a filter, a
  validation, the four conditional rule kinds, two links, print settings, header
  and footer, and a formula using a workbook name; a protected `Locked` sheet;
  workbook properties, `OfficeProperties`) and `w4_generated.xlsx` (an `Objects`
  sheet with rich text, a visible and a hidden note, a PNG and a JPEG as
  one-cell and two-cell pictures, a picture moved to a larger size, a table with
  totals and one without a style; a `Removed` sheet where a table and a picture
  were added and removed again) and `w5_generated.xlsx` (a `Data` sheet with
  two tables, a shared formula group, a chart, a validation, a rule, a note and
  a picture, and a `Summary` sheet of formulas, names, a 3D sum and a table
  sum, then two rows inserted, a column deleted, `Data` renamed `Veri 2026` and
  moved last and a table removed), there. It prints each
  problem as `<file>: <problem>` and exits 1 on any, 2 on unusable
  arguments. CI runs it on the fixtures and validates the output with the
  Open XML SDK, so the model's edited and generated files are validated,
  not only its unchanged round trips.
- `tool/write_w5_check.dart <out-dir>` writes the workbooks of the owner's W5
  Excel check (`build/w5`): `w5_generated.xlsx`, `w5_rows.xlsx` (each row and
  column edge as a formula beside the value and formula Excel should give),
  `w5_charts.xlsx` (`c1_kinds` with a row inserted in the data),
  `w5_rename.xlsx` (sheet names that need quotes, a moved tab, an undone
  edit), and the owner's `chart_reference.xlsx` and the `excel_objects`
  producer file with a row inserted and the sheet renamed. It is not part of
  the CI chain; `dotnet run --project tool/ooxml_validate -- build/w5`
  validates its output, and the owner's steps are in `docs/excel-checks.md`,
  "W5". Exit 2 on unusable arguments.
- `tool/write_w6_check.dart <out-dir>` writes the files of the owner's W6
  Excel check (`build/w6`): `w6_generated_100k.xlsx` and `w6_generated_1m.xlsx`
  (the benchmark's workload, generated with the model), `w6_shapes.xlsx` (two
  rectangles with `textlink`, shifted by edits and a sheet rename),
  `w6_wrapped.xlsx` (a text box in `mc:AlternateContent` moved by edits) and
  `final/` (`tool/edit_model.dart` run on the fixtures, with the
  `w1_generated.xlsx` to `w5_generated.xlsx` it writes, and `final/owner/`, the
  same run on the owner's workbooks; two owner workbooks of one name are an
  error). It is not part of the CI chain; `dotnet run --project
  tool/ooxml_validate -- build/w6`, `... -- build/w6/final` and
  `... -- build/w6/final/owner` validate its
  output, and the owner's steps are in `docs/excel-checks.md`, "W6". Exit 2 on
  unusable arguments, 1 on any error.
- `tool/write_c2_check.dart <out-dir>` writes the files of the owner's C2
  Excel check (`build/c2`): the chart fixtures `c2_kinds.xlsx`,
  `c2_data.xlsx`, `c1_kinds.xlsx` and `c1_options.xlsx`; `c2_dashboard.xlsx`
  (a `Veri` sheet of data written by `writeChartData` and a `Pano` sheet of
  eight charts bound to it, named after the gallery app's charts whose data
  they show, the line in an app theme with fixed colours); and `c2_edited/`,
  the owner's `chart_reference.xlsx` and `chart_reference_j4.xlsx` with chart
  1 replaced by a pie, chart 2 moved 10 rows down, chart 3 removed, two rows
  inserted at row 2, the sheet renamed `Veri 2026` and a chart added, and
  each `<name>_undone.xlsx`, the same edits undone, which must equal the
  owner's file but for `dimension` and `spans` (`comparePackages`; the tool
  fails otherwise). It is not part of the CI chain; `dotnet run --project
  tool/ooxml_validate -- build/c2` and `... -- build/c2/c2_edited` validate
  its output, and the owner's steps are in
  `test/fixtures/owner/charts/TALIMATLAR_C2.md`. Exit 2 on unusable
  arguments, 1 on any error. `test/tool/write_c2_check_test.dart` (VM) tests
  it.
- `tool/write_t1_check.dart <out-dir>` writes the files of the owner's T1
  Word check (`build/t1`): `t1_values.docx` and `t1_merge_fields.docx` (the
  templates filled), `t1_template.docx` and `t1_merge_fields_template.docx`
  (unfilled), and `owner/`, each `test/fixtures/owner/docx/template_*.docx`
  filled with `fillDocxData()` (`template_invoice.docx` now; with none it says
  so and exits 0). It is
  not part of the CI chain; `dotnet run --project tool/ooxml_validate --
  build/t1` validates its output, and the owner's steps are in
  `docs/word-checks.md`, "T1". Exit 2 on unusable arguments, 1 on any error.
  `test/tool/write_t1_check_test.dart` (VM) tests it.
- `tool/write_t2_check.dart <out-dir>` writes the files of the owner's T2
  Word check (`build/t2`): `t2_values.docx`, `t2_empty.docx`,
  `t2_template.docx`, `t2_nested.docx` and `t2_nested_template.docx` (the T2
  fixtures), `t2_lines_1.docx` and `t2_lines_40.docx` (the invoice template
  filled with `fillDocxLines(1, paid: true)` and `fillDocxLines(40, paid:
  false)`), and `owner/`: each `test/fixtures/owner/docx/template_invoice*.docx`
  filled with 1 line paid, 40 lines unpaid and `fillDocxEmptyData()` as
  `<name>_1.docx`, `<name>_40.docx` and `<name>_0.docx`, and each other
  `template_*.docx` filled with `fillDocxData()` (with none it says so and
  exits 0). It is not part of the CI chain; `dotnet run --project
  tool/ooxml_validate -- build/t2` validates its output, and the owner's steps
  are in `docs/word-checks.md`, "T2". Exit 2 on unusable arguments, 1 on any
  error. `test/tool/write_t2_check_test.dart` (VM) tests it.
- `tool/write_t3_check.dart <out-dir>` writes the files of the owner's T3
  Word check (`build/t3`): the ten `t3_*` fixtures, `t3_invoice_1.docx`,
  `t3_invoice_40.docx` and `t3_invoice_1000.docx` (the invoice template
  filled with `fillDocxInvoiceLines`), `t3_invoice_no_logo.docx` (`logo`
  `null`, the header placeholder kept), `t3_contract_no_secrecy.docx`
  (`gizlilik` `false`) and `owner/`, each
  `test/fixtures/owner/docx/template_*.docx` filled with `fillDocxData()`.
  The owner's `template_pictures.docx` (a floating header `{{logo}}`, an
  inline `{{logo}}`, an inline `{{imza}}` and `{{imza_metin}}`) is among
  them; without it the tool prints "no owner picture template", and with no
  `template_*.docx` it says so; it exits 0 either way.
  It is not part of the CI chain; `dotnet run --project tool/ooxml_validate
  -- build/t3` validates its output, and the owner's steps are in
  `docs/word-checks.md`, "T3". Exit 2 on unusable arguments, 1 on any
  error. `test/tool/write_t3_check_test.dart` (VM) tests it.
- `tool/write_c3_check.dart <out-dir>` writes the files of the owner's C3
  Word check (`build/c3`): the five `c3_*` fixtures, `c3_edit_data.docx`
  (`c3_charts` with its first chart's values changed in place),
  `reference/` (the owner's `chart_reference.docx` saved unchanged, and
  `chart_reference_edited.docx`: chart 1 replaced by a pie, chart 2 resized
  to 300 by 200 points, chart 3 removed and a chart added) and `owner/`
  (every other owner Word file with a column chart added at its end);
  without the reference file it says so and exits 0. It is not part of the
  CI chain; `dotnet run --project tool/ooxml_validate -- build/c3`, `...
  -- build/c3/reference` and `... -- build/c3/owner` validate its output,
  and the owner's steps are in `docs/word-checks.md`, "C3". Exit 2 on
  unusable arguments, 1 on any error. `test/tool/write_c3_check_test.dart`
  (VM) tests it.
- `tool/write_d7_check.dart <out-dir>` writes the files of the owner's D7
  Word check (`build/d7`): the four `d7_*` fixtures, `d7_symbol.docx` (a check
  box whose marks are Wingdings characters, no fixture: LibreOffice re-saves
  their codes in a form the Open XML SDK refuses) and `d7_symbol_edited.docx`
  (the model checked it), `reference/` (the owner's
  `content_controls_reference.docx` saved unchanged and, as
  `content_controls_reference_edited.docx`, with every control of its body but
  the picture set) and `owner/` (every other owner Word file with a check box
  and a text control added at its end); without the reference file it says so
  and exits 0. It is not part of the CI chain; `dotnet run --project
  tool/ooxml_validate -- build/d7`, `... -- build/d7/reference` and `... --
  build/d7/owner` validate its output, and the owner's steps are in
  `docs/word-checks.md`, "D7". Exit 2 on unusable arguments, 1 on any error.
  `test/tool/write_d7_check_test.dart` (VM) tests it.
- `tool/write_d8_check.dart <out-dir>` writes the files of the owner's D8
  Word check (`build/d8`): the four `d8_*` fixtures and, in `owner/`, the
  owner's `contents_reference.docx` and `long.docx`, each saved unchanged and,
  as `<name>_updated.docx`, with its first heading renamed, a heading added on
  a page of its own at the end, the table updated and Word asked for the page
  numbers; it names an owner file that is not there and exits 0. `--probe
  <out-dir>` writes the six files that showed how Word asks to update a table,
  `--start <out-dir>` the document the owner made the reference file from
  (`docs/word-checks.md`, "D8 probe", "D8 reference file"). It is not part of
  the CI chain; `dotnet run --project tool/ooxml_validate -- build/d8` and
  `... -- build/d8/owner` validate its output, and the owner's steps are in
  `docs/word-checks.md`, "D8". Exit 2 on unusable arguments, 1 on any error.
  `test/tool/write_d8_check_test.dart` (VM) tests it.
- `tool/write_j5_check.dart <out-dir>` writes the files of the owner's J5
  Excel check E4 (`build/j5`): `j5_charts.xlsx` (the fixture: a pie and a
  donut whose small slices' labels are deleted by `minShare`, and a column
  chart in an app theme with rounded ends, square in the file),
  `j5_charts.docx` (the same charts in a Word document, each under its
  title) and `reference/`: the owner's `chart_reference_j5.xlsx` saved
  unchanged, and `chart_reference_j5_edited.xlsx`, its pie replaced by one at
  `minShare` 0.2 and a column chart `Eklenen grafik` added; without the
  reference file it says so and exits 0. It is not part of the CI chain;
  `dotnet run --project tool/ooxml_validate -- build/j5` and `... --
  build/j5/reference` validate its output, and the owner's steps are in
  `packages/jet_charts_flutter/example/TALIMATLAR_J5.md`. Exit 2 on unusable
  arguments, 1 on any error. `test/tool/write_j5_check_test.dart` (VM) tests
  it.
- `tool/compare_text.dart` compares LibreOffice's text export of every DOCX
  fixture (`txt:Text (encoded):UTF8`) with its `<name>.expected.txt`, or its
  `<name>.libreoffice.txt` (`DocxFixture.libreOfficeText`: list labels such as
  `    • Bullet one` that the model's text lacks), by
  `textDifferences` in `tool/src/text_compare.dart`: a leading BOM and one
  trailing newline are ignored, everything else must be equal. It prints
  each difference as `<name>: <line>`, exits 1 on any, 2 on unusable input.
- `tool/compare_resaved_docx.dart` opens LibreOffice's DOCX re-save of every
  fixture with `DocxDocument` and compares the body's text with the expected
  text, by `docxResavedText` (`tool/src/text_compare.dart`): LibreOffice ends a
  section with columns or another page in an empty paragraph of its own and
  turns `w:pageBreakBefore` into a `w:br` of the page before, so neither is a
  line. A fixture with a `<name>.stories.txt` has what its headers and footers
  show compared too, by `docxStoriesText`: per section the stories it shows, a
  first one with a title page and an even one with odd and even headers, as
  LibreOffice writes every section its own copies, each field as `{NAME}`, as it
  computes `DATE` and `TIME` and rewrites switches. A fixture with a
  `<name>.resaved.txt` (`DocxFixture.resavedText`; `d7_controls`, whose
  controls around a cell and a row LibreOffice drops, so their text becomes the
  table's) has the body compared with that text instead. Any warning is a mismatch
  unless `docxResaveAllowedWarnings` in `tool/src/read_compare.dart` names it
  with a reason. Exit codes as above.
- `tool/round_trip_docx.dart` opens every `.docx` of a directory with
  `DocxDocument`, reads the body, every typed property, every picture,
  chart (its size, name, alt text, view and typed form), content control, table
  of contents (its instruction, entries and `canUpdate`), hyperlink and
  bookmark, every section value and story and the document
  properties (which loads `styles`, `numbering`, `settings`, the headers and
  footers and the `docProps` parts), saves to the second directory and prints
  each `comparePackages` difference (`tool/src/part_compare.dart`) as
  `<file>: <line>`; it exits 1 on any difference or error, 2 on unusable
  arguments. A loaded part nothing changed is saved as read, so it also
  encodes the main, styles, numbering, header, footer and properties parts
  from the model and compares them with the input (`encodedPartDifferences`,
  `encodedMainDifferences`, `encodedStoryDifferences`,
  `encodedPropertiesDifferences`, `tool/src/docx_serialize.dart`; a part whose
  root is not a properties part is never written from the model and is not
  compared; `encodedMainDifferences` and `encodedStoryDifferences` take the
  children of `w:pPr`,
  `w:rPr`, `w:tblPr`, `w:trPr`, `w:tcPr`, `w:sectPr` and `w:sdtPr` in any
  order, as the model writes them in schema order). CI
  runs it on the fixtures, on LibreOffice's re-save and on the owner's Word
  files, then validates all three outputs with the Open XML SDK. As for
  workbooks, the `d1_corrupt.docx` document round-trips (exit 0)
  and the SDK must reject the output; a truncated copy is the round trip's
  own negative control.
- `tool/edit_docx.dart` opens every `.docx` of a directory with
  `DocxDocument` and edits the body: it sets the text of the first run with
  text to `Edited by the model` and makes it bold in the theme colour accent
  1; it replaces the last paragraph of plain runs (or `w:proofErr` marks;
  no other inline, field, drawing or `w:sectPr`), other than the edited one,
  with `Replaced by the model`. In a document with a table (the
  first top-level `DocxTable` with a cell) it sets the text of the first
  cell's first paragraph to `Edited cell`, through that paragraph's first
  run or a new one, and appends a row `New row` when the table has a grid
  (`addRow`; left out otherwise). In a document with a plain text
  control in its body it sets the first one's text to `Edited control`. In
  every document it adds to `section.footer`
  of the last section (the story it has, its own or inherited, or a new one) a
  paragraph `Page ` + `PAGE` + ` of ` + `NUMPAGES`, then `addSection()` (next
  page) and makes the new last section landscape A4. In that section it appends
  a table `addTable(columns: 2)`, whose width follows the landscape page, of a
  header row `Head one`, `Head two`, a body row and a third row merged across
  both columns; a paragraph `A picture, links to jet_office and the added
  heading.` holding a 4 by 2 pixel PNG (`addPicture`, 3 by 1.5 points), an
  external link `jet_office` to `https://example.com/jet-office` and an
  internal link `the added heading` to the bookmark `Model_edit`
  (`addHyperlink`), then a column chart `Model chart` of `North` and `South`
  over `a`, `b`, `c` (`addChart`, C3), a checked check box titled
  `Model check` and a plain text control titled `Model text` holding
  `A text control` (`addContentControl`, D7); a paragraph `Added by the model` of the style
  `styles.ensure(DocxBuiltInStyle.heading1)` (`Balk1` in a Turkish Word file;
  Word's definition when the file has none), its text inside the bookmark
  `Model_edit` (`addBookmarkStart`, `addBookmarkEnd`); and a bullet list
  (`numbering.addBulletList`) of two items, `First item` and `Second item` at
  level 1 (`addListItem`). Before that heading it adds a table of contents
  titled `Added contents` (`insertTableOfContents`, D8, which sets
  `updateFieldsOnOpen`), and it updates every other table of the body that can
  be (`updateEntries`). It sets the document properties' title to `Edited
  by the model`, keeping every other property (`OfficeProperties`). It saves
  to the second directory, reads the saved file back and checks the text, bold
  and accent of the run, the replacing paragraph, the heading's style and its
  bookmark (start and end sharing an id), the picture (the PNG at its size),
  the two links' targets, the chart (typed, a column chart of two series
  bound to `Sheet1`), the two added controls and the edited one, each item's
  text, list number and level, the added table of contents (it lists the
  heading, every table reads back as it was and a second update changes
  nothing), the cell
  text, the new row, the added table's rows (header flag, texts, merge) and
  width, the section count, the new section's page and start, the break before
  the table, the footer paragraph in the section that was last and, inherited,
  in the new one, the title, and that the body has six blocks more (the table,
  the paragraph of the picture and links, the contents table's control, the
  heading, the two items), less or more what the updates of the document's own
  tables of contents changed, or seven when its last block could not take the
  break (a table, or a paragraph
  with a break) and `addSection` added a paragraph. `comparePackages` must
  find differences only in the main part (named by the root relationship), the
  numbering part, the styles part when a style was added (`Heading1`,
  `TableGrid` and `Normal Table`, `Hyperlink`, `TOCHeading` or `TOC1` to
  `TOC3`), the settings part, one footer part, the core
  properties part (and, when the file lacks it, `_rels/.rels` and the extended
  properties part when the file lacks that too), at most one media part the
  file lacked (none when it has the PNG: the picture shares it), one chart
  part under `word/charts/` with its relationships part and one embedded
  workbook under `word/embeddings/`, `[Content_Types].xml` when a part was
  created, and the main part's relationships, which may only gain
  relationships of the hyperlink, image and chart types, and of the footer,
  styles and numbering types when such a part was created: one that goes or changes, or one of another type, is a problem. It
  prints each problem as `<file>: <problem>` and exits 1 on any, 2 on unusable
  arguments. CI runs it on the fixtures, on LibreOffice's re-save and on the
  owner's Word files, and validates the three outputs with the Open XML SDK;
  the owner opens the edited owner files in Word (`docs/word-checks.md`).
- `tool/fill_docx.dart` opens every `.docx` of a directory with `DocxTemplate`
  (decisions 0024 to 0026), lists its tags and fills it with `fillDocxData()`
  (`tool/src/fill_data.dart`, the data the `t1_*` fixtures are filled with:
  `firma.unvan`, `firma.adres`, `tarih` 2026-11-14, `musteri.ad`, `tutar`
  1234.56, `miktar` 2.5, the merge field keys `Ad`, `Müşteri Adı` and
  `Tarih`, for the `t2_*` sections `kalemler`, `odendi`, `notlar`,
  `iskonto` and `gruplar`, the pictures `logo`, `imza`, `imza_metin`,
  `genis`, `uzun`, `simge` and `urunler`, and for content controls `durum`,
  `onay` and `gorevler`) in Turkish, saves to the second
  directory and reads the result back
  with `DocxDocument`: no fillable tag (a value tag of the body, a header or a
  footer whose form raises no warning) whose name the data has may be left,
  listed or in its part's text; every fillable tag and merge field the data
  lacks must still be there and warned `templateValueMissing` (past the ten
  distinct names a part's warning keeps, by the one whose detail is null); no
  `MERGEFIELD` the data names may be left; a tag inside a section, or a
  section tag, is checked by the fill's warnings: warned missing, it stays;
  otherwise it is gone; a picture placeholder is checked by the fill's
  warnings too: warned `templateValueMissing`, `templateValueNotPicture`,
  `templateLimitExceeded` or `templateTagMalformed`, or with a `null` value,
  it stays with its alt text; otherwise it is gone and its part shows the
  data's image (an anchored one's by the media its `wp:anchor` names), and
  a text tag whose value is a picture leaves the picture
  in its part; a content control whose `w:tag` is a value tag (decision 0030)
  is checked by the list of the saved file's tags, and what stands in one is
  not checked, as it goes when the control is filled; the saved story parts hold no drawing, revision or
  content control id twice and no two charts name one chart part
  (`tool/src/docx_ids.dart`); `comparePackages`
  must find
  differences only in the main part and in the header and footer parts that
  held a tag the fill fills (fillable, named by the data), and for pictures
  (decision 0026, point 5) new parts under `word/media/`, those stories'
  relationships parts gaining only image relationships to `media/`, and
  `[Content_Types].xml` gaining only a `Default` for `png` or `jpeg` of an
  added media part; and for charts (decision 0028, point 7) the chart parts
  a repeated block's copies add, each named by a chart relationship of a
  saved story, with their relationships parts and the parts those name
  (their embedded workbooks), the stories' relationships parts gaining chart
  relationships to them, and `[Content_Types].xml` their overrides and the
  `xlsx` `Default`; a chart part the template had may not change; and for tables
  of contents (decision 0032) the settings part (`w:updateFields`) and the
  styles part (added styles), only when the fill changed a heading of a table;
  the entries of every table the fill updated must be the headings of the saved
  document; and
  `fill({})`
  must give the input back, with no difference at all. It prints each problem
  as `<file>: <problem>` and exits 1 on any (a file that cannot be read is
  one), 2 on unusable arguments. CI runs it on the fixtures and on the owner's
  Word files and validates both outputs with the Open XML SDK.
  `test/tool/fill_docx_test.dart` (VM) tests it.
- `tool/draft_expected_docx.dart` drafts the `<name>.expected.txt` of an owner
  file from the model's own reading and prints a review list; it never
  overwrites an existing text.
- `tool/write_large_docx.dart <out-dir>` writes `large.docx` for the owner's
  Word check of D6: the owner's `long.docx` scaled to about 40,000 paragraphs
  by `scaledLongDocx` (`test/docx/support/large_document.dart`, the
  benchmark's own scaling), with one paragraph edited by the model. It is not
  part of the CI chain; `dotnet run --project tool/ooxml_validate --
  build/d6/benchmark` validates its output. Exit 2 on unusable arguments, 1 on
  any error.
- `tool/write_list_into.dart <in-dir> <out-dir>` writes a fixed Turkish list
  (`turkishList()`: a logo, a title, a date, a caption, three rows and a totals
  row) with `DocxListExport.writeTo` into every `.docx` of the first directory
  and saves it to the second, for the owner's Word check of D6 on real files
  (`build/d6/list-into-owner` from `test/fixtures/owner/docx`;
  `dotnet run --project tool/ooxml_validate -- build/d6/list-into-owner`
  validates it). It is not part of the CI chain;
  `test/docx/list_into_owner_test.dart` (VM) holds the same check as tests.
  Exit 2 on unusable arguments, 1 on any error.
- `packages/jet_charts_flutter/example/tool/write_excel_gallery.dart <dir>`
  writes `gallery.xlsx`, the charts of the chart gallery app
  (`packages/jet_charts_flutter/example`, its README) as Excel's own default
  charts, for the owner's side-by-side check against Excel for Mac (steps in
  its `TALIMATLAR.md`; the result goes in
  `packages/jet_charts_core/docs/excel-checks.md`, from the owner only). The
  Open XML SDK must report no error on it. Exit 2 on unusable arguments.
- The number formatter's tools and its Excel oracle (the owner's Excel for
  Mac CSVs, the LibreOffice comparison, the oracle workbook writer) are in
  `jet_core` (decision 0012); see its `AGENTS.md` and `docs/number-format.md`.
  `jet_office` keeps `test/xlsx/cell_formatting_test.dart`, which tests the
  `formatCell` extension and the warning and colour mappings.
- `docs/warning-messages.md` lists every warning message in `en`, `de` and
  `tr`, for the native-speaker check recorded in `docs/excel-checks.md`. It is
  generated: after a message changes, run
  `dart run tool/warning_messages.dart > docs/warning-messages.md`.
  `test/tool/warning_messages_test.dart` fails when the file is stale.
- Neither is Excel. The owner opens each writer milestone's fixtures in Excel
  and records the result in `docs/excel-checks.md`; so does each model milestone
  (W1 to W6, decision 0009): its round-tripped and generated workbooks, and the
  owner's own files opened, edited and saved. Reader milestones (phase 2, R1 to
  R4) have no such check: Excel produces their input, and the owner supplies
  Excel and Google Sheets files instead (`0007`). Those files go in
  `test/fixtures/owner/`, listed in its `manifest.json`; the README there says
  which workbooks to save and how the expected values are written and confirmed
  (`tool/draft_expected.dart` drafts them). Never edit a committed owner file or
  its expected JSON without the owner.
- Neither is Word. The owner opens each D milestone's fixtures
  (`build/fixtures/d1_*.docx`, `d2_*`, `d3_*`, `d4_*`, `d5_*`, `d6_*`; D4, D5
  and D6 write theirs under `build/d4/`, `build/d5/` and `build/d6/`), the
  model's round trips of them and of the owner's Word files, and the model's
  edits of the owner's Word files in Word for Mac, and records the result in
  `docs/word-checks.md`, which says how to write them. A repair prompt there is
  a model or writer bug, as in Excel's case. A body that ends in a table cannot
  be a fixture (LibreOffice's text export never ends on one) and Word cannot
  save one, so `dart run tool/write_table_last.dart build/table-last` writes
  `d3_table_last.docx` for that check alone, and `d4_break_last.docx`, a body
  whose last block carries a section break, which no fixture may be either;
  never run `soffice` on that folder.
- Word files go in `test/fixtures/owner/docx/`, listed in its
  `manifest.json`, each with `<name>.expected.txt`, the text of the body's
  paragraphs (`test/fixtures/owner/README.md`, section "Word files", says
  how). They are `blank.docx`, `features.docx`, `long.docx` and, for D2's
  built-in styles and lists, `builtins.docx` (the README says how it was
  made), and, for the T1 and T2 template checks, `template_invoice.docx` and
  `template_letter.docx`, and, for T3's pictures, `template_pictures.docx` (a
  floating header logo, an inline logo and signature placeholder, and the
  `{{imza_metin}}` text tag), and, for D8, `contents_reference.docx` (Word's own
  automatic contents table, design "Klasik"). `tool/draft_expected_docx.dart` drafts each text from the model's
  reading;
  the owner confirms every line against Word and sets `confirmedBy`. Never
  edit a committed Word file, its expected text or its manifest entry
  without the owner.

## Benchmark

`benchmark/` writes 100,000 rows of 12 mixed columns with `XlsxWriter` and
`XlsxStreamWriter` (`xlsx_benchmark_test.dart`), and reads that file back with
`XlsxReader` (`xlsx_read_benchmark_test.dart`, with the time of each phase and
memory per byte of sheet XML). `xlsx_model_benchmark_test.dart` opens that file
with `XlsxWorkbook`, loads the sheet, reads every row, sets a cell and saves,
timing each phase and recording what the loaded store retains, for that sheet
and for a formula-dense one. `xlsx_read_worst_case_test.dart`
reads the largest single sheet the default limits accept (about 250 MiB of XML;
about 20 s, and about 2.3 GB of heap in Chrome). Each prints time, file size and
peak memory per run. `docx_benchmark_test.dart` builds a 10,000 x 12 table
with `addTable` and `addRow`, saves it, opens the bytes and reads every cell,
printing time, file size and memory per phase. `docx_model_benchmark_test.dart`
scales the owner's `long.docx` to about 40,000 paragraphs, opens it, loads the
body, changes one paragraph, saves and reopens the saved bytes, timing each
phase. `xlsx_format_benchmark_test.dart` times `NumberFormatter.formatCell`
on every cell of the read file (the benchmark of synthetic values is in
`jet_core`). `xlsx_model_generate_benchmark_test.dart` generates 100,000 and
1,000,000 rows of 12 columns with `XlsxWorkbook()` and saves them, beside the
two writers, with links, rules and structural edits timed on the generated
sheet. `docx_template_benchmark_test.dart` fills T3's invoice template into a
1,000-line invoice and into 10,000 five-line documents from one template, with
the logo and signature pictures, timing the open of each fill's copy too. The
quality gate does not run them; run them by hand on the VM and in Chrome
(`dart test benchmark` runs all nine). They record figures and fail
on none (`docs/benchmark.md`):

```bash
dart test benchmark
dart test -p chrome benchmark
```

## Fuzzing

`test/xlsx/read/fuzz_test.dart` mutates a corpus of fixtures and producer
files (`test/xlsx/read/support/fuzz.dart`; `c1_kinds` among them, with its
twelve chart parts, and `c2_kinds`, with its seven) and requires the reader
to throw nothing but `XlsxReadException`. The gate runs seeds 1 to 4 with 500
cases each, the same cases on the VM and in Chrome (except the two deflated
corpus entries, whose cases may differ by platform, decision 0006). It ran 100
until `c1_kinds` joined the corpus: the fixed seeds must mutate every part
name of the corpus (`every part name is mutated in some corpus entry`), and
400 left `xl/charts/chart12.xml` unmutated (`c2_kinds` needed no more); raise
the count again when a new entry makes that test fail. For longer runs, by
hand:

```bash
dart run tool/fuzz_reader.dart --seeds 1-200 --cases 1000
```

It prints each failure as `seed <s> case <i> (<mutation>): <error>` and
exits 1 on any. A failure is a reader defect: pin it as a unit test in the
owning `*_test.dart` with the input minimized by hand, then fix it.

The number formatter's fuzz test and `tool/fuzz_formatter.dart` are in
`jet_core` (decision 0012).

The chart layout's fuzz test and `tool/fuzz_layout.dart` are in
`packages/jet_charts_core` (its `AGENTS.md`, "Fuzzing").

`test/drawingml/chart/chart_fuzz_test.dart` fuzzes the chart reader and the
chart part handle (C1, `test/drawingml/chart/support/chart_fuzz.dart`; seeds 1
to 4, 100 cases each). Its corpus is text, never a ZIP: the two Excel parts of
`excel_charts.dart`, the seven of the owner's `chart_reference_j4.xlsx`
(`excel_charts_j4.dart`, its fifth read as a view only), the pie of the
owner's `chart_reference_j5.xlsx` (`excel_charts_j5.dart`, read as a view
only: its title is two runs), the four of the
owner's `chart_reference.docx` (`word_charts.dart`, Word's, each read as a
view only: Word spells two sample numbers with 17 digits) and every chart of
`c1_kinds`, `c1_options`, `c2_kinds` and `j5_charts` as the writer writes it,
each read in
its own theme. The mutations are the reader
fuzz's on the part's bytes, and an attribute's value or an element's text
replaced by `abc`, twenty digits, `-`, `NaN` or `1e999`.
`readDrawingChartSpace` must throw nothing; a typed form must write a part
that reads as the same typed form again; `DrawingChart.opened` must read as
the reader does and encode the bytes unchanged. A fingerprint of the cases
proves the VM and Chrome get the same ones; a change to the writer, to the
corpus or to the C1 and C2 fixtures' charts changes it. Longer runs, by hand:

```bash
dart run tool/fuzz_chart.dart --seeds 1-200 --cases 1000
```

It prints each failure as `seed <s> case <i> (<mutation>): <error>` and exits
1 on any, 2 on bad arguments. Pin a failure as a unit test in the owning
`*_test.dart` first.

`test/xlsx/model/feature_fuzz_test.dart` fuzzes the model's sheet and
workbook features (seeds 1 to 4, 100 cases each, over the `m3_*` and `m4_*`
fixtures, `c1_kinds`, `c2_kinds`, a sheet as Excel writes it and the
`excel_objects` producer file:
whole mutated files, many of them well formed so they reach the features' own
parsers; open, then reading, setting, undoing and saving every W3 and W4 member
throw nothing but `XlsxReadException`, and undoing the edits of a file restores
it, all but what the mutated part itself may lose: `undoDifferences`; since W5
it also inserts rows, deletes a column, renames and moves the first sheet and
removes a table, where only the `StateError`s a structural edit documents for
what it refuses may come out besides; since C2 it also reads every chart
and sets each one's anchor and typed chart back, replaces, moves, removes and
adds charts and writes a chart's data, where only the `ArgumentError`s named
`anchor`, `description`, `width` or `height` (a picture or chart read with
a value the writer refuses, added back) may come out besides), the same
cases on the VM and in Chrome; longer runs by hand:

```bash
dart run tool/fuzz_reader.dart --features --seeds 1-200 --cases 1000
```

It prints failures as the reader's run does. Pin a failure as a unit test in
the owning `*_test.dart` first.

`test/xlsx/formula/formula_lexer_fuzz_test.dart` fuzzes the formula lexer
(W5; seeds 1 to 4, 1000 strings each, mutated from formulas as the fixtures,
producer files and Excel's documentation write them, over an alphabet of
reference, string, error, array and structured reference characters, a
non-ASCII letter and a lone surrogate): the lexer must never throw, and its
tokens must join back to the input with no gap or empty token. A digest of the
cases proves the VM and Chrome get the same strings and tokens, and a formula
past the length limit must lex in bounded time. Pin a failure as a unit test
in `test/xlsx/formula/formula_lexer_test.dart` first.

`test/docx/fuzz_test.dart` does the same for `DocxDocument` (seeds 1 to 4, 1900
cases each, over the fixtures (the `d3_*`, `d4_*`, `d5_*`, `d6_*`, `t1_*`,
`t2_*` and `t3_*` ones and `c3_charts`, `c3_floating`, `c3_template_filled`,
`d7_controls`, `d7_template_filled` and `d8_contents_word` among them;
`c3_options`, `c3_template`, `d7_built`, `d7_template`, `d8_contents`,
`d8_template` and `d8_template_filled` are left out, as what they hold is
covered), a hand-made table with every element of the table values, a hand-made
`sections_by_hand` (every section child, six stories, broken references and
broken fields), a hand-made `drawings_by_hand` (inline, anchored, linked and
broken pictures, external, anchor and broken hyperlinks, bookmarks with bad ids,
a header with a picture and a link, and properties parts with values that cannot
be read), a hand-made `charts_by_hand` (inline, anchored, cell and header
charts, a huge and a negative size, a part that is no chart, a workbook that
is no ZIP, dangling, external, image and missing relationships), and the
producer variants of `test/docx/support/docx_fuzz.dart`: whole
mutated files, with every part name mutated somewhere, and about a third of the
cases replacing the value of a `w:` attribute (`w:val`, `w:w`, `w:left` and the
like) of the main, styles or numbering part, or an attribute or element text of
a `docProps` part, by `abc`, twenty digits, `-` or `1in`; open, load the body,
styles, numbering and properties, then read every typed property (a throw there
is a failure, even a `DocxReadException`), including every table's, row's and
cell's properties and grid, walking cells and nested tables, every picture,
chart (frame, view and typed form), hyperlink and bookmark, every property field, and every section's typed values,
`evenAndOddHeaders` and its six stories with their fields (a throw there is a
failure, except a `DocxReadException` from the blocks of a story part that
cannot be read, as from a load); call `styles.ensure` and
`numbering.addBulletList` on what loaded, and set the properties; resize,
replace and remove the body's charts in turn (nothing may come out); set the
title, tag, lock and value of every content control (a setter of another kind
must throw `StateError` and change nothing), and read the same values back from
the saved file; update every table of contents that says it can be (a second
update must change nothing, one that cannot be must throw `StateError` and
change nothing), add one before the first block (only a `DocxReadException` for
a styles or settings part may come out), and read the same entries back from the
saved file; add a row to
each loaded table and merge ranges of its cells (only `ArgumentError` may come
out of those two); set every field's `resultText`, add a footer paragraph and
call `addSection` (nothing but that `DocxReadException` may come out of them);
add a picture, a chart, a control of each of the six kinds, a bookmark pair and
two hyperlinks to a body paragraph
and to the last footer's paragraph; and save (never a `StateError`, even for a table the
file left without rows; a `DocxReadException` naming a story's relationships
part that cannot be read, when a picture or link went in that story, plan D5's
ledger Ruling H, after which the walk takes them out and saves again), throw
nothing but `DocxReadException` from a load), and check the saved file holds
what was added (the chart read back typed), the same cases on the VM and in
Chrome, which a pin of each corpus entry's bytes proves: every entry is
rebuilt stored at every depth, a chart's embedded workbook too
(`no corpus entry holds a deflated entry, at any depth`); longer runs by hand:

```bash
dart run tool/fuzz_docx.dart --seeds 1-200 --cases 1000
```

It prints each failure as `seed <s> case <i> (<mutation>): <error>` and exits
1 on any. Pin a failure as a unit test in the owning `*_test.dart` first.

The gate runs 1900 cases per seed, not 150, for one reason: the seeds are fixed,
so the cases must between them mutate every part name of the corpus
(`every part name is mutated in some corpus entry`), and the D3 fixtures,
`tables_by_hand`, the D4 fixtures, with their header and footer parts,
`sections_by_hand` and the D5 fixtures joined the corpus and made fewer too few
(with the D5 fixtures, 600 left `word/footer4.xml` of `d4_headers` unmutated;
with the D6 ones, 750 left `word/_rels/footer1.xml.rels` unmutated; with the
four T1 fixtures, 1350 left `word/footer4.xml` of `d4_headers` unmutated; with
the C3 ones and `charts_by_hand`, 1400 left `word/charts/chart6.xml` and
three media parts unmutated, and with every C3 fixture about 3,000 were
needed, so `c3_options` and `c3_template` stay out and 1900 covered the rest).
With the two D7 documents it would take 3,049, for one 80 byte picture of
`t3_pictures`, so the count stays and `docxRarePartCases` gives each part no
seed mutates five cases of its own, which the part name test runs.
`d8_contents_word` (D8) needed no more. That test allows five such parts: raise
the count when a new entry leaves more.

`test/docx/template/template_fuzz_test.dart` fuzzes `DocxTemplate` (T1 to
T3, decisions 0024 to 0026; seeds 1 to 4, 300 cases each, the same cases on the VM and in
Chrome, which a digest of the cases proves; a change to the corpus or the
mutations changes it). Its corpus (`test/docx/support/template_fuzz.dart`) is
the template of `t1_values` (`t1_template`), the template of
`t1_merge_fields`, a `wordSplitTag` header document and a document of the fill's
hard cases (a tag over a hyperlink's edge, around a tab, in a field result, in a
tracked insertion, in a content control, a section and a malformed tag), the
templates of `t2_values` and `t2_nested` and a document of the section hard
cases (`sections_by_hand`: crossing, unclosed, a stray closer, across a
hyperlink edge, a section break, a tag paragraph with other text, a vertical
merge, 34 levels deep, a bookmark half inside an inline section), and the
templates of `t3_invoice`, `t3_contract`, `t3_pictures` and `t3_anchored`,
`c3_template` (a chart in a repeated block; C3), `d7_template` (controls of
every kind as placeholders; D7) and `d8_template` (a table of contents over
headings that hold tags, repeat and go; D8). The
mutations are the DOCX fuzz's (the archive and byte mutations with its tokens,
and the attribute mutation) and, on the main, header and footer parts, `{{`,
`}}`, `{{a}}`, `{{#a}}`, `{{/a}}`, `{{^a}}` or a random tag body inserted into a `w:t` text and a
switch (`\* Upper`, `\@ "`, `\v`, a lone `\`, `MERGEFIELD Ad` and the like)
into a `w:instrText` text, and a `wp:docPr/@descr` or `@name` set to
`{{a}}`, `{{logo}}`, `{{`, `{{#a}}`, `{{a:0}}`, `{{kotu}}` or a random tag
body, and a content control's `w:tag` set in the same way (D7). Only `DocxReadException` may come out of
`DocxTemplate(...)` or a fill (with the invoice's and the contract's data,
`a`, a list of two maps that each have an `a`, and `kotu`, an image of three
bytes); the tags read, the filled file must read back (body and every story)
with its tables of contents updated and one added, and write no drawing,
revision or content control id
twice in the filled file, nor two charts naming one chart part, and `fill({})` must change nothing: `comparePackages`
finds no difference from the template opened, its stories loaded and saved
unchanged, which is the template itself unless the model's own save rewrites a
mutated package part (`exact` for the unmutated corpus: the template itself).
Longer runs, by hand:

```bash
dart run tool/fuzz_docx.dart --template --seeds 1-200 --cases 1000
```

It prints failures as the DOCX run does. Pin a failure as a unit test in the
owning `test/docx/template/*_test.dart` first.

`test/docx/template/template_grammar_fuzz_test.dart` fills random templates
instead of mutated ones (D7; seeds 1 to 4, 100 documents each, pinned by a
digest). `grammarCases` (`test/docx/support/template_grammar.dart`) writes
well-formed documents in which content controls of every kind, with and without
a placeholder `w:tag`, sections of blocks, rows and inlines, merge fields (some
with an empty result), links, insertions, pictures and tables hold each other up
to five deep, and leaves out or misnames some closing tags. Byte mutation seldom
makes such nestings: with the check of a `{{.}}` check box outside every section
(D7's P3) taken out, 12 of the 400 documents fail. The documents are well
formed, so here a `DocxReadException` is a failure too, and `fill({})` must give
the very template back. About half the tags are split over runs as Word splits
them, and each document must fill to the same text and warnings as with every tag
in one run (`exerciseGrammar`): the copies of a repeated inline section were once
filled wrongly, with no warning, when its closing tag was split, and 39 of the
400 show it. Longer runs, by hand:

```bash
dart run tool/fuzz_docx.dart --grammar --seeds 1-200 --cases 1000
```

In Chrome the runner loads every suite in a same-origin iframe of one page,
so all suites share one thread. A test that holds it for over 30 seconds makes
whatever suite is loading meanwhile fail with "Timed out waiting for browser
to load test suite", though nothing is wrong with that suite. The DOCX fuzz
loop's 3,600 cases held it for about a minute, and on 2026-11-10
`test/docx/model/list_helpers_test.dart` and `test/docx/round_trip_test.dart`
failed to load that way (exit code 1). So every long fuzz loop awaits
`EventLoopBreather.breathe()` (`test/support/event_loop.dart`) after each
case, which gives the other suites a turn about once a second. So do the
loops that only derive the cases and count them: the one that looks for every
part name held the thread for 11 seconds on its own, and on 2026-12-16, on a
busy machine, `test/docx/model/body_model_test.dart` failed to load. A new long
synchronous loop must do the same, and its test needs a timeout of its own: once
it awaits, the default 30 seconds can run out, which a busy machine reaches.

`test/docx/model/contents_random_test.dart` updates a table of contents in
random documents (D8; seeds 1 to 4, 150 documents each, pinned by a digest).
`contentsCases` (`test/docx/support/contents_random.dart`) sets one `TOC` field
from one point to another of a body of headings, bookmarks whole and half,
content controls, cells and section breaks. An update must lose no text,
bookmark or section break outside the field, change nothing the second time,
read back the same from the saved file, and be undone and redone whole. Longer
runs, by hand:

```bash
dart run tool/fuzz_docx.dart --contents --seeds 1-200 --cases 1000
```

## Hard rules

- **Pure Dart, web-safe.** Nothing under `lib/` imports `dart:io`, `dart:ui`,
  `dart:html` or any Flutter library. Bytes in, bytes out. Enforced by
  `test/architecture/platform_imports_test.dart`.
- **The public API is exactly what `lib/jet_office.dart` exports.**
  Everything under `lib/src/` is private.
- **`package:archive` is reachable only from
  `lib/src/zip/archive_adapter.dart`.** Enforced by
  `test/architecture/archive_isolation_test.dart`.
- **Runtime dependencies are `archive`, `jet_core` and `jet_charts_core`**
  (decisions 0012 and 0014), the last two packages of this workspace
  (`packages/jet_core`, decision 0013, and `packages/jet_charts_core`; each has
  its own `AGENTS.md`). Enforced by `test/architecture/dependencies_test.dart`.
- **The OPC layer does not know XLSX.** Nothing under `lib/src/opc` imports
  anything under `lib/src/xlsx`, so DOCX can share it (decision 0009).
  Enforced by `test/architecture/opc_isolation_test.dart`.
- **The format layers depend one way.** Nothing under `lib/src/docx/` imports
  `lib/src/xlsx/` (the number formatter is `package:jet_core`, decision 0012);
  nothing under `lib/src/common/` imports `lib/src/xlsx/`, `lib/src/docx/` or
  the barrel; `lib/src/drawingml/` (the DrawingML both formats
  share, decision 0014) imports only `dart:`, its own files, `../opc/`,
  `../xml/`, `../common/`, `package:jet_charts_core/jet_charts_core.dart` and
  `package:jet_core/jet_core.dart` (decision 0015);
  nothing under `lib/src/` imports `lib/jet_office.dart`.
  Enforced by `test/architecture/layering_test.dart`.
- **One cell encoder.** Only `lib/src/xlsx/cell_encoder.dart` writes `<c ` or
  `<v>` (decision 0002). Enforced by `test/architecture/cell_encoder_test.dart`.
- **One cell decoder.** Only `lib/src/xlsx/read/cell_decoder.dart`
  interprets a cell's or a formula's `t` attribute (decision 0007). Enforced by
  `test/architecture/cell_decoder_test.dart`.
- **Every reference is held.** Every model file that stores a range, a
  `sqref` or a formula is covered by a reference holder, so a structural edit
  (W5) moves it. Enforced by `test/architecture/reference_holders_test.dart`.
- **No undo stack in the library** (decision 0009): the change log keeps ids
  of change sets, never the sets. Enforced by
  `test/architecture/change_log_history_test.dart`.
- **Every warning code has a message in `en`, `de` and `tr`.** Enforced by
  `test/architecture/warning_messages_test.dart`.
- **Tests come first.** Write the failing test, watch it fail, then implement.
  A ported Quds defect is fixed with a regression test first.
- **Ported files carry provenance.** The library doc comment names the Quds
  source path and commit (`15c5d29` unless a later one is recorded). `NOTICE`
  keeps Quds' MIT licence text.
- **Port, don't copy.** A Quds file is not added until it has real dartdoc
  (not "`foo` API."), tests, and passes the lints. Do not port modules outside
  the current phase (phase 1 scope: `docs/decisions/0003`).
- **Data problems warn, programmer errors throw.** See the table in
  `docs/xlsx-writer.md`, "Rules the writer enforces".
- **Decisions live in `docs/decisions/`.** An accepted record is never edited;
  write a new one that supersedes it.

## Reference

The DOCX model's rules, each with its test, are in `docs/docx-model.md`; the
Word check is in `docs/word-checks.md`. The chart layer's rules and what C2
and C3 closed are in `docs/drawingml-charts.md`; the DOCX chart host's rules
are in `docs/docx-model.md`, "Charts"; the XLSX chart
host's rules, each with its test, are in `docs/xlsx-model.md`, "Charts
(C2)".
Equations (OMML), parked for later (decision 0019), are analysed in
`docs/equations.md`.
Shapes, text boxes and icons (Insert > Shapes and Icons), parked for later
(decision 0021), are analysed in `docs/shapes.md`.

Quds is cloned read-only next to this repo at `../quds_office_suite`. The port
map for the writer is in `docs/xlsx-writer.md`, "Port map"; the reader's is in
`docs/xlsx-reader.md`, "Port map", with the rules the reader enforces. Read
the Quds file before porting it, and never import from it.

`/spec-review <doc>` (`.claude/skills/spec-review/SKILL.md`) runs an
independent, read-only review of a spec, plan or doc page by up to three CLIs
(Codex, Copilot, Claude) through `scripts/ai_review.sh`, then merges,
re-verifies and folds the findings back into the document. Each run is
archived, never overwritten, in `docs/reviews/<date>-<slug>/`; git-ignored
documents are archived in `docs/superpowers/reviews/` and never committed.
The repository-specific settings are the config block at the top of the
script. The script's self-test needs no network and no real CLI:
`scripts/ai_review/selftest.sh`.

`docs/superpowers/` is git-ignored: working designs and plans live there and
are not repository history. Knowledge that must outlive a branch goes in a
tracked page under `docs/`, a decision record, or this file.