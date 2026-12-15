/// The chart members of the DOCX model (C3, decision 0028, points 5 to 8):
/// [DocxParagraphCharts.addChart] adds an inline chart whose data lives in an
/// embedded workbook, and [DocxRunCharts] replaces, resizes and removes the
/// chart at an index of a run's content.
///
/// Not ported from Quds; written for jet_office.
///
/// They live in `lib/src/office_charts/`, the one folder that imports both
/// format layers (decision 0028, point 5): the embedded workbook is built and
/// rewritten here with `XlsxWorkbook`, and the DOCX model is handed bytes and
/// a bound chart, never a workbook (plan P3, Ruling 7).
library;

import 'dart:typed_data';

import 'package:jet_charts_core/jet_charts_core.dart';

import '../docx/model/blocks.dart' show DocxParagraph;
import '../docx/model/inlines.dart'
    show DocxRun, restoreRunText, runInDocument, setRunContent;
import '../docx/model/run_content.dart';
import '../drawingml/chart/chart_part.dart';
import '../drawingml/chart/chart_space.dart';
import '../xlsx/model/xlsx_sheet.dart';
import '../xlsx/model/xlsx_workbook.dart';
import '../xlsx/range.dart';
import '../xlsx/read/read_exception.dart';
import '../xlsx/table.dart';
import 'embedded_workbook.dart';

/// Adding a chart to a paragraph.
extension DocxParagraphCharts on DocxParagraph {
  /// Appends a run holding [chart] as an inline chart and returns its
  /// drawing.
  ///
  /// The chart's data goes in an embedded workbook, built here: one sheet,
  /// `Sheet1`, with the chart's table at `A1` (a header row of series names
  /// from `B1`, the categories down column `A`, a column of values per series;
  /// a scatter series an x and a y column) and a table over it when its
  /// headers can name columns, so Word's Edit Data opens the chart's own
  /// table. The chart written is bound to those cells
  /// ([DocxChartDrawing.view]).
  ///
  /// Each save gives the chart its part, `word/charts/chart{n}.xml` (n the
  /// lowest number no part has, no override declares and no relationship
  /// targets), its embedded workbook,
  /// `word/embeddings/Microsoft_Excel_Worksheet{k}.xlsx` (k none, then 1, 2,
  /// ...), related as `rId1`, a content type override for the part and the
  /// `xlsx` default when missing, the relationship of the story's part to it,
  /// and the drawing's `wp:docPr` id, by which a chart without
  /// [DocxChart.name] is named `Chart <id>`; it takes them back once the file
  /// is written, so the same document saves the same bytes and an undo
  /// leaves nothing. The part is written in [DocxChart.theme] and
  /// [DocxChart.language], with the ids of a chart read from a part
  /// ([DocxChartDrawing.typed] added again) or else ids from n.
  ///
  /// A value that is not a finite number is left out and reported by every
  /// save as `DocxWarningCode.chartValueOmitted`, and characters XML forbids
  /// are removed from the chart's text and reported as
  /// `DocxWarningCode.invalidCharactersRemoved`, each once per chart with
  /// its name as the detail.
  ///
  /// Throws, before anything changes, a [RangeError] for a side that is not
  /// finite, above 0 and at most 1584 points; an [ArgumentError] for a name
  /// or description holding a character XML forbids, and for a chart the
  /// writer cannot express (its kind: column, bar, line, area, pie, donut,
  /// scatter and combination are written; a secondary axis it cannot have; a
  /// bad theme value), or whose categories `XlsxSheet.writeChartData`
  /// refuses. A paragraph of no document holds the chart until it is placed.
  DocxChartDrawing addChart(DocxChart chart) {
    checkDocxChart(chart);
    final ({Chart chart, Uint8List bytes}) built = embeddedChartWorkbook(
      chart.chart,
    );
    final DocxChartContent content = _content(
      built.chart,
      built.bytes,
      theme: chart.theme,
      language: chart.language,
      autoTitle: chart.autoTitle,
      ids: docxChartIds(chart),
    );
    final DocxChartDrawing drawing = builtChartDrawing(chart, content);
    final DocxRun run = DocxRun();
    restoreRunText(run, (content: <DocxRunContent>[drawing], removed: 0));
    insertInline(inlines.length, run);
    return drawing;
  }
}

/// Replacing, resizing and removing the chart at an index of a run's
/// content ([DocxRun.content]).
extension DocxRunCharts on DocxRun {
  /// Puts a drawing showing [chart], written in [theme] (the Office theme
  /// when `null`), in the place of the chart drawing at [index] and returns
  /// it.
  ///
  /// The drawing element, its size, name, description and position, the
  /// story's relationship and the part's name stay; the part is rewritten by
  /// each save, keeping its language, ids and automatic title when it read
  /// typed, else `en-US`, ids from its number and no automatic title, and
  /// every relationship it has, but its chart style and colour style ones
  /// when [chart]'s kind is not the kind it showed. An added chart is built
  /// again. The data labels of a line name their position, above the point,
  /// unless the part read typed, showed labels on its lines and named none:
  /// then they stay without one, where Word puts them.
  ///
  /// The data goes where the chart's embedded workbook holds it (Q5 (a)): the
  /// block from the corner left of the first series' name cell (or above its
  /// first category cell) to the last cell its references name, all on one
  /// sheet, is cleared and the new table written at its top-left by
  /// `XlsxSheet.writeChartData`, and a table over the block takes its new
  /// last row; other sheets and cells stay. The workbook is read here, within
  /// `XlsxReadLimits()`, never at save. When it is missing, linked or cannot
  /// be read, when no block reads (a series of literal data, references to
  /// more than one sheet or a sheet it lacks), or when the new block does not
  /// fit (its table would change columns), a new workbook is built as
  /// [DocxParagraphCharts.addChart] builds it, related under a new part, the
  /// old one staying in the file, and every save reports
  /// `DocxWarningCode.chartDataReplaced` at the chart. An undo takes all of it
  /// back.
  ///
  /// A [chart] equal to the drawing's typed chart, in the theme it is written
  /// in, is no edit and gives the drawing back. Warns as
  /// [DocxParagraphCharts.addChart] does. The replace is one recorded edit of
  /// the run.
  ///
  /// Throws a [RangeError] for an [index] outside [content], an
  /// [ArgumentError] when the content there is no [DocxChartDrawing] and for
  /// a chart the writer cannot express, and a [StateError] when the run is in
  /// no paragraph of a document; whatever it throws, nothing has changed.
  DocxChartDrawing replaceChartAt(int index, Chart chart, {ChartTheme? theme}) {
    final DocxChartDrawing old = _chartAt(index);
    if (!runInDocument(this)) {
      throw StateError(
        'The run is in no paragraph of a document, so its chart cannot be '
        'replaced.',
      );
    }
    final ChartTheme written = theme ?? ChartTheme.office;
    final DocxChartReplaceSource source = chartReplaceSource(old);
    final DrawingChartSpace? typed = source.typed;
    if (typed != null &&
        typed.chart == chart &&
        written == (chartContentTheme(old) ?? ChartTheme.office)) {
      return old;
    }
    final ({Chart chart, Uint8List bytes}) fresh = embeddedChartWorkbook(chart);
    final DrawingChartIds? ids;
    if (source.added) {
      ids = null;
    } else {
      final DrawingChartIds own = docxChartPartIds(
        source.partNumber,
        chart.series.length,
      );
      final ChartKind? oldKind = source.view?.kind;
      ids = typed == null
          ? own
          : keptChartIds(
              typed.ids,
              own,
              axes: oldKind != ChartKind.pie && oldKind != ChartKind.donut,
              secondary: source.view?.secondaryValueAxis != null,
            );
    }
    final ({String? relationshipId, String? partName, Uint8List bytes})?
    workbook = source.workbook;
    final Chart? view = source.view;
    final ({Chart chart, Uint8List bytes})? inPlace =
        workbook == null || view == null
        ? null
        : _rewriteInPlace(workbook.bytes, view, chart);
    final String? partName = inPlace == null ? null : workbook!.partName;
    final DocxChartContent content = _content(
      inPlace?.chart ?? fresh.chart,
      inPlace?.bytes ?? fresh.bytes,
      theme: written,
      language: typed?.language ?? 'en-US',
      autoTitle: typed?.autoTitle ?? false,
      ids: ids,
      workbookPart: partName,
      externalData: partName == null
          ? null
          : DrawingChartExternalData(
              workbook!.relationshipId!,
              autoUpdate: typed?.externalData?.autoUpdate ?? false,
            ),
      dataReplaced: inPlace == null ? !source.added : source.dataReplaced,
      dropStyles: !source.added && source.readKind != chart.kind,
      printSettings: typed?.printSettings ?? false,
      lineLabelsAbove: lineLabelsAboveAfter(typed, chart),
    );
    final DocxChartDrawing next = replacedChartDrawing(old, content);
    _swap(index, next);
    return next;
  }

  /// Sets the size of the chart drawing at [index] to [widthPt] by
  /// [heightPt] points and returns the new drawing: a read drawing's
  /// `wp:extent` takes it in EMU, and nothing else of it changes (an
  /// anchored chart keeps its position and wrapping); an added chart is
  /// written at it.
  ///
  /// An equal size is no edit and gives the drawing back. The resize is one
  /// recorded edit of the run. Throws a [RangeError] for an [index] outside
  /// [content] and for a side that is not finite, above 0 and at most 1584
  /// points, and an [ArgumentError] when the content there is no
  /// [DocxChartDrawing]; nothing has changed then.
  DocxChartDrawing resizeChartAt(
    int index, {
    required double widthPt,
    required double heightPt,
  }) {
    final DocxChartDrawing old = _chartAt(index);
    checkChartSide(widthPt, 'widthPt');
    checkChartSide(heightPt, 'heightPt');
    if (old.widthPt == widthPt && old.heightPt == heightPt) return old;
    final DocxChartDrawing next = resizedChartDrawing(
      old,
      widthPt: widthPt,
      heightPt: heightPt,
    );
    _swap(index, next);
    return next;
  }

  /// Removes the chart drawing at [index] from the run, as one recorded edit.
  ///
  /// A read chart's part and embedded workbook stay in the file, with the
  /// story's relationship to the part (decision 0028, point 7); an added one
  /// leaves nothing at the next save. Throws a [RangeError] for an [index]
  /// outside [content] and an [ArgumentError] when the content there is no
  /// [DocxChartDrawing]; nothing has changed then.
  void removeChartAt(int index) {
    _chartAt(index);
    final List<DocxRunContent> now = content;
    setRunContent(
      this,
      now.sublist(0, index),
      '',
      now.sublist(index + 1),
      addRemoved: true,
    );
  }

  DocxChartDrawing _chartAt(int index) {
    RangeError.checkValidIndex(index, content, 'index');
    final DocxRunContent found = content[index];
    if (found is! DocxChartDrawing) {
      throw ArgumentError.value(index, 'index', 'Not the index of a chart.');
    }
    return found;
  }

  /// Puts [next] in the place of the content at [index], as one recorded
  /// edit of the run.
  void _swap(int index, DocxRunContent next) {
    final List<DocxRunContent> now = content;
    setRunContent(
      this,
      <DocxRunContent>[...now.sublist(0, index), next],
      '',
      now.sublist(index + 1),
      addRemoved: true,
    );
  }
}

/// What a chart of [bound], whose embedded workbook is [workbook], writes,
/// with what building its part finds. Throws the [ArgumentError] the chart
/// writer gives for a bad [theme] or [language].
DocxChartContent _content(
  Chart bound,
  Uint8List workbook, {
  required ChartTheme theme,
  required String language,
  required bool autoTitle,
  DrawingChartIds? ids,
  String? workbookPart,
  DrawingChartExternalData? externalData,
  bool dataReplaced = false,
  bool dropStyles = false,
  bool printSettings = false,
  bool lineLabelsAbove = true,
}) {
  final List<DrawingChartIssue> issues = DrawingChart.created(
    DrawingChartSpace(
      chart: bound,
      language: language,
      ids: ids ?? docxChartPartIds(1, bound.series.length),
      autoTitle: autoTitle,
      externalData:
          externalData ??
          const DrawingChartExternalData('rId1', autoUpdate: false),
      printSettings: printSettings,
      lineLabelsAbove: lineLabelsAbove,
    ),
    theme,
  ).issues;
  return DocxChartContent(
    chart: bound,
    theme: theme,
    language: language,
    autoTitle: autoTitle,
    workbook: workbook,
    ids: ids,
    workbookPart: workbookPart,
    externalData: externalData,
    valueOmitted: issues.contains(DrawingChartIssue.nonFiniteValue),
    charactersRemoved: issues.contains(DrawingChartIssue.invalidCharacter),
    dataReplaced: dataReplaced,
    dropStyles: dropStyles,
    printSettings: printSettings,
    lineLabelsAbove: lineLabelsAbove,
  );
}

/// The block the references of [chart] name on one sheet of its embedded
/// workbook (plan P3, Ruling 7): the `sheet`, the corner (`row`, `column`)
/// left of the first series' name cell, or above its first category cell,
/// and the last row and column any reference names; `null` when a series'
/// values are literal, a reference does not read as a cell range of a
/// sheet, two sheets are named, or a reference lies above or left of the
/// corner.
({String sheet, XlsxRange range})? _blockOf(Chart chart) {
  if (chart.series.isEmpty) return null;
  String? sheet;
  int lastRow = -1;
  int lastColumn = -1;
  final List<XlsxRange> ranges = <XlsxRange>[];
  XlsxRange? name;
  XlsxRange? categories;
  for (int i = 0; i < chart.series.length; i++) {
    final ChartSeries s = chart.series[i];
    if (s.values.reference == null) return null;
    for (final (int which, String? f) in <(int, String?)>[
      (0, s.name.reference),
      (1, s.categories.reference),
      (2, s.values.reference),
    ]) {
      if (f == null) continue;
      final ({String sheet, XlsxRange range})? ref = _parseReference(f);
      if (ref == null) return null;
      if (sheet == null) {
        sheet = ref.sheet;
      } else if (sheet.toLowerCase() != ref.sheet.toLowerCase()) {
        return null;
      }
      ranges.add(ref.range);
      if (ref.range.lastRow > lastRow) lastRow = ref.range.lastRow;
      if (ref.range.lastColumn > lastColumn) lastColumn = ref.range.lastColumn;
      if (i == 0 && which == 0) name = ref.range;
      if (i == 0 && which == 1) categories = ref.range;
    }
  }
  final int row;
  final int column;
  if (name != null) {
    row = name.firstRow;
    column = name.firstColumn - 1;
  } else if (categories != null) {
    row = categories.firstRow - 1;
    column = categories.firstColumn;
  } else {
    return null;
  }
  if (row < 0 || column < 0 || sheet == null) return null;
  for (final XlsxRange r in ranges) {
    if (r.firstRow < row || r.firstColumn < column) return null;
  }
  return (sheet: sheet, range: XlsxRange(row, column, lastRow, lastColumn));
}

/// The sheet and cell range of the reference [f] (`Sheet1!$B$1`,
/// `'Q1 Sales'!$A$2:$A$5`), or `null` when it is anything else.
({String sheet, XlsxRange range})? _parseReference(String f) {
  final int bang = f.lastIndexOf('!');
  if (bang <= 0) return null;
  String sheet = f.substring(0, bang);
  if (sheet.startsWith("'")) {
    if (sheet.length < 2 || !sheet.endsWith("'")) return null;
    sheet = sheet.substring(1, sheet.length - 1).replaceAll("''", "'");
  }
  try {
    return (sheet: sheet, range: XlsxRange.parse(f.substring(bang + 1)));
  } on ArgumentError {
    return null;
  }
}

/// [bytes], an embedded workbook whose block [old]'s references name,
/// with [chart]'s table written in place of that block (plan P3, Ruling 7):
/// the block's cells cleared (but a table's header row, which the new
/// headers overwrite), the table written at its corner, and a table over the
/// block given the new block's last row. Returns the chart bound to the
/// cells and the workbook's bytes, or `null` when the workbook does not
/// read within `XlsxReadLimits()`, has no such sheet, holds the block under
/// a table whose columns would change, or refuses an edit: the file is
/// untrusted, and nothing of it escapes as a throw.
({Chart chart, Uint8List bytes})? _rewriteInPlace(
  Uint8List bytes,
  Chart old,
  Chart chart,
) {
  final ({String sheet, XlsxRange range})? block = _blockOf(old);
  if (block == null) return null;
  try {
    final XlsxWorkbook book = XlsxWorkbook.open(bytes);
    XlsxSheet? sheet;
    for (final XlsxSheet s in book.sheets) {
      if (s.name.toLowerCase() == block.sheet.toLowerCase()) {
        sheet = s;
        break;
      }
    }
    if (sheet == null) return null;
    final XlsxRange range = block.range;
    int length = 0;
    for (final ChartSeries s in chart.series) {
      final int own = s.categories.values.length > s.values.values.length
          ? s.categories.values.length
          : s.values.values.length;
      if (own > length) length = own;
    }
    final int width = chart.kind == ChartKind.scatter
        ? 2 * chart.series.length
        : 1 + chart.series.length;
    final int lastRow = range.firstRow + length;
    final int lastColumn = range.firstColumn + width - 1;
    final List<XlsxTable> over = <XlsxTable>[
      for (final XlsxTable t in sheet.tables)
        if (t.range == range) t,
    ];
    for (final XlsxTable t in over) {
      if (t.range.lastColumn != lastColumn) return null;
    }
    for (int r = range.firstRow; r <= range.lastRow; r++) {
      if (over.isNotEmpty && r == range.firstRow) continue;
      for (int c = range.firstColumn; c <= range.lastColumn; c++) {
        if (sheet.cellAt(r, c) != null) sheet.setCell(r, c, null);
      }
    }
    final Chart bound = sheet.writeChartData(
      chart,
      range.firstRow,
      range.firstColumn,
    );
    for (final XlsxTable t in over) {
      if (t.range.lastRow == lastRow) continue;
      sheet.resizeTable(
        t.name,
        XlsxRange(t.range.firstRow, t.range.firstColumn, lastRow, lastColumn),
      );
    }
    return (chart: bound, bytes: book.save().bytes);
  } on XlsxReadException {
    return null;
  } on ArgumentError {
    return null;
  } on StateError {
    return null;
  }
}
