/// Writes the files the owner opens in the J5 check E4 (decision 0029: a
/// pie's label threshold in files, rounded bar ends on screen only), to a
/// directory that is created.
///
/// ```bash
/// dart run tool/write_j5_check.dart build/j5
/// ```
///
/// - `j5_charts.xlsx`: the `j5_charts` fixture, as
///   `tool/write_fixtures.dart` writes it: on the sheet `Veri`, the pie
///   `Pasta eşik` and the donut `Halka eşik` of two series, whose labels
///   under 10 % are deleted, and the column chart `Kanal` in an app theme
///   with rounded bar ends on screen, square in the file.
/// - `j5_charts.docx`: the same three charts, each in a paragraph of its own
///   (`DocxParagraphCharts.addChart`), with its theme, in Turkish, each with
///   its embedded workbook.
/// - `reference/chart_reference_j5.xlsx`: the owner's
///   `test/fixtures/owner/charts/chart_reference_j5.xlsx` opened and saved
///   unchanged, and `reference/chart_reference_j5_edited.xlsx`: its pie
///   replaced by its typed form, with a single-run title `Pasta eşik` and
///   `minShare` 0.2, so the labels of Doğu (12 %), Batı and Merkez are
///   deleted, and a column chart ([addedChartName]) of the same data added
///   below it.
///
/// When the owner's folder lacks `chart_reference_j5.xlsx`, the tool says
/// so and writes no `reference/`; it still succeeds. The steps are in
/// `packages/jet_charts_flutter/example/TALIMATLAR_J5.md` (Turkish); the
/// results go in `docs/excel-checks.md`, "J5", from the owner only. Run from
/// the repository root. Exit code 2 on unusable arguments, 1 on any error.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../test/fixtures/c2_fixtures.dart' show MadeChart;
import '../test/fixtures/fixture.dart';
import '../test/fixtures/j5_fixtures.dart';

/// The folder of the owner's chart files.
const String _ownerFolder = 'test/fixtures/owner/charts';

/// The owner's J5 reference file.
const String referenceFile = 'chart_reference_j5.xlsx';

/// The edited copy of [referenceFile].
const String editedFile = 'chart_reference_j5_edited.xlsx';

/// The name of the chart added to the edited reference.
const String addedChartName = 'Eklenen grafik';

/// The sheet of the owner's reference file.
const String _sheet = 'Veri';

void main(List<String> args) {
  exitCode = runJ5Check(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], printing each file written to [out] and
/// problems to [err]; returns the exit code. [ownerDir] is where the owner's
/// reference file is looked for.
int runJ5Check(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  String ownerDir = _ownerFolder,
}) {
  if (args.length != 1) {
    err.writeln('usage: dart run tool/write_j5_check.dart <outDir>');
    return 2;
  }
  try {
    writeJ5Check(args.single, ownerDir: ownerDir).forEach(out.writeln);
    if (!File('$ownerDir/$referenceFile').existsSync()) {
      out.writeln(
        'no owner chart reference: $ownerDir/$referenceFile is not there',
      );
    }
  } on Object catch (e) {
    err.writeln('write_j5_check failed: $e');
    return 1;
  }
  return 0;
}

/// Writes the J5 check's files to [dir] and returns their paths, in the
/// order of the library comment.
List<String> writeJ5Check(String dir, {String ownerDir = _ownerFolder}) {
  final Fixture fixture = j5Fixtures().singleWhere(
    (Fixture f) => f.name == 'j5_charts',
  );
  final List<String> paths = <String>[
    _write('$dir/j5_charts.xlsx', fixture.build()),
    _write('$dir/j5_charts.docx', _document()),
  ];
  final File reference = File('$ownerDir/$referenceFile');
  if (reference.existsSync()) {
    final Uint8List bytes = reference.readAsBytesSync();
    paths
      ..add(
        _write(
          '$dir/reference/$referenceFile',
          XlsxWorkbook.open(bytes).save().bytes,
        ),
      )
      ..add(_write('$dir/reference/$editedFile', _editReference(bytes)));
  }
  return paths;
}

/// A Word document of `j5_charts`' charts, each in a paragraph of its own
/// after a heading line naming it.
Uint8List _document() {
  final DocxDocument doc = DocxDocument();
  for (final MadeChart made in j5MadeCharts()) {
    doc.body.addParagraph().addRun(made.chart.title?.text ?? '');
    doc.body.addParagraph().addChart(
      DocxChart(
        made.chart,
        name: made.chart.title?.text,
        theme: made.theme,
        language: made.language,
      ),
    );
  }
  if (doc.warnings.isNotEmpty) {
    throw StateError('j5_charts.docx: ${doc.warnings}');
  }
  return doc.save().bytes;
}

/// The owner's reference ([bytes]) with its pie replaced by its typed form
/// at `minShare` 0.2 and a column chart of its data added below it.
Uint8List _editReference(Uint8List bytes) {
  final XlsxWorkbook book = XlsxWorkbook.open(bytes);
  final XlsxSheet sheet = book.sheet(_sheet);
  final List<XlsxSheetChart> charts = sheet.charts;
  if (charts.length != 1 || charts.single.view?.kind != ChartKind.pie) {
    throw StateError('$referenceFile has no single pie on $_sheet');
  }
  final Chart view = charts.single.view!;
  final List<ChartSeries> series = <ChartSeries>[
    for (final ChartSeries s in view.series)
      ChartSeries(name: s.name, categories: s.categories, values: s.values),
  ];
  sheet.replaceChartAt(
    0,
    Chart(
      kind: ChartKind.pie,
      title: const ChartTitle(text: 'Pasta eşik'),
      dataLabels: const ChartDataLabels(visible: true, minShare: 0.2),
      series: series,
    ),
  );
  sheet.addChart(
    XlsxChart(
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: addedChartName),
        series: series,
      ),
      const XlsxTwoCellAnchor(XlsxAnchorPoint(22, 3), XlsxAnchorPoint(37, 10)),
      name: addedChartName,
      language: 'tr-TR',
    ),
  );
  return book.save().bytes;
}

String _write(String path, Uint8List bytes) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return path;
}
