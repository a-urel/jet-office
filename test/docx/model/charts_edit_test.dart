// Tests editing charts in documents (C3, decision 0028, plan P3): adding an
// inline chart with its embedded workbook (`DocxParagraphCharts.addChart`), in
// the body, a cell, a header and a footer; replacing a chart
// (`DocxRunCharts.replaceChartAt`), its embedded data rewritten in place or a
// new workbook written with `chartDataReplaced`; resizing (`resizeChartAt`)
// and removing (`removeChartAt`) one; the parts, relationships, content types
// and drawing ids each save gives and takes back (D5 Ruling A). They build
// documents in memory, so they run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, editsOf;
import 'package:jet_office/src/docx/model/run_content.dart' show docxChartIds;
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/office_charts/embedded_workbook.dart';
import 'package:jet_office/src/opc/change_log.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import '../../xlsx/read/support/zip_builder.dart';
import '../support/docx_builder.dart' show packageRelsNs;

const String _packageType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/'
    'package';

ChartSeries _series(String name, List<Object?> categories, List<double?> v) =>
    ChartSeries(
      name: ChartData<String>(values: <String?>[name]),
      categories: ChartData<Object>(values: categories),
      values: ChartData<double>(values: v),
    );

/// A column chart of North and South over the categories a, b and c.
Chart _columns({List<double?> north = const <double?>[1, 2, 3]}) => Chart(
  kind: ChartKind.column,
  series: <ChartSeries>[
    _series('North', const <Object?>['a', 'b', 'c'], north),
    _series('South', const <Object?>['a', 'b', 'c'], const <double?>[4, 5, 6]),
  ],
);

/// A column chart of North and South over the categories a and b.
Chart _shorter() => Chart(
  kind: ChartKind.column,
  series: <ChartSeries>[
    _series('North', const <Object?>['a', 'b'], const <double?>[7, 8]),
    _series('South', const <Object?>['a', 'b'], const <double?>[9, 10]),
  ],
);

/// A pie of one series over x and y.
Chart _pie() => Chart(
  kind: ChartKind.pie,
  series: <ChartSeries>[
    _series('Share', const <Object?>['x', 'y'], const <double?>[30, 70]),
  ],
);

Map<String, Uint8List> _entries(Uint8List bytes) => readXlsxBytes(bytes);

String _text(Uint8List bytes, String part) =>
    utf8.decode(_entries(bytes)[part]!);

/// [docx] with its entry [name] set to [bytes] (added when missing).
Uint8List _withEntry(Uint8List docx, String name, List<int> bytes) =>
    buildZip(<String, List<int>>{..._entries(docx), name: bytes});

/// [docx] without the entry [name].
Uint8List _withoutEntry(Uint8List docx, String name) =>
    buildZip(<String, List<int>>{..._entries(docx)}..remove(name));

/// Every chart drawing of [blocks], cells included, in document order.
List<DocxChartDrawing> _charts(List<DocxBlock> blocks) => <DocxChartDrawing>[
  for (final DocxBlock block in blocks)
    ...switch (block) {
      DocxParagraph() => <DocxChartDrawing>[
        for (final DocxRun run in block.inlines.whereType<DocxRun>())
          ...run.content.whereType<DocxChartDrawing>(),
      ],
      DocxTable() => <DocxChartDrawing>[
        for (final DocxTableRow row in block.rows)
          for (final DocxTableCell cell in row.cells) ..._charts(cell.blocks),
      ],
      _ => const <DocxChartDrawing>[],
    },
];

/// The run of [doc]'s body that holds its first chart, and the chart's
/// index in it.
({DocxRun run, int index}) _chartRun(DocxDocument doc) {
  for (final DocxBlock block in doc.body.blocks) {
    if (block is! DocxParagraph) continue;
    for (final DocxRun run in block.inlines.whereType<DocxRun>()) {
      final int i = run.content.indexWhere(
        (DocxRunContent c) => c is DocxChartDrawing,
      );
      if (i >= 0) return (run: run, index: i);
    }
  }
  throw StateError('no chart');
}

/// A document holding one chart of [chart], added to its first paragraph,
/// saved.
Uint8List _withChart([Chart? chart]) {
  final DocxDocument doc = DocxDocument();
  (doc.body.blocks.first as DocxParagraph).addChart(
    DocxChart(chart ?? _columns()),
  );
  return doc.save().bytes;
}

/// The targets of the package relationships of `word/charts/chart1.xml` in
/// [docx].
List<String> _packageRelationships(Uint8List docx) => <String>[
  for (final RegExpMatch m in RegExp(
    r'<Relationship [^>]*Type="([^"]*)"[^>]*Target="([^"]*)"',
  ).allMatches(_text(docx, 'word/charts/_rels/chart1.xml.rels')))
    if (m[1] == _packageType) m[2]!,
];

/// The one sheet of the embedded workbook [bytes].
XlsxSheet _sheetOf(Uint8List bytes) => XlsxWorkbook.open(bytes).sheets.first;

Object? _value(XlsxSheet sheet, int row, int column) {
  final Object? v = sheet.cellAt(row, column)?.value;
  return v is XlsxDecimal ? double.parse(v.digits) : v;
}

void main() {
  group('addChart', () {
    test('in the body: the part, its embedded workbook, relationships and '
        'content types; reads back typed, bound to the embedded sheet', () {
      final DocxDocument doc = DocxDocument();
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      final DocxChartDrawing added = p.addChart(DocxChart(_columns()));
      final Chart bound = embeddedChartWorkbook(_columns()).chart;
      expect(added.floating, isFalse);
      expect(added.widthPt, 432);
      expect(added.heightPt, 252);
      expect(added.name, '');
      expect(added.view, bound);
      expect(added.typed, DocxChart(bound));
      final Uint8List bytes = doc.save().bytes;
      final Map<String, Uint8List> entries = _entries(bytes);
      expect(
        entries.keys,
        containsAll(<String>[
          'word/charts/chart1.xml',
          'word/charts/_rels/chart1.xml.rels',
          'word/embeddings/Microsoft_Excel_Worksheet.xlsx',
        ]),
      );
      final String rels = _text(bytes, 'word/charts/_rels/chart1.xml.rels');
      expect(rels, contains('Id="rId1"'));
      expect(rels, contains('Type="$_packageType"'));
      expect(
        rels,
        contains('Target="../embeddings/Microsoft_Excel_Worksheet.xlsx"'),
      );
      final String types = _text(bytes, '[Content_Types].xml');
      expect(
        types,
        contains(
          '<Override PartName="/word/charts/chart1.xml" '
          'ContentType="$drawingChartContentType"/>',
        ),
      );
      expect(types, contains('Extension="xlsx"'));
      expect(
        _text(bytes, 'word/_rels/document.xml.rels'),
        contains('Target="charts/chart1.xml"'),
      );
      final String main = _text(bytes, 'word/document.xml');
      expect(main, contains('<wp:inline'));
      expect(main, contains('<wp:extent cx="5486400" cy="3200400"/>'));
      expect(main, contains('name="Chart 1"'));
      // Word's form: c:externalData ends the part, with no c:printSettings
      // (the owner's chart_reference.docx).
      expect(
        _text(bytes, 'word/charts/chart1.xml'),
        endsWith(
          '<c:externalData r:id="rId1"><c:autoUpdate val="0"/>'
          '</c:externalData></c:chartSpace>',
        ),
      );

      final DocxDocument back = DocxDocument.open(bytes);
      final DocxChartDrawing read = _charts(back.body.blocks).single;
      expect(read.name, 'Chart 1');
      expect(read.floating, isFalse);
      expect(read.typed?.chart, bound);
      expect(read.typed?.widthPt, 432);
      expect(back.warnings, isEmpty);
      final XlsxSheet sheet = _sheetOf(
        entries['word/embeddings/Microsoft_Excel_Worksheet.xlsx']!,
      );
      expect(sheet.name, 'Sheet1');
      expect(_value(sheet, 0, 1), 'North');
      expect(_value(sheet, 3, 2), 6.0);
    });

    test('in a cell, a header and a footer: each part relates its chart', () {
      final DocxDocument doc = DocxDocument();
      final DocxTable table = doc.body.addTable(columns: 1);
      table.addRow(<String?>[null]);
      (table.rows.first.cells.first.blocks.first as DocxParagraph).addChart(
        DocxChart(_columns()),
      );
      doc.body.addParagraph();
      final DocxSection section = doc.sections.single;
      section.header.addParagraph().addChart(DocxChart(_pie()));
      section.footer.addParagraph().addChart(DocxChart(_shorter()));
      final Uint8List bytes = doc.save().bytes;
      final Map<String, Uint8List> entries = _entries(bytes);
      expect(
        entries.keys.where(
          (String k) => RegExp(r'charts/chart\d\.xml$').hasMatch(k),
        ),
        hasLength(3),
      );
      expect(
        entries.keys.where((String k) => k.startsWith('word/embeddings/')),
        hasLength(3),
      );
      expect(
        _text(bytes, 'word/_rels/document.xml.rels'),
        contains('relationships/chart"'),
      );
      final String headerRels = entries.keys.firstWhere(
        (String k) => k.startsWith('word/_rels/header'),
      );
      expect(utf8.decode(entries[headerRels]!), contains('charts/chart'));
      final String footerRels = entries.keys.firstWhere(
        (String k) => k.startsWith('word/_rels/footer'),
      );
      expect(utf8.decode(entries[footerRels]!), contains('charts/chart'));

      final DocxDocument back = DocxDocument.open(bytes);
      final DocxTable read = back.body.blocks.whereType<DocxTable>().single;
      expect(
        _charts(<DocxBlock>[read]).single.typed?.chart.kind,
        ChartKind.column,
      );
      final DocxSection s = back.sections.single;
      expect(_charts(s.header.blocks).single.typed?.chart.kind, ChartKind.pie);
      expect(
        _charts(s.footer.blocks).single.typed?.chart.series.first.values.values,
        <double>[7, 8],
      );
      expect(back.warnings, isEmpty);
    });

    test('two charts take parts 1 and 2 and two embedded workbooks', () {
      final DocxDocument doc = DocxDocument();
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      p.addChart(DocxChart(_columns()));
      p.addChart(DocxChart(_pie(), name: 'Pasta', description: 'Shares'));
      final Uint8List bytes = doc.save().bytes;
      final Map<String, Uint8List> entries = _entries(bytes);
      expect(entries, contains('word/charts/chart2.xml'));
      expect(
        entries,
        contains('word/embeddings/Microsoft_Excel_Worksheet.xlsx'),
      );
      expect(
        entries,
        contains('word/embeddings/Microsoft_Excel_Worksheet1.xlsx'),
      );
      expect(
        _text(bytes, 'word/charts/_rels/chart2.xml.rels'),
        contains('Microsoft_Excel_Worksheet1.xlsx'),
      );
      final List<DocxChartDrawing> read = _charts(
        DocxDocument.open(bytes).body.blocks,
      );
      expect(read.map((DocxChartDrawing c) => c.name), <String>[
        'Chart 1',
        'Pasta',
      ]);
      expect(read.last.description, 'Shares');
      expect(read.last.typed?.chart.kind, ChartKind.pie);
    });

    test('a bad name, size or kind throws before anything changes', () {
      final Uint8List input = DocxDocument().save().bytes;
      final DocxDocument doc = DocxDocument.open(input);
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      expect(
        () => p.addChart(DocxChart(_columns(), name: 'a\u0001')),
        throwsArgumentError,
      );
      expect(
        () => p.addChart(DocxChart(_columns(), description: '\uFFFE')),
        throwsArgumentError,
      );
      expect(
        () => p.addChart(DocxChart(_columns(), widthPt: 0)),
        throwsRangeError,
      );
      expect(
        () => p.addChart(DocxChart(_columns(), heightPt: 1585)),
        throwsRangeError,
      );
      expect(
        () => p.addChart(DocxChart(_columns(), widthPt: double.nan)),
        throwsRangeError,
      );
      expect(
        () => p.addChart(
          DocxChart(
            Chart(kind: ChartKind.sparkline, series: const <ChartSeries>[]),
          ),
        ),
        throwsArgumentError,
      );
      expect(p.inlines, isEmpty);
      expect(changeLogOf(doc).hasChanges, isFalse);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('save, save gives the same bytes; undo leaves the first file', () {
      // The footer is there before: undoing a footer's creation keeps its
      // part, which is not a chart's to take back.
      final DocxDocument blank = DocxDocument();
      blank.sections.single.footer.addParagraph();
      final DocxDocument doc = DocxDocument.open(blank.save().bytes);
      final Uint8List first = doc.save().bytes;
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      final DocxParagraph f =
          doc.sections.single.footer.blocks.first as DocxParagraph;
      final ChangeSet set = editsOf(doc).transaction(() {
        p.addChart(DocxChart(_columns()));
        f.addChart(DocxChart(_pie()));
      });
      final Uint8List added = doc.save().bytes;
      expect(doc.save().bytes, added);
      changeLogOf(doc).revertSet(set);
      final Uint8List undone = doc.save().bytes;
      expect(
        _entries(undone).keys.where(
          (String k) => k.contains('charts/') || k.contains('embeddings/'),
        ),
        isEmpty,
      );
      expect(_text(undone, '[Content_Types].xml'), isNot(contains('xlsx')));
      expect(comparePackages(first, undone), isEmpty);
      changeLogOf(doc).reapplySet(set);
      expect(doc.save().bytes, added);
    });

    test('a chart in a paragraph of no document saves once it is placed', () {
      final DocxParagraph p = DocxParagraph();
      final DocxChartDrawing chart = p.addChart(DocxChart(_columns()));
      expect(chart.view, embeddedChartWorkbook(_columns()).chart);
      final DocxDocument doc = DocxDocument();
      doc.body.insertBlock(0, p);
      final Uint8List bytes = doc.save().bytes;
      expect(_entries(bytes), contains('word/charts/chart1.xml'));
      expect(
        _charts(DocxDocument.open(bytes).body.blocks).single.typed?.chart,
        embeddedChartWorkbook(_columns()).chart,
      );
    });

    test('a value that is not finite is left out and warned at each save', () {
      final DocxDocument doc = DocxDocument();
      (doc.body.blocks.first as DocxParagraph).addChart(
        DocxChart(
          _columns(north: const <double?>[1, double.infinity, 3]),
          name: 'Sales',
        ),
      );
      final List<DocxWarning> warnings = doc.save().warnings;
      expect(
        warnings.map((DocxWarning w) => w.code),
        contains(DocxWarningCode.chartValueOmitted),
      );
      expect(
        doc.save().warnings.map((DocxWarning w) => '$w'),
        warnings.map((DocxWarning w) => '$w'),
      );
    });

    test('chartValueOmitted names the chart, a removed character warns', () {
      final DocxDocument doc = DocxDocument();
      final ChartSeries odd = ChartSeries(
        name: ChartData<String>(values: <String?>['N\u0002']),
        categories: ChartData<Object>(values: <Object?>['a']),
        values: ChartData<double>(values: <double?>[double.nan]),
      );
      (doc.body.blocks.first as DocxParagraph).addChart(
        DocxChart(
          Chart(kind: ChartKind.column, series: <ChartSeries>[odd]),
          name: 'Plan',
        ),
      );
      final List<DocxWarning> warnings = doc.save().warnings;
      final DocxWarning omitted = warnings.singleWhere(
        (DocxWarning w) => w.code == DocxWarningCode.chartValueOmitted,
      );
      expect(omitted.detail, 'Plan');
      expect(omitted.part, '/word/document.xml');
      expect(
        warnings.where(
          (DocxWarning w) =>
              w.code == DocxWarningCode.invalidCharactersRemoved &&
              w.detail == 'Plan',
        ),
        hasLength(1),
      );
    });
  });

  group('replaceChartAt', () {
    test('a read chart whose relationships part cannot be read is written '
        'to a new part; the read one stays as it was', () {
      const String rels = 'word/charts/_rels/chart1.xml.rels';
      final Uint8List input = _withEntry(
        _withChart(),
        rels,
        utf8.encode('<Relati'),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.replaceChartAt(at.index, _pie());
      final Uint8List bytes = doc.save().bytes;
      final Map<String, Uint8List> saved = _entries(bytes);
      expect(saved[rels], utf8.encode('<Relati'));
      expect(
        saved['word/charts/chart1.xml'],
        _entries(input)['word/charts/chart1.xml'],
      );
      expect(saved.keys, contains('word/charts/chart2.xml'));
      final DocxChartDrawing read = _charts(
        DocxDocument.open(bytes).body.blocks,
      ).single;
      expect(read.typed?.chart.kind, ChartKind.pie);
    });

    test('a read typed chart keeps its drawing, relationship, part, language, '
        'ids and automatic title; the data is rewritten in place', () {
      final DocxDocument added = DocxDocument();
      (added.body.blocks.first as DocxParagraph).addChart(
        DocxChart(_columns(), language: 'tr-TR', autoTitle: true),
      );
      final Uint8List input = added.save().bytes;
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      final DocxChartDrawing before =
          at.run.content[at.index] as DocxChartDrawing;
      final DocxChart typed = before.typed!;
      final DocxChartDrawing after = at.run.replaceChartAt(
        at.index,
        _columns(north: const <double?>[10, 20, 30]),
      );
      expect(at.run.content[at.index], same(after));
      expect(after.name, 'Chart 1');
      expect(after.view?.series.first.values.values, <double>[10, 20, 30]);
      final Uint8List bytes = doc.save().bytes;
      expect(doc.warnings, isEmpty);
      final List<String> differences = comparePackages(input, bytes);
      expect(
        differences.every(
          (String d) =>
              d.contains('word/charts/chart1.xml') ||
              d.contains('word/document.xml') ||
              d.contains('Microsoft_Excel_Worksheet.xlsx'),
        ),
        isTrue,
        reason: differences.join('\n'),
      );
      final DocxChartDrawing read = _charts(
        DocxDocument.open(bytes).body.blocks,
      ).single;
      final DocxChart back = read.typed!;
      expect(back.language, 'tr-TR');
      expect(back.autoTitle, isTrue);
      expect(docxChartIds(back), docxChartIds(typed));
      expect(back.chart.series.first.values.values, <double>[10, 20, 30]);
      expect(
        back.chart.series.first.values.reference,
        typed.chart.series.first.values.reference,
      );
      final XlsxSheet sheet = _sheetOf(
        _entries(bytes)['word/embeddings/Microsoft_Excel_Worksheet.xlsx']!,
      );
      expect(_value(sheet, 1, 1), 10.0);
      expect(_value(sheet, 3, 2), 6.0);
    });

    test('other sheets and cells stay; a shrinking block is cleared and its '
        'table resized', () {
      final Uint8List base = _withChart();
      const String name = 'word/embeddings/Microsoft_Excel_Worksheet.xlsx';
      final XlsxWorkbook book = XlsxWorkbook.open(_entries(base)[name]!);
      book.sheets.first.setCell(9, 5, 'kept');
      book.addSheet('Notes').setCell(0, 0, 'note');
      final DocxDocument doc = DocxDocument.open(
        _withEntry(base, name, book.save().bytes),
      );
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.replaceChartAt(at.index, _shorter());
      final Uint8List bytes = doc.save().bytes;
      expect(doc.warnings, isEmpty);
      final XlsxWorkbook out = XlsxWorkbook.open(_entries(bytes)[name]!);
      final XlsxSheet sheet = out.sheets.first;
      expect(_value(sheet, 9, 5), 'kept');
      expect(_value(out.sheet('Notes'), 0, 0), 'note');
      expect(_value(sheet, 1, 1), 7.0);
      expect(_value(sheet, 2, 2), 10.0);
      expect(sheet.cellAt(3, 0), isNull);
      expect(sheet.cellAt(3, 1), isNull);
      expect(sheet.cellAt(3, 2), isNull);
      expect(sheet.tables.single.range, const XlsxRange(0, 0, 2, 2));
    });

    test('a part without an embedded workbook gets a new one and warns '
        'chartDataReplaced at each save, gone after undo', () {
      final Uint8List base = _withChart();
      final Uint8List input = _withoutEntry(
        base,
        'word/embeddings/Microsoft_Excel_Worksheet.xlsx',
      );
      final DocxDocument doc = DocxDocument.open(input);
      // The body loaded first: loading it parses the main part's
      // relationships, which moves them in the ZIP's order.
      final ({DocxRun run, int index}) at = _chartRun(doc);
      final Uint8List first = doc.save().bytes;
      final ChangeSet set = editsOf(
        doc,
      ).transaction(() => at.run.replaceChartAt(at.index, _pie()));
      final DocxResult saved = doc.save();
      final DocxWarning warning = saved.warnings.singleWhere(
        (DocxWarning w) => w.code == DocxWarningCode.chartDataReplaced,
      );
      expect(warning.part, '/word/document.xml');
      expect(warning.detail, 'Chart 1');
      expect(
        doc.save().warnings.where(
          (DocxWarning w) => w.code == DocxWarningCode.chartDataReplaced,
        ),
        hasLength(1),
      );
      expect(doc.save().bytes, saved.bytes);
      final Map<String, Uint8List> entries = _entries(saved.bytes);
      final String newName = entries.keys.singleWhere(
        (String k) => k.startsWith('word/embeddings/'),
      );
      expect(_value(_sheetOf(entries[newName]!), 0, 1), 'Share');
      final DocxChartDrawing read = _charts(
        DocxDocument.open(saved.bytes).body.blocks,
      ).single;
      expect(read.typed?.chart.kind, ChartKind.pie);
      changeLogOf(doc).revertSet(set);
      final DocxResult undone = doc.save();
      expect(
        undone.warnings.where(
          (DocxWarning w) => w.code == DocxWarningCode.chartDataReplaced,
        ),
        isEmpty,
      );
      expect(comparePackages(first, undone.bytes), isEmpty);
      expect(undone.bytes, first);
      changeLogOf(doc).reapplySet(set);
      expect(comparePackages(saved.bytes, doc.save().bytes), isEmpty);
      expect(doc.save().bytes, saved.bytes);
    });

    test(
      'an embedded workbook that does not read gets a new one, no throw',
      () {
        final Uint8List input = _withEntry(
          _withChart(),
          'word/embeddings/Microsoft_Excel_Worksheet.xlsx',
          utf8.encode('not a zip'),
        );
        final DocxDocument doc = DocxDocument.open(input);
        final ({DocxRun run, int index}) at = _chartRun(doc);
        at.run.replaceChartAt(at.index, _shorter());
        final DocxResult saved = doc.save();
        expect(
          saved.warnings.map((DocxWarning w) => w.code),
          contains(DocxWarningCode.chartDataReplaced),
        );
        // The old part stays in the package (Ruling 9).
        expect(
          _entries(
            saved.bytes,
          )['word/embeddings/Microsoft_Excel_Worksheet.xlsx'],
          utf8.encode('not a zip'),
        );
        expect(
          _entries(
            saved.bytes,
          ).keys.where((String k) => k.startsWith('word/embeddings/')),
          hasLength(2),
        );
        expect(_packageRelationships(saved.bytes), hasLength(1));
      },
    );

    test('a template copy replaced by another column count has one package '
        'relationship', () {
      final DocxDocument template = DocxDocument();
      final DocxParagraph first = template.body.blocks.first as DocxParagraph;
      first.addRun('{{#a}}');
      template.body.addParagraph().addChart(DocxChart(_columns()));
      template.body.addParagraph('{{/a}}');
      final Uint8List filled = DocxTemplate(template.save().bytes).fill(
        <String, Object?>{
          'a': <Object?>[<String, Object?>{}, <String, Object?>{}],
        },
      ).bytes;
      final DocxDocument doc = DocxDocument.open(filled);
      final List<DocxChartDrawing> charts = _charts(doc.body.blocks);
      expect(charts, hasLength(2));
      for (final DocxBlock block in doc.body.blocks) {
        if (block is! DocxParagraph) continue;
        for (final DocxRun run in block.inlines.whereType<DocxRun>()) {
          final int i = run.content.indexWhere(
            (DocxRunContent c) => c is DocxChartDrawing,
          );
          if (i >= 0) run.replaceChartAt(i, _pie());
        }
      }
      final Map<String, Uint8List> saved = _entries(doc.save().bytes);
      for (final String name in saved.keys.where(
        (String k) => k.startsWith('word/charts/_rels/'),
      )) {
        final int count = RegExp(
          'Type="$_packageType"',
        ).allMatches(utf8.decode(saved[name]!)).length;
        expect(count, 1, reason: name);
      }
    });

    test('a new workbook for another column count takes the place of the '
        "read one's relationship: one package relationship, the read part "
        'kept', () {
      final Uint8List input = _withChart();
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.replaceChartAt(at.index, _pie());
      final DocxResult saved = doc.save();
      expect(
        saved.warnings.map((DocxWarning w) => w.code),
        contains(DocxWarningCode.chartDataReplaced),
      );
      final List<String> targets = _packageRelationships(saved.bytes);
      expect(targets, hasLength(1));
      expect(targets.single, isNot(contains('Worksheet.xlsx')));
      expect(
        _entries(saved.bytes)['word/embeddings/Microsoft_Excel_Worksheet.xlsx'],
        _entries(input)['word/embeddings/Microsoft_Excel_Worksheet.xlsx'],
      );
      final DocxChartDrawing read = _charts(
        DocxDocument.open(saved.bytes).body.blocks,
      ).single;
      expect(read.typed?.chart.kind, ChartKind.pie);
    });

    test('a linked workbook gets a new embedded one', () {
      final Uint8List input = _withEntry(
        _withoutEntry(
          _withChart(),
          'word/embeddings/Microsoft_Excel_Worksheet.xlsx',
        ),
        'word/charts/_rels/chart1.xml.rels',
        utf8.encode(
          '<Relationships xmlns="$packageRelsNs"><Relationship Id="rId1" '
          'Type="http://schemas.openxmlformats.org/officeDocument/2006/'
          'relationships/oleObject" Target="file:///C:/data.xlsx" '
          'TargetMode="External"/></Relationships>',
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.replaceChartAt(at.index, _pie());
      final DocxResult saved = doc.save();
      expect(
        saved.warnings.map((DocxWarning w) => w.code),
        contains(DocxWarningCode.chartDataReplaced),
      );
      final String rels = _text(
        saved.bytes,
        'word/charts/_rels/chart1.xml.rels',
      );
      expect(rels, contains('file:///C:/data.xlsx'));
      expect(rels, contains('Microsoft_Excel_Worksheet.xlsx'));
    });

    test(
      'style and colours are kept for the same kind, dropped for another',
      () {
        final Uint8List base = _withChart();
        const String styleType =
            'http://schemas.microsoft.com/office/2011/relationships/chartStyle';
        const String colorType =
            'http://schemas.microsoft.com/office/2011/relationships/'
            'chartColorStyle';
        Uint8List input = _withEntry(
          base,
          'word/charts/_rels/chart1.xml.rels',
          utf8.encode(
            '<Relationships xmlns="$packageRelsNs">'
            '<Relationship Id="rId1" Type="$_packageType" '
            'Target="../embeddings/Microsoft_Excel_Worksheet.xlsx"/>'
            '<Relationship Id="rId2" Type="$styleType" Target="style1.xml"/>'
            '<Relationship Id="rId3" Type="$colorType" Target="colors1.xml"/>'
            '</Relationships>',
          ),
        );
        input = _withEntry(
          input,
          'word/charts/style1.xml',
          utf8.encode('<cs/>'),
        );
        input = _withEntry(
          input,
          'word/charts/colors1.xml',
          utf8.encode('<c/>'),
        );
        final DocxDocument same = DocxDocument.open(input);
        final ({DocxRun run, int index}) a = _chartRun(same);
        a.run.replaceChartAt(a.index, _shorter());
        final Uint8List kept = same.save().bytes;
        expect(
          _text(kept, 'word/charts/_rels/chart1.xml.rels'),
          allOf(contains('style1.xml'), contains('colors1.xml')),
        );
        final DocxDocument other = DocxDocument.open(input);
        final ({DocxRun run, int index}) b = _chartRun(other);
        b.run.replaceChartAt(b.index, _pie());
        final Uint8List dropped = other.save().bytes;
        expect(
          _text(dropped, 'word/charts/_rels/chart1.xml.rels'),
          isNot(anyOf(contains('style1.xml'), contains('colors1.xml'))),
        );
        expect(_entries(dropped), isNot(contains('word/charts/style1.xml')));
        // Taken back after the save.
        expect(other.save().bytes, dropped);
        expect(comparePackages(input, same.save().bytes), isNotEmpty);
      },
    );

    test("a read typed part keeps Excel's print settings when it has "
        'them', () {
      final Uint8List base = _withChart();
      const String printSettings =
          '<c:printSettings><c:headerFooter/><c:pageMargins b="0.75" '
          'l="0.7" r="0.7" t="0.75" header="0.3" footer="0.3"/>'
          '<c:pageSetup/></c:printSettings>';
      final Uint8List input = _withEntry(
        base,
        'word/charts/chart1.xml',
        utf8.encode(
          _text(
            base,
            'word/charts/chart1.xml',
          ).replaceFirst('</c:chartSpace>', '$printSettings</c:chartSpace>'),
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      expect((at.run.content[at.index] as DocxChartDrawing).typed, isNotNull);
      at.run.replaceChartAt(
        at.index,
        _columns(north: const <double?>[7, 8, 9]),
      );
      expect(
        _text(doc.save().bytes, 'word/charts/chart1.xml'),
        endsWith('$printSettings</c:chartSpace>'),
      );
    });

    test("a replace keeps a line's labels without a position where the part "
        'names none, and else names it above', () {
      const String above = '<c:dLblPos val="t"/>';
      final Chart line = _columns().copyWith(
        kind: ChartKind.line,
        dataLabels: const ChartDataLabels(visible: true),
      );
      final Uint8List base = _withChart(line);
      final String part = _text(base, 'word/charts/chart1.xml');
      expect(part, contains(above));
      for (final (Chart? between, String position, bool named)
          in <(Chart?, String, bool)>[
            (null, '', false),
            (null, above, true),
            (null, '<c:dLblPos val="r"/>', true),
            // Two replaces before one save: the second starts from the first.
            (line.copyWith(title: const ChartTitle(text: 'Yeni')), '', false),
            (line.copyWith(dataLabels: const ChartDataLabels()), '', true),
            (line.copyWith(kind: ChartKind.column), '', true),
          ]) {
        final DocxDocument doc = DocxDocument.open(
          _withEntry(
            base,
            'word/charts/chart1.xml',
            utf8.encode(part.replaceAll(above, position)),
          ),
        );
        final ({DocxRun run, int index}) at = _chartRun(doc);
        if (between != null) at.run.replaceChartAt(at.index, between);
        at.run.replaceChartAt(
          at.index,
          line.copyWith(title: const ChartTitle(text: 'Son')),
        );
        final Uint8List saved = doc.save().bytes;
        final String xml = _text(saved, 'word/charts/chart1.xml');
        expect(xml, contains('Son'));
        expect(
          'c:dLblPos'.allMatches(xml),
          hasLength(named ? above.allMatches(part).length : 0),
          reason: '$position $between',
        );
        expect(xml.contains(above), named);
        expect(
          _charts(DocxDocument.open(saved).body.blocks).single.typed,
          isNotNull,
        );
      }
    });

    test('a part that reads as a view only gets the ids of its number', () {
      final Uint8List base = _withChart();
      final Uint8List input = _withEntry(
        base,
        'word/charts/chart1.xml',
        utf8.encode(
          _text(base, 'word/charts/chart1.xml').replaceFirst(
            '<c:roundedCorners val="0"/>',
            '<c:roundedCorners val="0"/><!-- -->',
          ),
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.replaceChartAt(at.index, _pie());
      final Uint8List bytes = doc.save().bytes;
      final DocxChart back = _charts(
        DocxDocument.open(bytes).body.blocks,
      ).single.typed!;
      expect(back.chart.kind, ChartKind.pie);
      expect(back.language, 'en-US');
      expect(
        _text(bytes, 'word/charts/chart1.xml'),
        isNot(contains('<c:printSettings>')),
      );
      expect(docxChartIds(back)?.series, <String>[
        '{00000000-00C1-0000-0001-000000000000}',
      ]);
    });

    test('an equal chart is no edit; a bad index or a run of no paragraph '
        'throws', () {
      final DocxDocument doc = DocxDocument.open(_withChart());
      final ({DocxRun run, int index}) at = _chartRun(doc);
      final DocxChartDrawing chart =
          at.run.content[at.index] as DocxChartDrawing;
      expect(at.run.replaceChartAt(at.index, chart.typed!.chart), same(chart));
      expect(changeLogOf(doc).hasChanges, isFalse);
      expect(() => at.run.replaceChartAt(5, _pie()), throwsRangeError);
      final DocxRun text = DocxRun('x');
      expect(() => text.replaceChartAt(0, _pie()), throwsArgumentError);
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      p.removeInlineAt(p.inlines.indexOf(at.run));
      expect(() => at.run.replaceChartAt(at.index, _pie()), throwsStateError);
    });

    test('an added chart is rebuilt; undo and redo give the same bytes', () {
      final DocxDocument doc = DocxDocument();
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      p.addChart(DocxChart(_columns(), name: 'Mine'));
      final Uint8List first = doc.save().bytes;
      final DocxRun run = p.inlines.whereType<DocxRun>().single;
      final ChangeSet set = editsOf(
        doc,
      ).transaction(() => run.replaceChartAt(0, _pie()));
      final DocxChartDrawing now = run.content.single as DocxChartDrawing;
      expect(now.name, 'Mine');
      expect(now.typed?.chart, embeddedChartWorkbook(_pie()).chart);
      final Uint8List replaced = doc.save().bytes;
      expect(doc.warnings, isEmpty);
      changeLogOf(doc).revertSet(set);
      expect(doc.save().bytes, first);
      changeLogOf(doc).reapplySet(set);
      expect(doc.save().bytes, replaced);
    });
  });

  group('resizeChartAt', () {
    test('an inline chart takes the new extent, and nothing else', () {
      final Uint8List input = _withChart();
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      final ChangeSet set = editsOf(doc).transaction(
        () => at.run.resizeChartAt(at.index, widthPt: 300, heightPt: 200),
      );
      final DocxChartDrawing now = at.run.content[at.index] as DocxChartDrawing;
      expect(now.widthPt, 300);
      expect(now.heightPt, 200);
      final Uint8List bytes = doc.save().bytes;
      expect(
        _text(bytes, 'word/document.xml'),
        contains('<wp:extent cx="3810000" cy="2540000"/>'),
      );
      expect(
        comparePackages(
          input,
          bytes,
        ).every((String d) => d.contains('word/document.xml')),
        isTrue,
      );
      changeLogOf(doc).revertSet(set);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('an anchored chart keeps its place and wrapping', () {
      final Uint8List base = _withChart();
      final Uint8List input = _withEntry(
        base,
        'word/document.xml',
        utf8.encode(
          _text(base, 'word/document.xml')
              .replaceFirst(
                '<wp:inline distT="0" distB="0" distL="0" distR="0">',
                '<wp:anchor distT="0" distB="0" distL="114300" '
                    'distR="114300" simplePos="0" relativeHeight="1" '
                    'behindDoc="0" locked="0" layoutInCell="1" '
                    'allowOverlap="1"><wp:simplePos x="0" y="0"/>'
                    '<wp:positionH relativeFrom="column"><wp:posOffset>'
                    '12700</wp:posOffset></wp:positionH>'
                    '<wp:positionV relativeFrom="paragraph"><wp:posOffset>'
                    '25400</wp:posOffset></wp:positionV>',
              )
              .replaceFirst(
                '<wp:effectExtent l="0" t="0" r="0" b="0"/>',
                '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
                    '<wp:wrapSquare wrapText="bothSides"/>',
              )
              .replaceFirst('</wp:inline>', '</wp:anchor>'),
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      expect((at.run.content[at.index] as DocxChartDrawing).floating, isTrue);
      at.run.resizeChartAt(at.index, widthPt: 100, heightPt: 50);
      final String main = _text(doc.save().bytes, 'word/document.xml');
      expect(main, contains('<wp:extent cx="1270000" cy="635000"/>'));
      expect(main, contains('<wp:posOffset>12700</wp:posOffset>'));
      expect(main, contains('<wp:wrapSquare wrapText="bothSides"/>'));
    });

    test('an equal size is no edit; a bad size throws', () {
      final DocxDocument doc = DocxDocument.open(_withChart());
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.resizeChartAt(at.index, widthPt: 432, heightPt: 252);
      expect(changeLogOf(doc).hasChanges, isFalse);
      expect(
        () => at.run.resizeChartAt(at.index, widthPt: 0, heightPt: 10),
        throwsRangeError,
      );
      expect(
        () => at.run.resizeChartAt(at.index, widthPt: 10, heightPt: 1600),
        throwsRangeError,
      );
      expect(
        () => at.run.resizeChartAt(9, widthPt: 10, heightPt: 10),
        throwsRangeError,
      );
    });

    test('an added chart resized saves the new size', () {
      final DocxDocument doc = DocxDocument();
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      p.addChart(DocxChart(_columns()));
      final DocxRun run = p.inlines.whereType<DocxRun>().single;
      run.resizeChartAt(0, widthPt: 100, heightPt: 100);
      expect(
        _text(doc.save().bytes, 'word/document.xml'),
        contains('<wp:extent cx="1270000" cy="1270000"/>'),
      );
    });
  });

  group('removeChartAt', () {
    test('a read chart goes from the run; its parts stay', () {
      final Uint8List input = _withChart();
      final DocxDocument doc = DocxDocument.open(input);
      final ({DocxRun run, int index}) at = _chartRun(doc);
      at.run.removeChartAt(at.index);
      expect(at.run.content.whereType<DocxChartDrawing>(), isEmpty);
      final Map<String, Uint8List> entries = _entries(doc.save().bytes);
      expect(entries, contains('word/charts/chart1.xml'));
      expect(
        entries,
        contains('word/embeddings/Microsoft_Excel_Worksheet.xlsx'),
      );
      expect(
        utf8.decode(entries['word/document.xml']!),
        isNot(contains('c:chart')),
      );
    });

    test('an added chart leaves nothing at the next save', () {
      final Uint8List input = DocxDocument().save().bytes;
      final DocxDocument doc = DocxDocument.open(input);
      final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
      p.addChart(DocxChart(_columns()));
      doc.save();
      p.inlines.whereType<DocxRun>().single.removeChartAt(0);
      final Uint8List bytes = doc.save().bytes;
      expect(
        _entries(bytes).keys.where(
          (String k) => k.contains('charts/') || k.contains('embeddings/'),
        ),
        isEmpty,
      );
    });

    test('content that is not a chart is an ArgumentError', () {
      final DocxRun run = DocxRun('x');
      expect(() => run.removeChartAt(0), throwsArgumentError);
      expect(() => run.removeChartAt(3), throwsRangeError);
    });
  });
}
