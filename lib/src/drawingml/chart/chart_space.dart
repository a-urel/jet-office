/// The typed form of a chart part: [DrawingChartSpace], a `jet_charts_core`
/// [Chart] with what a `c:chartSpace` part holds beyond it, and the names of
/// the part.
///
/// Not ported from Quds; written for jet_office.
///
/// Beyond the chart, the typed form carries the language of the part, the
/// axis ids (four with a secondary axis), each series' `c16:uniqueId`,
/// whether the chart shows Excel's automatic title (ruling R3 of C1) and the
/// part's `c:externalData`, the relationship to its embedded workbook, which
/// every chart Word writes holds (decision 0028, point 3).
/// Everything else the writer writes is fixed, as Excel for Mac writes it. A
/// part read from a file is offered in this form only when writing the form
/// gives the part again.
///
/// This layer imports `opc`, `xml`, `common`, `jet_charts_core` and `jet_core`
/// only, never `xlsx` or `docx` (decisions 0014 and 0015).
library;

import 'package:jet_charts_core/jet_charts_core.dart';

/// The DrawingML chart namespace, the one of the `c:` prefix.
const String drawingChartNamespace =
    'http://schemas.openxmlformats.org/drawingml/2006/chart';

/// The content type of a chart part.
const String drawingChartContentType =
    'application/vnd.openxmlformats-officedocument.drawingml.chart+xml';

/// The type of the relationship from a drawing (or a document) to a chart
/// part.
const String drawingChartRelationshipType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart';

/// A `c16:uniqueId` value: a GUID in braces.
final RegExp _seriesId = RegExp(
  r'^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-'
  r'[0-9A-Fa-f]{12}\}$',
);

/// Whether [id] is a series id [DrawingChartIds] may hold: a GUID in braces,
/// such as `{00000000-8918-7940-9A01-4B67489FEBC8}`, in either case.
bool isDrawingChartSeriesId(String id) => _seriesId.hasMatch(id);

/// The ids a chart part gives its axes and series.
///
/// Excel picks the axis ids and the series' unique ids at random when it makes
/// a chart and keeps them when it saves; a part read back keeps the ones it
/// had. Value equality.
final class DrawingChartIds {
  /// Creates the ids. [series] is kept as given; it must not be modified
  /// afterwards.
  ///
  /// `series[i]` is the `c16:uniqueId` value of series `i`, with its braces
  /// (`{00000000-8918-7940-9A01-4B67489FEBC8}`); a series past the end of the
  /// list is written without a `c:extLst`.
  const DrawingChartIds({
    this.categoryAxis = 500000001,
    this.valueAxis = 500000002,
    this.secondaryCategoryAxis = 500000003,
    this.secondaryValueAxis = 500000004,
    this.series = const <String>[],
  });

  /// The `c:axId` of the category axis, or of a scatter chart's x axis.
  final int categoryAxis;

  /// The `c:axId` of the value axis, or of a scatter chart's y axis.
  final int valueAxis;

  /// The `c:axId` of the secondary category axis, written only for a chart
  /// with a secondary axis.
  final int secondaryCategoryAxis;

  /// The `c:axId` of the secondary value axis, written only for a chart with
  /// a secondary axis.
  final int secondaryValueAxis;

  /// The `c16:uniqueId` of each series, in series order.
  final List<String> series;

  @override
  bool operator ==(Object other) {
    if (other is! DrawingChartIds ||
        categoryAxis != other.categoryAxis ||
        valueAxis != other.valueAxis ||
        secondaryCategoryAxis != other.secondaryCategoryAxis ||
        secondaryValueAxis != other.secondaryValueAxis ||
        series.length != other.series.length) {
      return false;
    }
    for (int i = 0; i < series.length; i++) {
      if (series[i] != other.series[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    categoryAxis,
    valueAxis,
    secondaryCategoryAxis,
    secondaryValueAxis,
    Object.hashAll(series),
  );

  @override
  String toString() =>
      'DrawingChartIds($categoryAxis, $valueAxis, $secondaryCategoryAxis, '
      '$secondaryValueAxis, ${series.length} series)';
}

/// A part's `c:externalData`: the id of its relationship to the workbook that
/// holds the chart's data (an embedded package, or a linked file), and its
/// `c:autoUpdate`.
///
/// The relationship itself belongs to the host's part: this layer writes and
/// reads the id only (decision 0028, point 3). Value equality.
final class DrawingChartExternalData {
  /// Creates the element naming relationship [relationshipId], with a
  /// `c:autoUpdate` of [autoUpdate], or none when it is `null`.
  ///
  /// Word writes `rId3` (after its chart style and colour style parts,
  /// `rId1` and `rId2`) and `autoUpdate` off for a chart's embedded workbook
  /// (the owner's `chart_reference.docx`).
  const DrawingChartExternalData(this.relationshipId, {this.autoUpdate});

  /// The `r:id` of the element: the id of a relationship of the chart part.
  final String relationshipId;

  /// The `val` of the element's `c:autoUpdate`, or `null` when it has none.
  final bool? autoUpdate;

  @override
  bool operator ==(Object other) =>
      other is DrawingChartExternalData &&
      relationshipId == other.relationshipId &&
      autoUpdate == other.autoUpdate;

  @override
  int get hashCode => Object.hash(relationshipId, autoUpdate);

  @override
  String toString() => 'DrawingChartExternalData($relationshipId, $autoUpdate)';
}

/// A chart part in typed form: the chart and what the part holds beyond it.
///
/// Value equality.
final class DrawingChartSpace {
  /// Creates the typed form of a part that shows [chart].
  ///
  /// [language] is the part's `c:lang` and the `lang` of its text, such as
  /// `en-US` or `tr-TR`. [autoTitle] asks for Excel's automatic title (a
  /// title without text, which Excel shows as the series name); it is ignored
  /// when [chart] has a title. [externalData] is the part's `c:externalData`,
  /// none when `null` (Excel's parts in a workbook have none).
  /// [printSettings] writes Excel's `c:printSettings` at the end of the part,
  /// as Excel writes it in a workbook; Word writes none in a document's part
  /// (the owner's `chart_reference.docx`). [lineLabelsAbove] names the
  /// position of a line series' shown data labels.
  DrawingChartSpace({
    required this.chart,
    this.language = 'en-US',
    this.ids = const DrawingChartIds(),
    this.autoTitle = false,
    this.externalData,
    this.printSettings = true,
    this.lineLabelsAbove = true,
  });

  /// The chart the part shows.
  final Chart chart;

  /// The language of the part and of its text.
  final String language;

  /// The axis and series ids.
  final DrawingChartIds ids;

  /// Whether the part shows Excel's automatic title when [chart] has no
  /// title.
  final bool autoTitle;

  /// The part's `c:externalData`, or `null` when it has none.
  final DrawingChartExternalData? externalData;

  /// Whether the part ends in Excel's `c:printSettings` (page margins of
  /// 0.75 and 0.7 inches, an empty header and footer and page setup).
  final bool printSettings;

  /// Whether the shown data labels of each line series name their position,
  /// `c:dLblPos t`: above the point, where the app draws them. `false` writes
  /// none, as Excel does, which then draws them right of the point; the
  /// reader gives it for such a part, so that it still reads typed. It says
  /// nothing about a chart without a labelled line, which reads as `true`.
  final bool lineLabelsAbove;

  @override
  bool operator ==(Object other) =>
      other is DrawingChartSpace &&
      chart == other.chart &&
      language == other.language &&
      ids == other.ids &&
      autoTitle == other.autoTitle &&
      externalData == other.externalData &&
      printSettings == other.printSettings &&
      lineLabelsAbove == other.lineLabelsAbove;

  @override
  int get hashCode => Object.hash(
    chart,
    language,
    ids,
    autoTitle,
    externalData,
    printSettings,
    lineLabelsAbove,
  );

  @override
  String toString() => 'DrawingChartSpace($chart, $language)';
}

/// The [DrawingChartSpace.lineLabelsAbove] of a part that shows [next] in
/// place of [old], the typed form of the chart it replaces (`null` when that
/// one did not read typed or there is none).
///
/// `false` only when [old] showed labels on its lines without naming their
/// position and [next] shows labels on lines too: the caller changed
/// something else, so the labels stay where Excel had them (decision 0009).
bool lineLabelsAboveAfter(DrawingChartSpace? old, Chart next) =>
    old == null || old.lineLabelsAbove || !_showsLineLabels(next);

/// Whether [chart] shows data labels on a series drawn as a line.
bool _showsLineLabels(Chart chart) =>
    chart.dataLabels.visible &&
    switch (chart.kind) {
      ChartKind.line => chart.series.isNotEmpty,
      ChartKind.combination => chart.series.any(
        (ChartSeries s) => s.kind == ChartKind.line,
      ),
      _ => false,
    };

/// A problem with a chart part's data that the writer or the reader got past.
///
/// Data problems are reported, never thrown; the hosts (an XLSX workbook, a
/// DOCX document) turn each into a warning of their own.
enum DrawingChartIssue {
  /// The part could not be read as a chart.
  unreadable,

  /// The part shows a kind of chart the model does not draw.
  unsupportedKind,

  /// A number in the part could not be read.
  badNumber,

  /// A value was `NaN` or infinite, and was left out.
  nonFiniteValue,

  /// Text held characters XML 1.0 forbids, and they were dropped.
  invalidCharacter,
}
