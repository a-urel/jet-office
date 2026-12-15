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

/// The type of the relationship from a chart part to its embedded workbook,
/// a package part (decision 0028).
const String chartPackageRelationshipType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/'
    'package';

/// The type of the relationship from a chart part to its chart style part,
/// as Word and Excel write it.
const String chartStyleRelationshipType =
    'http://schemas.microsoft.com/office/2011/relationships/chartStyle';

/// The type of the relationship from a chart part to its chart colour style
/// part, as Word and Excel write it.
const String chartColorStyleRelationshipType =
    'http://schemas.microsoft.com/office/2011/relationships/chartColorStyle';

/// The content type of an embedded workbook, declared as the default of the
/// `xlsx` extension.
const String embeddedWorkbookContentType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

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
    required DrawingChartIds? ids,
    ChartTheme? theme,
  }) : theme = theme ?? ChartTheme.office,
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
/// Its text is empty. A chart read from a file is written as read, and its
/// chart part is saved byte for byte, until it is edited. A chart added with
/// `DocxParagraphCharts.addChart` is written by each save, which gives it its
/// part, its embedded workbook, their relationships and content types and
/// its `wp:docPr` id, and takes them back once the file is written (plan P3,
/// Ruling 6). `DocxRunCharts.replaceChartAt`, `resizeChartAt` and
/// `removeChartAt` put a new drawing in the run's place, or none: a drawing
/// is never changed in place.
final class DocxChartDrawing extends DocxRunContent {
  DocxChartDrawing._(
    this._xml,
    this._part, {
    required this.widthPt,
    required this.heightPt,
    required this.name,
    required this.description,
    required this.floating,
    DocxChartContent? content,
    String? givenName,
    ({int cx, int cy})? extent,
    bool copy = false,
  }) : _content = content,
       _givenName = givenName,
       _extent = extent,
       _copy = copy,
       super(const <KeptAttribute>[]);

  /// The element read; `null` for a chart the API added.
  final OpaqueXml? _xml;

  /// The chart part the drawing names; `null` for a chart the API added.
  final DocxChartPart? _part;

  /// What an added or replaced chart writes; `null` for a chart as read.
  final DocxChartContent? _content;

  /// The name the API gave an added chart, `null` for none (each save names
  /// it `Chart <id>`) and for one read.
  final String? _givenName;

  /// The new `wp:extent` of a read drawing that was resized, in EMU; `null`
  /// for one as read and for an added one.
  final ({int cx, int cy})? _extent;

  /// Whether the drawing is a copy a template section made of one read, so
  /// each save gives it a chart part of its own (plan P3, Ruling 10).
  final bool _copy;

  /// The width in points (`wp:extent`'s `cx`, 12,700 EMU to the point), or
  /// `null` when it is missing or not a non-negative whole number.
  final double? widthPt;

  /// The height in points (`wp:extent`'s `cy`), or `null` as [widthPt].
  final double? heightPt;

  /// The drawing's name (`wp:docPr/@name`), empty when it has none. A chart
  /// added without a name reads empty, and each save names it `Chart <id>`
  /// after the `wp:docPr` id that save gives it.
  final String name;

  /// The drawing's alternative text (`wp:docPr/@descr`), or `null`.
  final String? description;

  /// Whether the chart floats: it is a `wp:anchor`, whose position and
  /// wrapping are kept as read, not a `wp:inline`.
  final bool floating;

  /// The chart part, opened on the first read of [view] or [typed], which
  /// reports a part that does not read as `DocxWarningCode.chartInvalid`,
  /// once for this drawing.
  late final DrawingChart? _chart = _part?.openFor(name);

  /// What the chart shows: an added or replaced chart's, bound to the cells
  /// of its embedded workbook; else what the chart part shows, read in the
  /// colours of the document's theme, `null` when the part is not a chart or
  /// is larger than `DocxReadLimits.maxChartPartBytes`. A kind the library
  /// does not draw reads as a [ChartKind.unsupported] chart.
  ///
  /// The part is read on the first ask, once, and never throws; a part that
  /// does not read, or holds a number that cannot be read, is reported once
  /// as `DocxWarningCode.chartInvalid`.
  Chart? get view => _content?.chart ?? _chart?.chart;

  /// The chart in typed form, or `null` unless writing it again gives the
  /// part as it is: a kind the library writes, read in the Office theme, and
  /// a drawing whose size reads. Its size, name and description are the
  /// drawing's, its language, automatic title and ids the part's. An added
  /// or replaced chart is always typed: its chart, theme, language and
  /// automatic title as written.
  late final DocxChart? typed = _typed();

  DocxChart? _typed() {
    final double? width = widthPt;
    final double? height = heightPt;
    if (width == null || height == null) return null;
    final DocxChartContent? content = _content;
    if (content != null) {
      return DocxChart._read(
        content.chart,
        widthPt: width,
        heightPt: height,
        name: _xml == null ? _givenName : name,
        description: description,
        language: content.language,
        autoTitle: content.autoTitle,
        ids: content.ids,
        theme: content.theme,
      );
    }
    final DrawingChartSpace? space = _chart?.typed;
    if (space == null) return null;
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

/// What a chart added or replaced through the API writes (plan P3, Rulings
/// 5 to 7 and 12): its [chart], bound to the cells of its embedded
/// [workbook], in [theme], [language] and [autoTitle], with [ids] (`null`:
/// those [docxChartPartIds] gives the part's number at save), and what the
/// build found.
///
/// The [workbook] goes in the part [workbookPart] in place of its bytes when
/// it is set (a replace that rewrote the read workbook's block, Q5 (a)),
/// with the chart's [externalData] as read; otherwise each save adds it as a
/// new embedded part, related from the chart part by a new relationship.
final class DocxChartContent {
  /// What a chart writes, as the class says.
  DocxChartContent({
    required this.chart,
    required this.theme,
    required this.language,
    required this.autoTitle,
    required this.workbook,
    this.ids,
    this.workbookPart,
    this.externalData,
    this.valueOmitted = false,
    this.charactersRemoved = false,
    this.dataReplaced = false,
    this.dropStyles = false,
    this.printSettings = false,
    this.lineLabelsAbove = true,
  });

  /// What the chart shows, bound to its embedded workbook.
  final Chart chart;

  /// The theme the part is written in.
  final ChartTheme theme;

  /// The language of the part.
  final String language;

  /// Whether the part shows the automatic title.
  final bool autoTitle;

  /// The embedded workbook's bytes.
  final Uint8List workbook;

  /// The ids the part is written with, or `null` for its number's.
  final DrawingChartIds? ids;

  /// The absolute name of the read embedded workbook part [workbook]
  /// replaces at save, or `null` when each save adds a new one.
  final String? workbookPart;

  /// The `c:externalData` the part keeps, naming [workbookPart]'s
  /// relationship; `null` when [workbookPart] is.
  final DrawingChartExternalData? externalData;

  /// Whether a value that is not finite was left out (`chartValueOmitted`).
  final bool valueOmitted;

  /// Whether characters XML forbids were removed from the chart's text
  /// (`invalidCharactersRemoved`).
  final bool charactersRemoved;

  /// Whether a replace wrote a new workbook because the read one could not
  /// be rewritten (`chartDataReplaced`).
  final bool dataReplaced;

  /// Whether the read part's chart style and colour style relationships go,
  /// as the chart's kind is not the kind the part showed.
  final bool dropStyles;

  /// Whether the part ends in Excel's `c:printSettings`: Word writes none in
  /// a document's part (the owner's `chart_reference.docx`), so an added
  /// chart has none, and a replace keeps what the read part had when it
  /// read typed.
  final bool printSettings;

  /// Whether a line's shown data labels name their position, above the point
  /// ([DrawingChartSpace.lineLabelsAbove]): a replace of a chart whose line
  /// labels named none keeps them so ([lineLabelsAboveAfter]).
  final bool lineLabelsAbove;

  /// The chart part this content writes as `chart{n}.xml`, its
  /// `c:externalData` naming [externalId] when it keeps none of its own.
  DrawingChart part(int n, {String? externalId}) => DrawingChart.created(
    DrawingChartSpace(
      chart: chart,
      language: language,
      ids: ids ?? docxChartPartIds(n, chart.series.length),
      autoTitle: autoTitle,
      externalData:
          externalData ??
          DrawingChartExternalData(externalId ?? 'rId1', autoUpdate: false),
      printSettings: printSettings,
      lineLabelsAbove: lineLabelsAbove,
    ),
    theme,
  );
}

/// The ids a chart part `chart{n}.xml` of a document is written with when its
/// chart has none of its own, for [series] series: those `XlsxSheet.addChart`
/// gives a workbook's part of that number (axes `100000 + 2n` and `100001 +
/// 2n`, the secondary pair `200000 + 2n` and `200001 + 2n`, series `i` the
/// GUID `{00000000-00C1-0000-nnnn-iiiiiiiiiiii}`), so the same calls give the
/// same bytes.
DrawingChartIds docxChartPartIds(int n, int series) => DrawingChartIds(
  categoryAxis: 100000 + 2 * n,
  valueAxis: 100001 + 2 * n,
  secondaryCategoryAxis: 200000 + 2 * n,
  secondaryValueAxis: 200001 + 2 * n,
  series: <String>[
    for (int i = 0; i < series; i++)
      '{00000000-00C1-0000-${n.toString().padLeft(4, '0')}-'
          '${i.toString().padLeft(12, '0')}}',
  ],
);

/// The ids [old] of a part kept for a chart whose part number gives [fresh],
/// as `XlsxSheet.replaceChartAt` keeps them: the series ids [old] has, then
/// [fresh]'s for the series past them; [old]'s primary axis ids when [axes]
/// (the part had axes) and its secondary ones when [secondary], else
/// [fresh]'s.
DrawingChartIds keptChartIds(
  DrawingChartIds old,
  DrawingChartIds fresh, {
  required bool axes,
  required bool secondary,
}) {
  final DrawingChartIds primaryFrom = axes ? old : fresh;
  final DrawingChartIds secondaryFrom = axes && secondary ? old : fresh;
  return DrawingChartIds(
    categoryAxis: primaryFrom.categoryAxis,
    valueAxis: primaryFrom.valueAxis,
    secondaryCategoryAxis: secondaryFrom.secondaryCategoryAxis,
    secondaryValueAxis: secondaryFrom.secondaryValueAxis,
    series: <String>[
      ...old.series.take(fresh.series.length),
      ...fresh.series.skip(old.series.length),
    ],
  );
}

/// The embedded workbook a read chart part names: the `relationshipId` of
/// its package relationship, the absolute `partName` it targets and the
/// part's `bytes`.
typedef DocxChartWorkbook = ({
  String relationshipId,
  String partName,
  Uint8List bytes,
});

/// What a replace of a chart drawing starts from (plan P3, Ruling 7): what
/// it shows now (`view`), its typed space (`typed`, `null` for a part that
/// reads as a view only), the number of its part (`partNumber`, 1 when its
/// name has none or it has no part yet), whether the API added it
/// (`added`), the workbook holding its data now (`workbook`: the read
/// part's, `null` when missing, linked or unreadable; or the bytes an
/// earlier edit built, with a `partName` only when they replace a read
/// part's), the kind the read part showed (`readKind`), and whether an
/// earlier replace already wrote a new workbook (`dataReplaced`).
typedef DocxChartReplaceSource = ({
  Chart? view,
  DrawingChartSpace? typed,
  int partNumber,
  bool added,
  ({String? relationshipId, String? partName, Uint8List bytes})? workbook,
  ChartKind? readKind,
  bool dataReplaced,
});

/// What a replace of [drawing] starts from.
DocxChartReplaceSource chartReplaceSource(DocxChartDrawing drawing) {
  final DocxChartContent? content = drawing._content;
  final DocxChartPart? part = drawing._part;
  final int n = part == null
      ? 1
      : int.tryParse(
              RegExp(
                    r'chart(\d{1,9})\.xml$',
                    caseSensitive: false,
                  ).firstMatch(part.partName)?[1] ??
                  '',
            ) ??
            1;
  final ChartKind? readKind = drawing._chart?.chart?.kind;
  if (content != null) {
    return (
      view: content.chart,
      typed: DrawingChartSpace(
        chart: content.chart,
        language: content.language,
        ids: content.ids ?? docxChartPartIds(n, content.chart.series.length),
        autoTitle: content.autoTitle,
        externalData: content.externalData,
        printSettings: content.printSettings,
        lineLabelsAbove: content.lineLabelsAbove,
      ),
      partNumber: n,
      added: part == null,
      workbook: (
        relationshipId: content.externalData?.relationshipId,
        partName: content.workbookPart,
        bytes: content.workbook,
      ),
      readKind: readKind,
      dataReplaced: content.dataReplaced,
    );
  }
  final DrawingChartSpace? typed = drawing._chart?.typed;
  final DocxChartWorkbook? workbook = part?.workbookFor(
    typed?.externalData?.relationshipId,
  );
  return (
    view: drawing._chart?.chart,
    typed: typed,
    partNumber: n,
    added: false,
    workbook: workbook == null
        ? null
        : (
            relationshipId: workbook.relationshipId,
            partName: workbook.partName,
            bytes: workbook.bytes,
          ),
    readKind: readKind,
    dataReplaced: false,
  );
}

/// The theme [drawing]'s chart is written in when the API added or replaced
/// it; `null` for a chart as read.
ChartTheme? chartContentTheme(DocxChartDrawing drawing) =>
    drawing._content?.theme;

/// [chart] checked as `DocxParagraphCharts.addChart` checks it before
/// anything is built: each side finite, above 0 and at most
/// [maxPictureSidePt] points ([RangeError]), and a [DocxChart.name] and
/// [DocxChart.description] without a character XML forbids
/// ([ArgumentError]).
void checkDocxChart(DocxChart chart) {
  _checkSide(chart.widthPt, 'widthPt');
  _checkSide(chart.heightPt, 'heightPt');
  _checkText(chart.name, 'name');
  _checkText(chart.description, 'description');
}

/// A new chart drawing of [chart], which the API adds, writing [content].
/// The caller checked [chart] ([checkDocxChart]) and built [content].
DocxChartDrawing builtChartDrawing(DocxChart chart, DocxChartContent content) =>
    DocxChartDrawing._(
      null,
      null,
      widthPt: chart.widthPt,
      heightPt: chart.heightPt,
      name: chart.name ?? '',
      description: chart.description,
      floating: false,
      content: content,
      givenName: chart.name,
    );

/// A drawing that shows what [content] writes where [drawing] stood: the
/// same element, part, size, name and description. [drawing] is left as it
/// is: the caller puts the new drawing in its place with a recorded run
/// content edit.
DocxChartDrawing replacedChartDrawing(
  DocxChartDrawing drawing,
  DocxChartContent content,
) => DocxChartDrawing._(
  drawing._xml,
  drawing._part,
  widthPt: drawing.widthPt,
  heightPt: drawing.heightPt,
  name: drawing.name,
  description: drawing.description,
  floating: drawing.floating,
  content: content,
  givenName: drawing._givenName,
  extent: drawing._extent,
  copy: drawing._copy,
);

/// A drawing that shows what [drawing] shows at [widthPt] by [heightPt]
/// points, which the caller checked (finite, above 0, at most
/// [maxPictureSidePt]). A read drawing's `wp:extent` takes the new size in
/// EMU, rounded, and nothing else of it changes.
DocxChartDrawing resizedChartDrawing(
  DocxChartDrawing drawing, {
  required double widthPt,
  required double heightPt,
}) => DocxChartDrawing._(
  drawing._xml,
  drawing._part,
  widthPt: widthPt,
  heightPt: heightPt,
  name: drawing.name,
  description: drawing.description,
  floating: drawing.floating,
  content: drawing._content,
  givenName: drawing._givenName,
  extent: drawing._xml == null
      ? null
      : (cx: _emuOf(widthPt), cy: _emuOf(heightPt)),
  copy: drawing._copy,
);

/// [side] checked as a chart's side: finite, above 0 and at most
/// [maxPictureSidePt] points; a [RangeError] naming [which] otherwise.
double checkChartSide(double side, String which) => _checkSide(side, which);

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
    DocxChartWorkbook? Function(String? relationshipId)? workbook,
  }) : _open = open,
       _report = report,
       _workbook = workbook;

  /// The absolute name of the part, such as `/word/charts/chart1.xml`.
  final String partName;

  final DrawingChart? Function() _open;
  final void Function(String drawingName) _report;
  final DocxChartWorkbook? Function(String? relationshipId)? _workbook;

  /// The embedded workbook of the part: the target of its relationship
  /// [relationshipId] (the one its `c:externalData` names), or of its one
  /// package relationship when that is `null`; `null` when there is none,
  /// it is external (a linked workbook) or no part of the file, or its bytes
  /// cannot be read. Read for a replace only (decision 0028, point 10).
  DocxChartWorkbook? workbookFor(String? relationshipId) =>
      _workbook?.call(relationshipId);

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
}) => DocxChartDrawing._(
  xml,
  part,
  widthPt: widthPt,
  heightPt: heightPt,
  name: name,
  description: description,
  floating: floating,
);

/// A new chart drawing that shows what [chart] shows, for a copy of its run:
/// it keeps the element, its values, its part and what an edit gave it, and
/// is a drawing of its own, reported apart. A save gives the copy its own
/// drawing id, and its own chart part and embedded workbook (plan P3,
/// Ruling 10).
DocxChartDrawing copyOfChartDrawing(DocxChartDrawing chart) =>
    DocxChartDrawing._(
      chart._xml,
      chart._part,
      widthPt: chart.widthPt,
      heightPt: chart.heightPt,
      name: chart.name,
      description: chart.description,
      floating: chart.floating,
      content: chart._content,
      givenName: chart._givenName,
      extent: chart._extent,
      copy: chart._xml != null,
    );

/// The element [chart] keeps, for the writer; `null` for a chart the API
/// added.
OpaqueXml? chartDrawingXml(DocxChartDrawing chart) => chart._xml;

/// The chart part [chart] names, for the save; `null` for a chart the API
/// added.
DocxChartPart? chartDrawingPart(DocxChartDrawing chart) => chart._part;

/// What an added or replaced [chart] writes; `null` for one as read.
DocxChartContent? chartDrawingContent(DocxChartDrawing chart) => chart._content;

/// Whether [chart] is a template copy of a read drawing, which each save
/// gives a chart part of its own.
bool isCopiedChart(DocxChartDrawing chart) => chart._copy;

/// The name the API gave an added [chart], `null` for none and for one read.
String? builtChartName(DocxChartDrawing chart) => chart._givenName;

/// The size [chart] is written at, in EMU: an added chart's size, rounded,
/// or a resized read drawing's new extent; `null` for a read drawing as
/// read, whose `wp:extent` is written as read.
({int cx, int cy})? chartDrawingExtent(DocxChartDrawing chart) {
  if (chart._xml != null) return chart._extent;
  return (cx: _emuOf(chart.widthPt!), cy: _emuOf(chart.heightPt!));
}
