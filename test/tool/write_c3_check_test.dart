// Tests tool/write_c3_check.dart: the files of the owner's C3 Word check.
// It writes files and reads the owner's folder, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/src/part_compare.dart';
import '../../tool/write_c3_check.dart';
import '../support/read_xlsx.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('c3_check'));
  tearDown(() => temp.deleteSync(recursive: true));

  DocxDocument open(String path) =>
      DocxDocument.open(File(path).readAsBytesSync());

  List<String> relative(Iterable<String> written) => <String>[
    for (final String p in written) p.split('/c3/').last,
  ];

  /// The chart drawings of [doc]'s body, cells included, in order.
  List<DocxChartDrawing> charts(DocxDocument doc) => <DocxChartDrawing>[
    for (final ({DocxRun run, int index}) at in bodyCharts(doc))
      at.run.content[at.index] as DocxChartDrawing,
  ];

  test('writes the six files without an owner folder, and says so', () {
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final int code = runC3Check(
      <String>['${temp.path}/c3'],
      out: out,
      err: err,
      ownerDir: '${temp.path}/none',
    );
    expect(code, 0, reason: '$err');
    expect(relative(out.toString().trim().split('\n').take(6)), <String>[
      'c3_charts.docx',
      'c3_options.docx',
      'c3_floating.docx',
      'c3_template.docx',
      'c3_template_filled.docx',
      'c3_edit_data.docx',
    ]);
    expect(out.toString(), contains('no owner chart reference'));
    expect(
      Directory('${temp.path}/c3/reference').existsSync(),
      isFalse,
      reason: 'no reference file to edit',
    );
  });

  test('the edited data shows the new values in the same cells, with no '
      'new workbook', () {
    final List<String> written = writeC3Check(
      '${temp.path}/c3',
      ownerDir: '${temp.path}/none',
    );
    final String edited = written.singleWhere(
      (String p) => p.endsWith('c3_edit_data.docx'),
    );
    final String original = written.singleWhere(
      (String p) => p.endsWith('c3_charts.docx'),
    );
    final DocxChart typed = charts(open(edited)).first.typed!;
    expect(typed.chart.title?.text, editedTitle);
    expect(typed.chart.series[0].values.values, editedNorth);
    expect(typed.chart.series[1].values.values, editedSouth);
    final DocxChart before = charts(open(original)).first.typed!;
    expect(
      typed.chart.series[0].values.reference,
      before.chart.series[0].values.reference,
    );
    final Map<String, Uint8List> a = readXlsxBytes(
      File(original).readAsBytesSync(),
    );
    final Map<String, Uint8List> b = readXlsxBytes(
      File(edited).readAsBytesSync(),
    );
    expect(b.keys.toSet(), a.keys.toSet(), reason: 'no part added or gone');
  });

  test("with the owner's folder: the reference round trip, its edits and "
      'a chart added to every other file', () {
    final Directory owner = Directory('test/fixtures/owner/docx');
    if (!File('${owner.path}/$referenceFile').existsSync()) {
      markTestSkipped('no owner chart reference');
      return;
    }
    final List<String> written = writeC3Check(
      '${temp.path}/c3',
      ownerDir: owner.path,
    );
    final Uint8List input = File(
      '${owner.path}/$referenceFile',
    ).readAsBytesSync();
    final String roundTrip = written.singleWhere(
      (String p) => p.endsWith('reference/$referenceFile'),
    );
    expect(comparePackages(input, File(roundTrip).readAsBytesSync()), isEmpty);

    final List<DocxChartDrawing> before = charts(DocxDocument.open(input));
    final List<DocxChartDrawing> after = charts(
      open(
        written.singleWhere(
          (String p) => p.endsWith('chart_reference_edited.docx'),
        ),
      ),
    );
    expect(after, hasLength(before.length), reason: 'one gone, one added');
    expect(after[0].typed?.chart.kind, ChartKind.pie);
    expect(after[0].name, before[0].name);
    expect((after[1].widthPt, after[1].heightPt), (300.0, 200.0));
    expect(
      after.map((DocxChartDrawing c) => c.name),
      isNot(contains(before[2].name)),
      reason: 'the third is removed',
    );
    expect(after.last.name, addedChartName);
    expect(after.last.typed?.chart.kind, ChartKind.column);

    final List<String> others = <String>[
      for (final FileSystemEntity e in owner.listSync())
        if (e is File &&
            e.path.endsWith('.docx') &&
            !e.path.endsWith(referenceFile))
          e.uri.pathSegments.last,
    ];
    expect(others, isNotEmpty);
    for (final String name in others) {
      final String path = written.singleWhere(
        (String p) => p.endsWith('owner/$name'),
      );
      expect(charts(open(path)).last.name, addedChartName, reason: name);
    }
  });

  test('exit code 2 on unusable arguments', () {
    final StringBuffer err = StringBuffer();
    expect(runC3Check(<String>[], out: StringBuffer(), err: err), 2);
    expect(err.toString(), contains('usage'));
  });
}
