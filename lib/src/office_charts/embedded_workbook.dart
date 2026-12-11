/// The workbook a chart in a document carries: [embeddedChartWorkbook]
/// builds it with [XlsxWorkbook] and binds the chart to its cells, so Word's
/// Edit Data opens the chart's own table (decision 0028, points 3 and 4).
///
/// Not ported from Quds; written for jet_office.
///
/// `lib/src/office_charts/` is the one folder that imports both format
/// layers (decision 0028, point 5): nothing under `lib/src/` but the barrel
/// imports it, and the DOCX layer takes the built workbook as bytes
/// (`test/architecture/layering_test.dart`).
///
/// Word's own embedded workbook (the owner's `chart_reference.docx`, Word for
/// Mac 16.114.4, Turkish) is one sheet holding the chart's table at `A1`, a
/// space in `A1`, and a table over the block with that space as its first
/// column's name, no filter buttons and no table style. Word names the sheet
/// and the table in its own language (`Sayfa1` and `Tablo1` in Turkish);
/// this builder writes English Word's names, whatever the chart's language
/// (`docs/docx-model.md`, "Charts", the C3 rulings on Word's reference
/// file).
library;

import 'dart:typed_data';

import 'package:jet_charts_core/jet_charts_core.dart';

import '../drawingml/chart/chart_space.dart';
import '../drawingml/chart/chart_writer.dart';
import '../xlsx/limits.dart';
import '../xlsx/model/xlsx_sheet.dart';
import '../xlsx/model/xlsx_workbook.dart';
import '../xlsx/range.dart';
import '../xlsx/table.dart';
import '../xml/xml_escape.dart';

/// The name of the embedded workbook's one sheet when none is given: English
/// Word's (Turkish Word writes `Sayfa1`).
const String embeddedChartSheetName = 'Sheet1';

/// The name of the table over the chart's block: English Word's (Turkish
/// Word writes `Tablo1`).
const String embeddedChartTableName = 'Table1';

/// Builds the embedded workbook of [chart]: a new [XlsxWorkbook] with one
/// sheet, [sheetName], holding the chart's table at `A1` as
/// `XlsxSheet.writeChartData` writes it (a header row of series names from
/// `B1`, the categories down column `A` from `A2`, a column of values per
/// series; a scatter series an x and a y column, its name over y; a date a
/// date cell; a `null` or non-finite value an empty cell), in the Office
/// theme and the 1900 date system.
///
/// A table [embeddedChartTableName] covers the block, header row and all,
/// with no filter buttons and no table style, as Word writes it, when the
/// chart has data and every header can name its column: a series
/// name (text of 1 to [XlsxLimits.maxTableColumnNameLength] UTF-16 code
/// units, no line break, tab or character XML forbids, unique ignoring
/// case); over the corner `A1` of a chart that is not a scatter chart, a
/// space, so the corner still looks empty; over another cell no series
/// names (a scatter series' x column, a series without a name), the first
/// free `Column<n>` (`n` from 1). The cell then shows that name. Otherwise
/// the data is written with no table. Word writes the corner's space; a
/// `Column<n>` is Excel's name for a column without a header.
///
/// Returns the chart bound to those cells (each series' `name`,
/// `categories` and `values` referencing them absolutely, the sheet name
/// quoted when it needs it, the values as given) and the saved workbook's
/// bytes. The same chart and name give the same bytes.
///
/// Throws, before building anything, the [ArgumentError] the chart writer
/// gives for a chart it cannot express (`writeDrawingChartSpace`: a kind
/// other than column, bar, line, area, pie, donut, scatter or combination,
/// and its other refusals), as `XlsxSheet.addChart` does; then the
/// [ArgumentError] of `writeChartData` for categories that are not the
/// start of the longest list, and the [ArgumentError] of
/// `XlsxWorkbook.addSheet` for a [sheetName] Excel refuses.
({Chart chart, Uint8List bytes}) embeddedChartWorkbook(
  Chart chart, {
  String sheetName = embeddedChartSheetName,
}) {
  writeDrawingChartSpace(DrawingChartSpace(chart: chart), ChartTheme.office);
  final XlsxWorkbook book = XlsxWorkbook();
  final XlsxSheet sheet = book.addSheet(sheetName);
  final Chart bound = sheet.writeChartData(chart, 0, 0);
  final List<ChartSeries> series = chart.series;
  int length = 0;
  for (final ChartSeries s in series) {
    final int own = s.categories.values.length > s.values.values.length
        ? s.categories.values.length
        : s.values.values.length;
    if (own > length) length = own;
  }
  if (length > 0) {
    final int width = chart.kind == ChartKind.scatter
        ? 2 * series.length
        : 1 + series.length;
    final List<String>? names = _columnNames(<Object?>[
      for (int c = 0; c < width; c++) sheet.cellAt(0, c)?.value,
    ], corner: chart.kind != ChartKind.scatter);
    if (names != null) {
      sheet.addTable(
        XlsxTable(
          embeddedChartTableName,
          XlsxRange(0, 0, length, width - 1),
          <XlsxTableColumn>[for (final String n in names) XlsxTableColumn(n)],
          autoFilter: false,
          style: null,
        ),
      );
    }
  }
  return (chart: bound, bytes: book.save().bytes);
}

/// The table column names of the header [cells]: each text cell's text, a
/// space for the first when it is empty and [corner] is set, and for each
/// other empty one the first `Column<n>` no other column takes; `null` when
/// a cell holds anything else, or a text that cannot name a column.
List<String>? _columnNames(List<Object?> cells, {required bool corner}) {
  final Set<String> taken = <String>{};
  for (final Object? cell in cells) {
    if (cell == null) continue;
    if (cell is! String ||
        cell.isEmpty ||
        cell.length > XlsxLimits.maxTableColumnNameLength ||
        cell.contains(RegExp('[\r\n\t]')) ||
        scrubXmlText(cell).removed > 0 ||
        !taken.add(cell.toLowerCase())) {
      return null;
    }
  }
  if (corner && cells.first == null && !taken.add(' ')) {
    return null;
  }
  int next = 1;
  return <String>[
    for (int i = 0; i < cells.length; i++)
      if (cells[i] case final String text)
        text
      else if (corner && i == 0)
        ' '
      else
        () {
          while (taken.contains('column$next')) {
            next++;
          }
          taken.add('column$next');
          return 'Column$next';
        }(),
  ];
}
