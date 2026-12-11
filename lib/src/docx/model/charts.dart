/// Charts in a document (C3, decision 0028): [DocxChart], a chart to add and
/// the typed form of a read one, and [DocxChartDrawing], the run content a
/// chart drawing reads as.
///
/// Not ported from Quds; written for jet_office. It is a part of the run
/// content's library because [DocxRunContent] is sealed.
///
/// A chart drawing is a `w:drawing` holding one `wp:inline` or one
/// `wp:anchor` (not inside `mc:AlternateContent`) whose one graphic holds one
/// `c:chart` naming, by its `r:id`, an internal chart relationship of the
/// part the drawing is in to a part of the file (plan P2, Ruling 1). It is
/// written as read, and its chart part is copied byte for byte: reading it
/// changes nothing in the file.
///
/// The chart part is read lazily (decision 0007: it is untrusted), once per
/// part, in the colours of the document's theme, by the DrawingML layer
/// ([DrawingChart]); a part whose entry declares, or that holds, more than
/// `DocxReadLimits.maxChartPartBytes` is not read. Reading never throws for
/// the part.
part of 'run_content.dart';

/// A chart in a document: what it shows, its size and what its part holds
/// beyond the chart.
///
/// Value equality over every field. The ids of a chart read from a part (its
/// axis and series ids) are not a field and take no part in equality, as
/// `XlsxChart`'s.
final class DocxChart {
  /// A chart showing [chart], [widthPt] by [heightPt] points (432 by 252 by
  /// default, 6 by 3.5 inches).
  ///
  /// [name] is the drawing's name (`wp:docPr/@name`), `null` for the default,
  /// and [description] its alternative text. [theme] is the theme the part is
  /// written in, the Office theme when `null`. [language] is the part's
  /// language and the language of its text, such as `en-US` or `tr-TR`.
  /// [autoTitle] asks for the automatic title (the series name) when [chart]
  /// has no title.
  DocxChart(
    this.chart, {
    this.widthPt = 432,
    this.heightPt = 252,
    this.name,
    this.description,
    ChartTheme? theme,
    this.language = 'en-US',
    this.autoTitle = false,
  }) : theme = theme ?? ChartTheme.office,
       _ids = null;

  DocxChart._read(
    this.chart, {
    required this.widthPt,
    required this.heightPt,
    required this.name,
    required this.description,
    required this.language,
    required this.autoTitle,
    required DrawingChartIds ids,
  }) : theme = ChartTheme.office,
       _ids = ids;

  /// What the chart shows.
  final Chart chart;

  /// The width in points.
  final double widthPt;

  /// The height in points.
  final double heightPt;

  /// The drawing's name, or `null` for the default.
  final String? name;

  /// The drawing's alternative text, or `null`.
  final String? description;

  /// The theme the part is written in.
  final ChartTheme theme;

  /// The language of the part and of its text.
  final String language;

  /// Whether the part shows the automatic title when [chart] has no title.
  final bool autoTitle;

  /// The ids of the part this chart was read from, or `null`.
  final DrawingChartIds? _ids;

  @override
  bool operator ==(Object other) =>
      other is DocxChart &&
      chart == other.chart &&
      widthPt == other.widthPt &&
      heightPt == other.heightPt &&
      name == other.name &&
      description == other.description &&
      theme == other.theme &&
      language == other.language &&
      autoTitle == other.autoTitle;

  @override
  int get hashCode => Object.hash(
    chart,
    widthPt,
    heightPt,
    name,
    description,
    theme,
    language,
    autoTitle,
  );

  @override
  String toString() =>
      'DocxChart($chart, $widthPt x $heightPt, name: $name, '
      'language: $language)';
}

/// The ids of the part [chart] was read from, or `null` for a chart made
/// with [DocxChart.new].
DrawingChartIds? docxChartIds(DocxChart chart) => chart._ids;

/// A chart drawing: a `w:drawing` holding one `wp:inline` or `wp:anchor`
/// whose graphic is one chart. An anchored picture, a chart inside
/// `mc:AlternateContent`, a drawing of several graphics and a chart whose
/// relationship is broken are [DocxOpaqueRunContent].
///
/// Its text is empty. It is written as read, and its chart part is saved
/// byte for byte.
final class DocxChartDrawing extends DocxRunContent {
  DocxChartDrawing._read(
    this._xml,
    this._part, {
    required this.widthPt,
    required this.heightPt,
    required this.name,
    required this.description,
    required this.floating,
  }) : super(const <KeptAttribute>[]);

  /// The element read.
  final OpaqueXml _xml;

  /// The chart part the drawing names.
  final DocxChartPart _part;

  /// The width in points (`wp:extent`'s `cx`, 12,700 EMU to the point), or
  /// `null` when it is missing or not a non-negative whole number.
  final double? widthPt;

  /// The height in points (`wp:extent`'s `cy`), or `null` as [widthPt].
  final double? heightPt;

  /// The drawing's name (`wp:docPr/@name`), empty when it has none.
  final String name;

  /// The drawing's alternative text (`wp:docPr/@descr`), or `null`.
  final String? description;

  /// Whether the chart floats: it is a `wp:anchor`, whose position and
  /// wrapping are kept as read, not a `wp:inline`.
  final bool floating;

  /// The chart part, opened on the first read of [view] or [typed], which
  /// reports a part that does not read as `DocxWarningCode.chartInvalid`,
  /// once for this drawing.
  late final DrawingChart? _chart = _part.openFor(name);

  /// What the chart part shows, read in the colours of the document's theme;
  /// `null` when the part is not a chart or is larger than
  /// `DocxReadLimits.maxChartPartBytes`. A kind the library does not draw
  /// reads as a [ChartKind.unsupported] chart.
  ///
  /// The part is read on the first ask, once, and never throws; a part that
  /// does not read, or holds a number that cannot be read, is reported once
  /// as `DocxWarningCode.chartInvalid`.
  Chart? get view => _chart?.chart;

  /// The chart in typed form, or `null` unless writing it again gives the
  /// part as it is: a kind the library writes, read in the Office theme, and
  /// a drawing whose size reads. Its size, name and description are the
  /// drawing's, its language, automatic title and ids the part's.
  late final DocxChart? typed = _typed();

  DocxChart? _typed() {
    final DrawingChartSpace? space = _chart?.typed;
    final double? width = widthPt;
    final double? height = heightPt;
    if (space == null || width == null || height == null) return null;
    return DocxChart._read(
      space.chart,
      widthPt: width,
      heightPt: height,
      name: name,
      description: description,
      language: space.language,
      autoTitle: space.autoTitle,
      ids: space.ids,
    );
  }

  @override
  String toString() => 'DocxChartDrawing($name)';
}

/// The chart part a chart drawing read from a story names: its [partName]
/// (absolute), how to open it and how to report it.
///
/// The document makes one per part and opens the part once for every drawing
/// that names it.
final class DocxChartPart {
  /// The chart part [partName], opened by [open] (`null` when it is larger
  /// than the cap or its bytes cannot be read), each drawing's problem
  /// reported by [report] with the drawing's name.
  DocxChartPart(
    this.partName, {
    required DrawingChart? Function() open,
    required void Function(String drawingName) report,
  }) : _open = open,
       _report = report;

  /// The absolute name of the part, such as `/word/charts/chart1.xml`.
  final String partName;

  final DrawingChart? Function() _open;
  final void Function(String drawingName) _report;

  /// The part opened for the drawing [drawingName], which is reported when
  /// the part does not open, does not read as a chart or holds a number that
  /// cannot be read.
  DrawingChart? openFor(String drawingName) {
    final DrawingChart? chart = _open();
    final List<DrawingChartIssue> issues =
        chart?.issues ?? const <DrawingChartIssue>[];
    if (chart == null ||
        issues.contains(DrawingChartIssue.unreadable) ||
        issues.contains(DrawingChartIssue.badNumber)) {
      _report(drawingName);
    }
    return chart;
  }
}

/// A chart drawing read from the `w:drawing` [xml] captured, naming [part]:
/// [widthPt], [heightPt], [name], [description] and [floating] as
/// `readChartDrawing` found them.
DocxChartDrawing readChart(
  OpaqueXml xml,
  DocxChartPart part, {
  required double? widthPt,
  required double? heightPt,
  required String name,
  required String? description,
  required bool floating,
}) => DocxChartDrawing._read(
  xml,
  part,
  widthPt: widthPt,
  heightPt: heightPt,
  name: name,
  description: description,
  floating: floating,
);

/// A new chart drawing that shows what [chart] shows, for a copy of its run:
/// it keeps the element, its values and its part, and is a drawing of its
/// own, reported apart. A save gives the copy its own drawing id.
DocxChartDrawing copyOfChartDrawing(DocxChartDrawing chart) =>
    DocxChartDrawing._read(
      chart._xml,
      chart._part,
      widthPt: chart.widthPt,
      heightPt: chart.heightPt,
      name: chart.name,
      description: chart.description,
      floating: chart.floating,
    );

/// The element [chart] keeps, for the writer.
OpaqueXml chartDrawingXml(DocxChartDrawing chart) => chart._xml;

/// The chart part [chart] names, for the save.
DocxChartPart chartDrawingPart(DocxChartDrawing chart) => chart._part;
