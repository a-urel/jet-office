// Tests tool/write_j5_check.dart: the files of the owner's J5 check (E4).
// It writes files and reads the owner's folder, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/src/part_compare.dart';
import '../../tool/write_j5_check.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('j5_check'));
  tearDown(() => temp.deleteSync(recursive: true));

  List<String> relative(Iterable<String> written) => <String>[
    for (final String p in written) p.split('/j5/').last,
  ];

  /// What the charts of [doc]'s body show, in order.
  List<Chart> docxCharts(DocxDocument doc) => <Chart>[
    for (final DocxParagraph p in doc.body.blocks.whereType<DocxParagraph>())
      for (final DocxRun run in p.inlines.whereType<DocxRun>())
        for (final Object c in run.content)
          if (c is DocxChartDrawing) c.view!,
  ];

  test('writes the workbook and the document without an owner folder, '
      'and says so', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runJ5Check(
      <String>['${temp.path}/j5'],
      out: out,
      err: err,
      ownerDir: '${temp.path}/none',
    );
    expect(code, 0, reason: '$err');
    expect(relative(out.toString().trim().split('\n').take(2)), <String>[
      'j5_charts.xlsx',
      'j5_charts.docx',
    ]);
    expect(out.toString(), contains('no owner chart reference'));
    expect(Directory('${temp.path}/j5/reference').existsSync(), isFalse);
  });

  test('the document holds the workbook\'s three charts, the pie and the '
      'donut with their thresholds', () {
    final List<String> written = writeJ5Check(
      '${temp.path}/j5',
      ownerDir: '${temp.path}/none',
    );
    final XlsxWorkbook book = XlsxWorkbook.open(
      File(written[0]).readAsBytesSync(),
    );
    final List<Chart> sheet = <Chart>[
      for (final XlsxSheetChart c in book.sheet('Veri').charts) c.view!,
    ];
    final List<Chart> doc = docxCharts(
      DocxDocument.open(File(written[1]).readAsBytesSync()),
    );
    expect(doc.map((Chart c) => c.kind), <ChartKind>[
      ChartKind.pie,
      ChartKind.donut,
      ChartKind.column,
    ]);
    expect(
      doc.map((Chart c) => c.title?.text),
      sheet.map((Chart c) => c.title?.text),
    );
    // A threshold reads back as the smallest share labelled, as in the
    // workbook.
    for (final int i in <int>[0, 1]) {
      expect(doc[i].dataLabels.minShare, sheet[i].dataLabels.minShare);
      expect(doc[i].dataLabels.minShare, greaterThan(0));
    }
  });

  test("with the owner's file: the reference saved unchanged, and its pie "
      'replaced at minShare 0.2 with a chart added', () {
    const String owner = 'test/fixtures/owner/charts';
    if (!File('$owner/$referenceFile').existsSync()) {
      markTestSkipped('no owner chart reference');
      return;
    }
    final List<String> written = writeJ5Check(
      '${temp.path}/j5',
      ownerDir: owner,
    );
    expect(relative(written), <String>[
      'j5_charts.xlsx',
      'j5_charts.docx',
      'reference/$referenceFile',
      'reference/$editedFile',
    ]);
    final Uint8List input = File('$owner/$referenceFile').readAsBytesSync();
    expect(comparePackages(input, File(written[2]).readAsBytesSync()), isEmpty);

    final List<XlsxSheetChart> charts = XlsxWorkbook.open(
      File(written[3]).readAsBytesSync(),
    ).sheet('Veri').charts;
    expect(charts, hasLength(2));
    final Chart pie = charts[0].typed!.chart;
    expect(pie.kind, ChartKind.pie);
    expect(pie.title?.text, 'Pasta eşik');
    // Doğu's 12 % is under 0.2 too now: the smallest share labelled is
    // Güney's 30 %.
    expect(pie.dataLabels.minShare, closeTo(0.3, 1e-9));
    expect(pie.series.single.values.reference, contains(r'$B$2:$B$6'));
    expect(charts[1].name, addedChartName);
    expect(charts[1].typed?.chart.kind, ChartKind.column);
  });

  test('exit code 2 on unusable arguments', () {
    final StringBuffer err = StringBuffer();
    expect(runJ5Check(<String>[], out: StringBuffer(), err: err), 2);
    expect(err.toString(), contains('usage'));
  });
}
