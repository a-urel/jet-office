# jet_office

A pure-Dart library that writes and reads XLSX files and opens, edits,
generates and saves DOCX files. Bytes in, bytes out: it imports no Flutter, no
`dart:io` and no `dart:ui`, so the same code runs on the web, on desktop and
mobile, and on a Dart server. It has no editors, no rendering and no PDF.

## Status

Pre-release (`0.1.0-dev.1`). The package is not published to pub.dev
(`publish_to: none`) until the owner decides. Phase 1 writes XLSX files and
phase 2 reads them, and phase 3 opens, edits and saves them (milestones W1
to W6; the model's names are fixed). Phase 4, DOCX,
is built (milestones D1 to D6) and each milestone is checked in Word, and so
are the DOCX template fill (milestones T1 to T3) and content controls (D7); see
"DOCX" below.

## Installing

Use it as a git dependency:

```yaml
dependencies:
  jet_office:
    git:
      url: https://github.com/a-urel/jet-office.git
```

The repository is a pub workspace: `jet_office` is at its root, and
[`jet_core`](packages/jet_core/README.md), the number format engine, is under
`packages/`. A project that needs only `jet_core`, or only the chart core
[`jet_charts_core`](packages/jet_charts_core/README.md), takes it from pub.dev
(`dart pub add jet_core`). An app that draws charts and exports files finds its
pubspec in
[`migrating.md`](packages/jet_charts_flutter/docs/migrating.md), "Depending on
it": `jet_office` needs both cores, and at a commit that needs a core pub.dev
does not have yet, an app overrides them to the same commit.

## Quick start

```dart
final XlsxWriter book = XlsxWriter();
final XlsxSheetWriter sheet = book.addSheet('Accounts');
sheet.columns(const <XlsxColumn?>[
  XlsxColumn(width: 12),
  XlsxColumn(width: 16),
]);
sheet.row(<Object?>[
  'Code',
  'Balance',
], style: const XlsxStyle(font: XlsxFont(bold: true)));
sheet.row(<Object?>['A-1', XlsxDecimal('1234.50')]);
sheet.row(<Object?>['A-2', 99.5]);
sheet.row(<Object?>['Total', const XlsxFormula('SUM(B2:B3)', cached: 1334)]);
final XlsxResult out = book.close();
// out.bytes is the .xlsx file; out.warnings lists what had to be repaired.
```

A cell takes a plain Dart value (`String`, `int`, `double`, `bool`,
`DateTime`) or a wrapper: `XlsxDecimal` for money (a `String` of digits, so no
`double` rounding), `XlsxDate`, `XlsxFormula`, `XlsxHyperlink`, `XlsxRichText`
and `XlsxCell` for a value with its own style. Pass `Decimal.toString()`
to `XlsxDecimal` if you hold amounts as `Decimal`.

## Reading

`XlsxReader` reads an XLSX file from bytes, such as a user's upload for a
data import. Opening it reads only the ZIP directory, the content types, the
package and workbook relationships, the workbook and its styles; a sheet is
parsed lazily as its rows are taken. Reading the quick start's workbook back:

```dart
final XlsxReader reader = XlsxReader(out.bytes);
print(reader.sheets.first.name); // Accounts
for (final XlsxReadRow row in reader.rows('Accounts')) {
  // row.index and cell.column are 0-based: row 0, column 0 is A1.
  for (final XlsxReadCell cell in row.cells) {
    final String formula = cell.formula == null ? '' : ' = ${cell.formula}';
    print('${row.index}:${cell.column} ${cell.value}$formula');
  }
}
// A sheet's warnings are complete once its rows have been read.
for (final XlsxWarning warning in reader.warnings) {
  print(warning.message());
}
```

This prints `1:1 XlsxDecimal(1234.50)` for the balance of `A-1` and
`3:1 XlsxDecimal(1334) = SUM(B2:B3)` for the total: a formula cell's value is
the result the file cached, as the reader does not calculate.

A value is a `String`, a `bool`, an `XlsxDecimal`, a `DateTime`, a
`Duration`, an `XlsxErrorValue` or `null`. A number keeps the file's digits
in an `XlsxDecimal`; `toDouble()` and `toIntOrNull()` convert on request. A
number whose number format shows a date is a UTC `DateTime`, one whose format
shows only a time a `Duration`. A cell also carries its formula text, its
shared or array formula group and its number format (`numberFormatId`,
`numberFormat`, `isDate`), and `reader.merges(name)` lists a sheet's merged
ranges.

The file is treated as untrusted input. A file that cannot be read at all
(not a ZIP, encrypted, a legacy `.xls`, malformed XML, or past one of the
`XlsxReadLimits`) throws an `XlsxReadException` whose `reason` says why. A
cell or sheet that cannot be read exactly is kept as far as possible and
reported in `reader.warnings`, with the same `XlsxWarning` type and locales
the writers use: a formula without a cached result, for example, reads as
`null` with a `formulaWithoutValue` warning.
[`docs/xlsx-reader.md`](docs/xlsx-reader.md) has the rules the reader
enforces.

## Workbook model

`XlsxWorkbook` opens an existing XLSX file, or starts an empty one, reads and
changes it and saves it again. Where `XlsxReader` only reads and the writers
only write, the model edits: what you did not touch is saved as it was read.
It types the cells, styles, rows, columns, merges, views, names, print
settings, page breaks, filters, protection, links, validations, conditional
formats, rich text, notes, pictures, tables and document properties; the names
of the model are fixed as of milestone W6 (a rename later is a breaking change).
Generating a workbook with it:

```dart
final XlsxWorkbook book = XlsxWorkbook();
final XlsxSheet prices = book.addSheet('Prices');
prices
  ..setCell(0, 0, 'Item')
  ..setCell(0, 1, 'Price')
  ..setCell(1, 0, 'Tea')
  ..setCell(1, 1, XlsxDecimal('3.50'))
  ..setCell(2, 0, 'Total')
  ..setCell(2, 1, const XlsxFormula('SUM(B2:B2)', cached: 3.5))
  ..setStyle(0, 0, const XlsxStyle(font: XlsxFont(bold: true)));
final XlsxResult generated = book.save();
// generated.bytes is the .xlsx file; generated.warnings lists repairs.
return generated;
```

Opening a file, changing a cell and saving it back:

```dart
final XlsxWorkbook book = XlsxWorkbook.open(bytes);
book.sheet('Prices').setCell(1, 1, XlsxDecimal('4.00'));
final XlsxResult saved = book.save();
// Everything the model did not change is saved as it was read.
return saved;
```

A sheet loads when it is first used, so a file whose other sheets you never
touch keeps their parts byte for byte. Rows and columns are 0-based, as in
the reader. A structural edit (`insertRows`, `deleteRows`, `insertColumns`,
`deleteColumns`, `renameSheet`, `moveSheet`) rewrites every reference to what
moved, in formulas, names, rules, tables, notes, chart series and the rest,
as Excel does. `transaction` groups edits into one all-or-nothing change set
that `undo` and `redo` take back and reapply; the library keeps no undo
stack, so you keep the sets:

```dart
final XlsxWorkbook book = XlsxWorkbook.open(bytes);
final XlsxSheet prices = book.sheet('Prices');
final XlsxChangeSet set = book.transaction(() {
  prices.insertRows(1); // before row 2; the formulas move with the cells
  book.renameSheet(prices, 'Q1 Prices');
});
book.undo(set); // the sheet is called 'Prices' again, the rows are back
return book;
```

What the model does not type is kept: charts, pivot tables, shapes, form
controls, threaded comments and unknown parts are saved
byte for byte, or as XML at their position, and a structural edit shifts the
references they hold or says it could not (`referenceNotShifted`). A chart stays
opaque until the chart milestone C2 lets the model host it, and removing a
sheet (`removeSheet`) is not offered yet.

Which one to use:

- `XlsxWorkbook` to edit an existing file, or to generate one that needs the
  model's features (undo, structural edits, objects). It holds the loaded
  sheets in memory, about 30.7 bytes per cell for the cell store, and
  generating 100,000 rows of 12 columns takes 3.7 s on the Dart VM and 6.8 s
  in Chrome against 1.7 s and 3.9 s for the writers; 1,000,000 rows take 38.6 s
  and 72.1 s ([`docs/benchmark.md`](docs/benchmark.md), "Model generation
  figures").
- `XlsxStreamWriter` for a file larger than memory: it sends each part to a
  sink and keeps no sheet.
- `XlsxReader` for the leanest import of an upload: it parses a sheet lazily,
  row by row, and holds nothing.

[`docs/xlsx-model.md`](docs/xlsx-model.md) has the rules, each with its test.

## Showing values

`NumberFormatter` shows a cell value as Excel for Mac does, with the
cell's number format code: grouping, rounding, percent, scientific, fractions,
`General`, text sections, dates and times in both date systems, and the
`en-US`, `de-DE` and `tr-TR` regions (`FormatLocale`), compared with
Excel for Mac's output (the engine is in the `jet_core` package, and the
assumptions left are in its `docs/number-format.md`). It does not throw for a code it cannot read; it shows
`General` and says so in the result's `warning`.

```dart
final NumberFormatter formatter = NumberFormatter();
final FormattedValue shown = formatter.format(
  XlsxDecimal('-1234.5'),
  numberFormat: '#,##0.00;(#,##0.00)',
);
print(shown.text); // (1,234.50)
```

`formatCell` takes an `XlsxReadCell`. `jet_core`'s `docs/number-format.md`
has the rules and what is not yet confirmed against Excel.

## List export

`XlsxListExport` writes a whole list in one call: an optional caption, a
frozen header that repeats on every printed page, the rows under an auto
filter, and a totals row built from `SUBTOTAL` formulas, so rows a filter
hides stay out of the total.

```dart
const List<XlsxListColumn> columns = <XlsxListColumn>[
  XlsxListColumn('Code', width: 12),
  XlsxListColumn(
    'Amount',
    width: 16,
    style: XlsxStyle(numFmt: XlsxNumFmt.thousands2),
    totalsFunction: XlsxTotalsFunction.sum,
  ),
];
final XlsxResult out = XlsxListExport(columns, caption: 'Accounts').toXlsx(
  <List<Object?>>[
    <Object?>['A-1', XlsxDecimal('1234.50')],
    <Object?>['A-2', 99.5],
  ],
);
```

Pass `excelTable: true` to get an Excel table instead of a filtered range.
To put a list on a sheet of a bigger workbook, call
`XlsxListExport.writeTo(sheet, rows)`.
[`example/jet_office_example.dart`](example/jet_office_example.dart) does that,
adds a summary sheet written with `XlsxWriter`, and reads the file back with
`XlsxReader`. Run it with `dart run example/jet_office_example.dart`.

## DOCX

`DocxDocument` is a model of a
Word document: it starts a new one, or opens a file from bytes, lets you read
and change the paragraphs of its body and saves it, keeping what you did not
change. A new document looks like Word's blank one (A4, Aptos 12).

```dart
final DocxDocument created = DocxDocument();
created.body.addParagraph('Quarterly report');
final DocxResult first = created.save();
```

Opening a file and changing a paragraph's text:

```dart
final DocxDocument doc = DocxDocument.open(first.bytes);
final DocxParagraph report = doc.body.blocks.whereType<DocxParagraph>().last;
report.inlines.whereType<DocxRun>().single.text = 'Annual report';
final DocxResult saved = doc.save();
// saved.bytes is the .docx file; saved.warnings lists what was repaired.
```

Formatting, styles and lists are typed too: the properties of a run and of a
paragraph, the document's styles (Word's built-in ones are added on demand,
also to a document whose style names are localized) and its numbered and
bulleted lists:

```dart
final DocxDocument report = DocxDocument();
report.body.addParagraph('Quarterly report').style = 'Heading1';
final DocxRun total = report.body.addParagraph().addRun('Total: ');
total.properties.bold = true;
final DocxNumberingInstance list = report.numbering.addBulletList();
report.body.addListItem(list, 'First item');
report.body.addListItem(list, 'A nested item', level: 1);
final DocxResult formatted = report.save();
```

Tables, sections, headers, footers and fields are typed as well:

```dart
final DocxDocument sheet = DocxDocument();
sheet.body.addTable(columns: 2)
  ..addRow(<String?>['Item', 'Price'], header: true)
  ..addRow(<String?>['Tea', '3.50']);
sheet.body.addParagraph('The summary follows.');
final DocxSection wide = sheet.body.addSection();
wide.pageSize = DocxPageSize.a4(landscape: true);
wide.footer.addParagraph('Page ').addField(DocxField.page());
sheet.body.addParagraph('Summary');
final DocxResult paged = sheet.save();
```

So are pictures, hyperlinks, bookmarks and the document properties
(`OfficeProperties`, the type a workbook's properties have too):

```dart
final DocxDocument page = DocxDocument();
page.body.addParagraph().addPicture(OfficeImage(logoPng), widthPt: 72);
page.body.addParagraph('More at ')
  ..addHyperlink('our site', url: 'https://example.com/')
  ..addRun('.');
page.properties = const OfficeProperties(title: 'Quarterly report');
final DocxResult linked = page.save();
```

`DocxListExport` is the Word counterpart of `XlsxListExport`: a list under a
page header (a logo, the report's name and its date) and a footer with the page
number and the number of pages, as a table whose header row repeats on every
page. A column's number format is an Excel code, shown through `NumberFormatter`
in the locale you pass, and the totals row holds the values you give, since
Word has no formulas:

```dart
const List<DocxListColumn> columns = <DocxListColumn>[
  DocxListColumn('Code', widthPt: 80),
  DocxListColumn('Amount', numberFormat: '#,##0.00'),
];
final DocxListExport export = DocxListExport(
  columns,
  title: 'Accounts',
  date: DateTime(2026, 11, 8),
);
final DocxResult list = export.toDocx(
  <List<Object?>>[
    <Object?>['A-1', XlsxDecimal('1234.50')],
    <Object?>['A-2', 99.5],
  ],
  totals: <Object?>['Total', XlsxDecimal('1334')],
);
```

`export.writeTo(document, rows)` puts the list in the last section of a
document you have, and `OfficeProperties.copyWith` changes one property of a
file and keeps the rest. [`example/jet_office_example.dart`](example/jet_office_example.dart)
writes the Excel list above and the same rows as a Word list.

`DocxTemplate` fills a Word template with data. A `{{path}}` or
`{{path:format}}` tag in the text, and a Word `MERGEFIELD`, show a value as
`NumberFormatter` does; `{{#lines}}` … `{{/lines}}` repeats the table rows or
paragraphs between them for each item of a list, shows them or not by a
condition (`{{^paid}}` for the opposite), or makes a map the scope of the tags
inside; a picture whose alternative text is `{{logo}}` shows the image you
give in its box, keeping the image's proportions unless you ask for
`DocxTemplatePictureFit.stretch`, and a picture given to a text tag becomes an
inline picture. The template is read once; each `fill` makes a new document.
Exact amounts go in as `FormatDecimal`:

```dart
final DocxTemplate template = DocxTemplate(templateBytes);
final DocxResult invoice = template.fill(<String, Object?>{
  'customer': <String, Object?>{'name': 'Acme A.Ş.'},
  'total': FormatDecimal('1234.56'),
  'lines': <Map<String, Object?>>[
    <String, Object?>{'item': 'Tea', 'amount': FormatDecimal('3.50')},
    <String, Object?>{'item': 'Cake', 'amount': FormatDecimal('12')},
  ],
  'logo': DocxTemplatePicture(OfficeImage(logoPng), widthPt: 72),
}, options: const DocxTemplateOptions(locale: FormatLocale.trTR));
// invoice.warnings lists every tag that could not be filled.
```

What cannot be filled (a missing value, a malformed tag, a tag in a tracked
change, a content control around a table row or cell, or a text box) stays as written and is reported in
the result's warnings; `template.tags` lists every tag before a fill.

Charts are typed too: a chart in the body, a cell, a header or a footer reads
as a `DocxChartDrawing` (its size, name, alt text and the `Chart` it shows),
and a paragraph's `addChart` adds one with an embedded workbook Word's Edit
Data opens. A run's `replaceChartAt`, `resizeChartAt` and `removeChartAt`
edit one, and a template's repeated block copies it:

```dart
final DocxDocument report = DocxDocument();
report.body
    .addParagraph('Satışlar:')
    .addChart(
      DocxChart(salesChart, widthPt: 360, heightPt: 216, name: 'Satışlar'),
    );
```

Paragraphs, runs and their text, tabs and breaks, their formatting, the
styles, the numbering, tables, sections, headers, footers, complex fields,
inline pictures, charts, hyperlinks, bookmarks, the document properties
and content controls are typed so far. A table of contents can be added and its
entries made anew from the headings, which a template fill does by itself when
it changes a heading; Word fills in the page numbers when it
updates the fields. Everything else in the
file (tracked changes, floating pictures, notes) is kept as written, so the
file comes back with only your changes. The file is untrusted input, as for
XLSX: `DocxReadLimits`, and a file that cannot be read throws a
`DocxReadException`. [`docs/docx-model.md`](docs/docx-model.md) has the rules
the model enforces and the known gaps; the owner's check in Word for Mac is
recorded in [`docs/word-checks.md`](docs/word-checks.md).

## What it writes

The writer supports, by milestone:

- **M1:** values (text, numbers, booleans, dates, decimals, formulas),
  sheets, document properties (`OfficeProperties`), streaming output, warnings.
- **M2:** styles, column and row sizes, outlines, sheet views, freeze panes,
  merged cells, the auto filter.
- **M3:** defined names, print areas and titles, hyperlinks, data validation,
  conditional formatting, page setup, headers and footers, protection.
- **M4:** rich text, notes, pictures, tables.
- **M5:** the list export helper, the benchmark and this release.

[`docs/xlsx-writer.md`](docs/xlsx-writer.md) has the full list, the rules the
writer enforces and the port map.

## Warnings and locales

Data the writer has to change to store it (text with characters XML forbids, a
sheet name Excel refuses, a date outside Excel's range) is repaired and
reported, not thrown. `close()` returns the warnings, one per sheet and kind,
with the first cells affected. A message comes in English, German or Turkish.

```dart
final XlsxWriter book = XlsxWriter();
book.addSheet('Notes').row(<Object?>['bad\u0001text']);
for (final XlsxWarning warning in book.close().warnings) {
  print(warning.message(OfficeLocale.tr));
}
```

A programmer error is thrown instead: `ArgumentError` naming the field,
`StateError` for a call out of order and `XlsxLimitError` past an Excel limit.
Those messages are in English only.

## The web, isolates and streaming

The library is web-safe: the tests run on the VM and in Chrome. Every call is
synchronous, so there is no `async` API; an `async` wrapper would not move the
work off your thread. To keep a user interface responsive, run the writer in
an isolate (`Isolate.run`) or a web worker and send the bytes back, and run
the reader there too and send the values back.

`XlsxStreamWriter` sends the file to a sink instead of returning it. Each
finished sheet is compressed and sent to the sink at once, but the open sheet
is still held in memory, so the saving shows across many sheets, not within
one large sheet (see "Reading the figures" in
[`docs/benchmark.md`](docs/benchmark.md)):

```dart
final BytesBuilder file = BytesBuilder(copy: false);
final XlsxStreamWriter book = XlsxStreamWriter(
  ByteConversionSink.withCallback(file.add),
);
final XlsxSheetWriter sheet = book.addSheet('Rows');
for (int i = 0; i < 1000; i++) {
  sheet.row(<Object?>[i, 'row $i']);
}
final List<XlsxWarning> warnings = book.close();
```

The figures for 100,000 rows of 12 columns are in
[`docs/benchmark.md`](docs/benchmark.md). On the machine measured, writing
them took about 1.5 s on the VM and 3.1 s in Chrome, and reading them back
2.7 s on the VM and 3.3 s in Chrome: reading is slower than writing on the
VM, and parsing the sheet XML, not unzipping it, takes most of that time.

A small upload can still cost a lot to read. The reader's default limits let
a file of about 2 MB expand to 256 MiB of XML in its largest single sheet;
reading such a sheet took about 19 s and lifted the browser's heap by about
1 GB ("Worst case" in [`docs/benchmark.md`](docs/benchmark.md)). That is one
sheet: the shared strings part may be as large and is held while a sheet is
read, and a workbook may hold several such sheets, up to `maxTotalBytes`
(1 GiB) of XML in all, each costing as much to read again. If you read
uploads in a browser, run the reader in a web worker, and if your uploads
are small, pass `XlsxReadLimits(maxEntryBytes: ..., maxTotalBytes: ...)`
with lower bounds: time and memory follow the size of the XML.

## How files are verified

- Every generated part is checked for well-formed XML and for the package
  rules by the tests.
- CI validates every fixture with the Open XML SDK against the Microsoft 365
  schemas, and compares LibreOffice's reading of each with the expected
  values.
- Neither is Excel, so the owner opens each writer milestone's fixtures in
  Excel and records the result in
  [`docs/excel-checks.md`](docs/excel-checks.md).
- The reader reads every fixture back to what the writer stored, and reads
  packages shaped like those of LibreOffice, Google Sheets, the .NET Open XML
  SDK and an ERP export. CI also has LibreOffice re-save every fixture as
  XLSX and reads that file back against the expected values.
- Hostile files are tested per limit and per kind of damage, and a seeded
  fuzz test mutates the fixtures and producer packages and requires the
  reader to throw nothing but `XlsxReadException`.
- DOCX is held to the same bar: CI validates the documents with the Open XML
  SDK, compares LibreOffice's text export and re-save with the expected text,
  and round-trips them (and the owner's Word for Mac files) through the model;
  the owner opens them in Word
  ([`docs/word-checks.md`](docs/word-checks.md)).
- Files saved by Excel and Google Sheets themselves, with values the owner
  confirms, are still pending.
- Part contents are byte-identical on every platform. The ZIP bytes are
  identical only on one platform, because compression can differ.

## Limits

- XLSX is complete; DOCX is complete for phase 4 (paragraphs, text, formatting,
  styles, lists, tables, sections, headers, footers, fields, inline pictures,
  hyperlinks, bookmarks, properties, `DocxListExport` and `DocxTemplate`),
  for its charts (C3: read, added inline, replaced, resized and removed) and
  for its content controls (D7: read, edited, six kinds created, and filled by
  a template; one around a table row or cell is kept as written);
  floating pictures, notes and comments are kept as written but not typed (a
  template fill swaps the image of a floating picture placeholder). The writer
  writes no charts, pivot tables, macros or encryption.
- The reader reads values, formulas, number formats and merged ranges; it
  reads no other styles, notes, pictures or tables, and does not calculate
  formulas. It refuses Strict OOXML, `.xlsb`, legacy `.xls` and encrypted
  files with an `XlsxReadException`.
- The reader gives a cell's value and its number format code, not the text
  Excel shows (`00123`, `28.10.2026`); `NumberFormatter` turns the two
  into that text. It ships three regions; a language tag it does not
  ship (French `[$-40C]`) shows the region's names, with a warning.
- Uploads are untrusted: the reader stops at the `XlsxReadLimits` it is given
  (by default, for example, 256 MiB per inflated part and a compression ratio
  of 1,000). Lower them for small uploads (see above).
- Sheet protection and workbook protection use Excel's legacy password hash.
  It keeps honest users out; it is not security.
- Nothing is measured, so column widths come from you. A pure-Dart writer has
  no font metrics.
- Excel's own limits apply and throw `XlsxLimitError` (`XlsxLimits`). Text
  past 32,767 characters is cut with a warning.
- A `DateTime` is cut to whole seconds. To keep milliseconds, write the serial
  as a `double` with an `ss.000` number format.

## Licence

Apache License 2.0, see [`LICENSE`](LICENSE). Parts are ported from
`quds_office_engine` (MIT); its licence text is kept in [`NOTICE`](NOTICE).
