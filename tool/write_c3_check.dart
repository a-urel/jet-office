/// Writes the documents the owner opens in the C3 Word check (the DOCX chart
/// host, decision 0028), to a directory that is created.
///
/// ```bash
/// dart run tool/write_c3_check.dart build/c3
/// ```
///
/// - The five `c3_*` fixtures, as `tool/write_fixtures.dart` writes them:
///   `c3_charts.docx` (a column, a pie, a line chart in a cell, a
///   combination with a secondary axis and a scatter chart in the body, a
///   bar chart in the header), `c3_options.docx` (eight series in an app
///   theme), `c3_floating.docx` (an anchored chart replaced and resized),
///   `c3_template.docx` and `c3_template_filled.docx` (a chart in a repeated
///   block, before and after the fill).
/// - `c3_edit_data.docx`: `c3_charts` with its first chart, `Satışlar`,
///   replaced by the same two series over the same quarters with the values
///   [editedNorth] and [editedSouth] and the title [editedTitle], so Word's
///   Edit Data shows the new values in the same cells.
/// - `reference/chart_reference.docx`: the owner's `chart_reference.docx`
///   opened and saved unchanged, and `reference/chart_reference_edited.docx`:
///   its first body chart replaced by a pie ([referencePie]), its second
///   resized to 300 by 200 points, its third removed and a column chart
///   ([addedChartName]) added in a paragraph of its own at the end.
/// - `owner/`: every other `.docx` of `test/fixtures/owner/docx/` with that
///   column chart added in a paragraph of its own at the end of the body.
///
/// When the owner's folder lacks `chart_reference.docx`, the tool says so
/// and writes no `reference/`; it still succeeds. The steps are in
/// `docs/word-checks.md`, "C3"; the results go there, from the owner only.
/// Run from the repository root. Exit code 2 on unusable arguments, 1 on any
/// error.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../test/fixtures/docx_fixtures.dart';

/// The folder of the owner's Word files.
const String _ownerFolder = 'test/fixtures/owner/docx';

/// The owner's chart reference file (C3).
const String referenceFile = 'chart_reference.docx';

/// The fixtures written as built, in order.
const List<String> _fixtureNames = <String>[
  'c3_charts',
  'c3_options',
  'c3_floating',
  'c3_template',
  'c3_template_filled',
];

/// The title of the replaced chart of `c3_edit_data.docx`.
const String editedTitle = 'Satışlar (düzeltildi)';

/// The values of the first series of the replaced chart of
/// `c3_edit_data.docx`.
const List<double?> editedNorth = <double?>[200, 210.5, 220];

/// The values of the second series of the replaced chart of
/// `c3_edit_data.docx`.
const List<double?> editedSouth = <double?>[180, 190, 170.25];

/// The name of the chart added to the owner's files.
const String addedChartName = 'Model chart';

void main(List<String> args) {
  exitCode = runC3Check(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], printing each file written to [out] and
/// problems to [err]; returns the exit code. [ownerDir] is where the owner's
/// Word files are looked for.
int runC3Check(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  String ownerDir = _ownerFolder,
}) {
  if (args.length != 1) {
    err.writeln('usage: dart run tool/write_c3_check.dart <outDir>');
    return 2;
  }
  try {
    writeC3Check(args.single, ownerDir: ownerDir).forEach(out.writeln);
    if (!File('$ownerDir/$referenceFile').existsSync()) {
      out.writeln(
        'no owner chart reference: $ownerDir/$referenceFile is not there',
      );
    }
  } on Object catch (e) {
    err.writeln('write_c3_check failed: $e');
    return 1;
  }
  return 0;
}

/// Writes the C3 check's files to [dir] and returns their paths, in the order
/// of the library comment.
List<String> writeC3Check(String dir, {String ownerDir = _ownerFolder}) {
  final Map<String, DocxFixture> fixtures = <String, DocxFixture>{
    for (final DocxFixture f in docxFixtures()) f.name: f,
  };
  final List<String> paths = <String>[
    for (final String name in _fixtureNames)
      _write('$dir/$name.docx', fixtures[name]!.build().bytes),
    _write(
      '$dir/c3_edit_data.docx',
      _editData(fixtures['c3_charts']!.build().bytes),
    ),
  ];
  final File reference = File('$ownerDir/$referenceFile');
  if (reference.existsSync()) {
    final Uint8List bytes = reference.readAsBytesSync();
    paths
      ..add(
        _write(
          '$dir/reference/$referenceFile',
          DocxDocument.open(bytes).save().bytes,
        ),
      )
      ..add(
        _write(
          '$dir/reference/chart_reference_edited.docx',
          _editReference(bytes),
        ),
      );
  }
  for (final File file in _ownerFiles(ownerDir)) {
    final DocxDocument doc = DocxDocument.open(file.readAsBytesSync());
    _addChart(doc);
    paths.add(
      _write('$dir/owner/${file.uri.pathSegments.last}', doc.save().bytes),
    );
  }
  return paths;
}

/// A column chart of two series, `North` and `South`, over a, b and c.
Chart addedChart() => Chart(
  kind: ChartKind.column,
  title: const ChartTitle(text: addedChartName),
  series: <ChartSeries>[
    _series('North', const <Object?>['a', 'b', 'c'], const <double?>[1, 2, 3]),
    _series('South', const <Object?>['a', 'b', 'c'], const <double?>[4, 5, 6]),
  ],
);

/// The pie that replaces the owner's first chart: one series, `Pay`, over
/// `A`, `B` and `C`.
Chart referencePie() => Chart(
  kind: ChartKind.pie,
  title: const ChartTitle(text: 'Pasta'),
  series: <ChartSeries>[
    _series('Pay', const <Object?>['A', 'B', 'C'], const <double?>[50, 30, 20]),
  ],
);

ChartSeries _series(String name, List<Object?> categories, List<double?> v) =>
    ChartSeries(
      name: ChartData<String>(values: <String?>[name]),
      categories: ChartData<Object>(values: categories),
      values: ChartData<double>(values: v),
    );

/// `c3_charts` ([bytes]) with its first chart's values and title changed.
Uint8List _editData(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  final ({DocxRun run, int index}) first = bodyCharts(doc).first;
  final DocxChart typed =
      (first.run.content[first.index] as DocxChartDrawing).typed!;
  final List<Object?> quarters = typed.chart.series.first.categories.values;
  first.run.replaceChartAt(
    first.index,
    Chart(
      kind: ChartKind.column,
      title: const ChartTitle(text: editedTitle),
      series: <ChartSeries>[
        _series(_name(typed.chart.series[0]), quarters, editedNorth),
        _series(_name(typed.chart.series[1]), quarters, editedSouth),
      ],
    ),
  );
  if (doc.warnings.isNotEmpty) {
    throw StateError('c3_edit_data: ${doc.warnings}');
  }
  return doc.save().bytes;
}

String _name(ChartSeries series) => series.name.values.single ?? '';

/// The owner's reference file ([bytes]) with its first body chart replaced
/// by [referencePie], its second resized to 300 by 200 points, its third
/// removed and [addedChart] added at the end.
Uint8List _editReference(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  final List<({DocxRun run, int index})> charts = bodyCharts(doc);
  if (charts.length < 3) {
    throw StateError('$referenceFile has ${charts.length} body charts, not 3');
  }
  charts[0].run.replaceChartAt(charts[0].index, referencePie());
  charts[1].run.resizeChartAt(charts[1].index, widthPt: 300, heightPt: 200);
  charts[2].run.removeChartAt(charts[2].index);
  _addChart(doc);
  return doc.save().bytes;
}

/// Adds [addedChart], named [addedChartName], in a paragraph of its own at
/// the end of [doc]'s body.
void _addChart(DocxDocument doc) {
  doc.body.addParagraph().addChart(
    DocxChart(addedChart(), name: addedChartName),
  );
}

/// Every chart drawing of [doc]'s body, cells included, in document order,
/// as its run and its index there.
List<({DocxRun run, int index})> bodyCharts(DocxDocument doc) {
  final List<({DocxRun run, int index})> found = <({DocxRun run, int index})>[];
  void walk(List<DocxBlock> blocks) {
    for (final DocxBlock block in blocks) {
      if (block is DocxParagraph) {
        for (final DocxRun run in block.inlines.whereType<DocxRun>()) {
          for (int i = 0; i < run.content.length; i++) {
            if (run.content[i] is DocxChartDrawing) {
              found.add((run: run, index: i));
            }
          }
        }
      } else if (block is DocxTable) {
        for (final DocxTableRow row in block.rows) {
          for (final DocxTableCell cell in row.cells) {
            walk(cell.blocks);
          }
        }
      }
    }
  }

  walk(doc.body.blocks);
  return found;
}

/// The owner's `.docx` files of [ownerDir] but [referenceFile], by name; a
/// Word lock file (`~$name`) is not one.
List<File> _ownerFiles(String ownerDir) {
  final Directory dir = Directory(ownerDir);
  if (!dir.existsSync()) return <File>[];
  return <File>[
    for (final FileSystemEntity e in dir.listSync())
      if (e is File &&
          e.path.endsWith('.docx') &&
          !e.uri.pathSegments.last.startsWith(r'~$') &&
          e.uri.pathSegments.last != referenceFile)
        e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
}

String _write(String path, Uint8List bytes) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return path;
}
