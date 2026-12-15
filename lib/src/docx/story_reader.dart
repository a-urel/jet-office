/// The reader of a story's blocks: paragraphs, tables, rows, cells, content
/// controls and runs.
///
/// Not ported from Quds; written for jet_office.
///
/// [StoryReader] reads the blocks of a body, or of any part that holds blocks
/// as `w:body` does, with the pull reader. It types `w:p`, its `w:pPr` and its
/// runs; a run's `w:rPr`, text, tabs, breaks and carriage returns; `w:tbl`,
/// `w:tr` and `w:tc` with their `w:tblPr`, `w:trPr` and `w:tcPr`, the blocks of
/// a cell being read as those of the story. Everything else is kept as
/// written, in place: other blocks (bookmarks) as opaque
/// blocks, other children of `w:tbl` and `w:tr` (`w:tblGrid`, `w:tblPrEx`,
/// content controls, bookmarks) as kept children, other paragraph children
/// (tracked changes, proofing marks) as opaque inlines, other run children
/// (anchored drawings, `mc:AlternateContent`) as opaque run content, and
/// unknown attributes on `w:tbl`, `w:tr`, `w:tc`, `w:p`, `w:r`, `w:t`,
/// `w:tab`, `w:br` and `w:cr` as kept attributes. A `w:tbl` inside a kept
/// element stays kept. The visible text of an opaque inline is collected while
/// it is captured, so its slice is parsed once, under the part's own depth
/// limit.
///
/// A `w:drawing` that is one inline picture is a `DocxPicture`, read from its
/// captured slice; its image is found lazily through `resolveImage`. One that
/// is one chart is a `DocxChartDrawing` when `resolveChart` finds its part,
/// else opaque.
///
/// `w:fldChar` and `w:instrText` are typed run content that keeps its element;
/// when a paragraph is read, [groupFields] puts each plain field of its inlines
/// in a `DocxField`. `w:bookmarkStart` and `w:bookmarkEnd` children of a
/// paragraph are typed marks. A `w:hyperlink` child of a paragraph is a
/// `DocxHyperlink` whose children are read as a paragraph's (its own fields
/// grouped inside it alone), except that a `w:hyperlink` among them stays
/// opaque: it is captured once, as an opaque inline would be, for its visible
/// text and what a field around it needs to know, and its slice is read again
/// for its inlines.
///
/// A `w:sdt` where a block or an inline stands is a content control when its
/// children are, in order, at most one `w:sdtPr`, at most one `w:sdtEndPr`
/// and one `w:sdtContent`; any other stays opaque, and so does one around a
/// row or a cell. Its content is read as the blocks of a story or the inlines
/// of a paragraph (a `w:hyperlink` in a control in a hyperlink stays opaque).
/// The outermost control is captured, as a hyperlink is, and that one walk
/// ([_ControlScan]) finds for it and for every control inside it what its
/// start cannot tell: whether the form is the strict one, and what a field
/// around it needs to know. Its slice is then read once, the controls inside
/// it with it, so reading costs what the XML is long and not how deep the
/// controls nest. Past [maxReadControlNesting] a control stays opaque in the
/// one around it.
///
/// A property element is typed only before the rows, cells or blocks of its
/// parent, and only the first of its name; one elsewhere is kept in place.
/// A table nested past [maxTableNesting] is refused.
///
/// Locations name the paragraph that failed as the writer's warnings do: a
/// [BlockReader] carries the location prefix of its container, `body` for the
/// main part's body, so a story part can read under its own.
///
/// Elements match by namespace URI and local name, never by prefix.
library;

import '../common/image.dart' show OfficeImage;
import '../opc/ooxml.dart' show Ns;
import '../opc/opaque_xml.dart';
import '../xml/xml_escape.dart';
import '../xml/xml_pull_reader.dart';
import 'content_control_codecs.dart' show contentControlPropertiesSchema;
import 'drawing.dart';
import 'model/blocks.dart';
import 'model/content_controls.dart';
import 'model/edit_sink.dart' show DocxEditSink;
import 'model/inlines.dart';
import 'model/run_content.dart';
import 'paragraph_property_codecs.dart' show paragraphPropertiesSchema;
import 'properties.dart';
import 'property_codec.dart' show parseDecimal;
import 'read_exception.dart';
import 'run_property_codecs.dart' show runPropertiesSchema;
import 'save_ids.dart' show parseOfficeId;
import 'table_property_codecs.dart'
    show
        tableCellPropertiesSchema,
        tablePropertiesSchema,
        tableRowPropertiesSchema;
import 'units.dart' show ptOfTwips;

/// The largest width of a `w:gridCol`, in twips: what `parseDecimal` reads.
const int _maxGridColumnTwips = 999999999;

/// How many content controls the reader types inside one another. A deeper one
/// stays opaque in the one around it, so what reads, writes or walks the model
/// never goes deeper than a file should make it.
const int maxReadControlNesting = 256;

/// One read of the blocks of a story.
final class StoryReader {
  /// Reads a part from [r], naming it in errors, with texts bounded and XML
  /// nested at most [maxDepth] deep. [resolveUrl] gives the target of an
  /// external hyperlink relationship of the part by its id, for the
  /// hyperlinks read, and [resolveImage] the image a picture's `r:embed`
  /// names; `null` when the part has no relationships to ask. [resolveChart]
  /// gives a chart drawing the part its `c:chart` names by its `r:id`
  /// (`null` when it has none) and the drawing's name, or `null` after
  /// reporting the drawing, which then stays opaque; without it every chart
  /// drawing stays opaque.
  StoryReader(
    XmlPullReader r,
    this._partName,
    this._maxTextLength,
    this.maxDepth, {
    String? Function(String id)? resolveUrl,
    OfficeImage? Function(String id)? resolveImage,
    DocxChartPart? Function(String? id, String name)? resolveChart,
  }) : _r = r,
       _resolveUrl = resolveUrl,
       _resolveImage = resolveImage,
       _resolveChart = resolveChart;

  /// The pull reader the story is read from: the part's, or the one over the
  /// slice of a hyperlink or a content control while what it holds is read.
  /// Read it at each use and never keep it across a read of an inline or a
  /// block: the reader swaps it, and puts it back.
  XmlPullReader get r => _r;
  XmlPullReader _r;

  final String? Function(String id)? _resolveUrl;
  final OfficeImage? Function(String id)? _resolveImage;
  final DocxChartPart? Function(String? id, String name)? _resolveChart;
  final String _partName;
  final int _maxTextLength;

  /// The deepest nesting the part's XML may have.
  final int maxDepth;

  /// The body or cell of the paragraph being read, for errors.
  late BlockReader _paragraphIn;

  /// How many tables are open around the element being read.
  int _tableNesting = 0;

  /// What is known of the content controls of the slice [r] is over, and where
  /// the slice starts in it; `null` while [r] is over no control's slice.
  ({_ControlScan scan, int start})? _controls;

  /// How many content controls are open around the element being read.
  int _controlNesting = 0;

  /// How many characters of slices were read a second time, for the
  /// hyperlinks and the content controls typed: what the tests measure the
  /// cost of nesting by.
  int get charactersReadAgain => _charactersReadAgain;
  int _charactersReadAgain = 0;

  /// Reads the block the reader is on, a child of a story's root, of a `w:tc`
  /// or of the `w:sdtContent` of a content control, into [into].
  void readBlock(BlockReader into) {
    final XmlPullReader r = this.r;
    if (isW(r, 'p')) {
      _paragraphIn = into;
      into.blocks.add(_readParagraph());
      into.paragraphs++;
    } else if (isW(r, 'tbl')) {
      into.blocks.add(_readTable('${into.path}/tbl[${into.tables++}]'));
    } else if (isW(r, 'sdt')) {
      into.blocks.add(_readBlockControl(into));
    } else {
      into.blocks.add(opaqueBlock(OpaqueXml.capture(r)));
    }
  }

  /// Reads the `w:sdt` the reader is on, a block of [into].
  DocxBlock _readBlockControl(BlockReader into) {
    final String path = '${into.path}/sdt[${into.controls++}]';
    if (_controls != null) {
      if (_controlHere() == null) return opaqueBlock(OpaqueXml.capture(r));
      return _readBlockControlHere(path);
    }
    final _ControlScan scan = _ControlScan(this);
    final OpaqueXml xml = OpaqueXml.capture(r, onEvent: scan.add);
    if (!scan.outermost.isStrict || _controlNesting >= maxReadControlNesting) {
      return opaqueBlock(xml);
    }
    return _readSlice(xml, scan, () => _readBlockControlHere(path));
  }

  /// Reads the strict `w:sdt` the reader is on, at [path], in the slice of the
  /// outermost.
  DocxBlockContentControl _readBlockControlHere(String path) {
    final List<DocxBlock> blocks = <DocxBlock>[];
    final BlockReader reader = BlockReader(path, blocks);
    final ContentControlData Function(DocxEditSink Function()) data =
        _readControl(() => readBlock(reader));
    return readBlockContentControl(data: data, blocks: blocks);
  }

  /// Reads the `w:sdt` the reader is on, an inline: in a hyperlink, when
  /// [inHyperlink], at any depth.
  DocxInline _readInlineControl({required bool inHyperlink}) {
    if (_controls != null) {
      final _ControlFacts? facts = _controlHere();
      if (facts == null) return _readOpaqueInline();
      return _readInlineControlHere(facts, inHyperlink: inHyperlink);
    }
    final VisibleTextCollector text = VisibleTextCollector();
    final _ControlScan scan = _ControlScan(this);
    final OpaqueXml xml = OpaqueXml.capture(
      r,
      onEvent: (XmlPullReader r) {
        text.add(r);
        if (text.length > _maxTextLength) throw _tooLong();
        scan.add(r);
      },
    );
    final _ControlFacts facts = scan.outermost;
    if (!facts.isStrict || _controlNesting >= maxReadControlNesting) {
      return opaqueInline(
        xml,
        text: text.text,
        holdsRuns: facts.holdsRuns,
        breaksFields: facts.breaksFields,
      );
    }
    return _readSlice(
      xml,
      scan,
      () => _readInlineControlHere(facts, inHyperlink: inHyperlink),
    );
  }

  /// Reads the strict `w:sdt` the reader is on, which [facts] describes, in the
  /// slice of the outermost.
  DocxInlineContentControl _readInlineControlHere(
    _ControlFacts facts, {
    required bool inHyperlink,
  }) {
    final List<DocxInline> inlines = <DocxInline>[];
    final ContentControlData Function(DocxEditSink Function()) data =
        _readControl(() => inlines.add(_readInline(inHyperlink: inHyperlink)));
    return readInlineContentControl(
      data: data,
      inlines: groupFields(inlines),
      holdsRuns: facts.holdsRuns,
      breaksFields: facts.breaksFields,
    );
  }

  /// What the scan found of the `w:sdt` the reader is on, in the slice of the
  /// outermost; `null` when it must stay opaque.
  _ControlFacts? _controlHere() {
    final ({_ControlScan scan, int start}) controls = _controls!;
    final _ControlFacts facts = controls.scan.at(r.eventStart - controls.start);
    return facts.isStrict && _controlNesting < maxReadControlNesting
        ? facts
        : null;
  }

  /// Reads the children of the strict `w:sdt` the reader is on, calling
  /// [onChild] on each child of its `w:sdtContent`, and gives what the
  /// control keeps of the rest.
  ContentControlData Function(DocxEditSink Function() sink) _readControl(
    void Function() onChild,
  ) {
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    final Map<String, String> namespaces = r.declaredNamespaces;
    PropertyContainer? properties;
    OpaqueXml? endProperties;
    List<KeptAttribute> contentAttributes = const <KeptAttribute>[];
    Map<String, String> contentNamespaces = const <String, String>{};
    _controlNesting++;
    eachChild(r, () {
      switch (r.localName) {
        case 'sdtPr':
          properties = PropertyContainer.read(
            r,
            contentControlPropertiesSchema,
          );
        case 'sdtEndPr':
          endProperties = OpaqueXml.capture(r);
        default:
          contentAttributes = List<KeptAttribute>.unmodifiable(
            keepAttributes(r),
          );
          contentNamespaces = r.declaredNamespaces;
          eachChild(r, onChild);
      }
    });
    _controlNesting--;
    return (DocxEditSink Function() sink) => ContentControlData(
      properties: properties ?? const PropertyContainer.empty(),
      endProperties: endProperties,
      attributes: attributes,
      namespaces: namespaces,
      contentAttributes: contentAttributes,
      contentNamespaces: contentNamespaces,
      sink: sink,
    );
  }

  /// Runs [read] with [r] on the start of the element [xml] captured, which
  /// [scan] knows the content controls of when it is one.
  T _readSlice<T>(OpaqueXml xml, _ControlScan? scan, T Function() read) {
    final XmlPullReader outer = _r;
    final ({_ControlScan scan, int start})? outerControls = _controls;
    _charactersReadAgain += xml.xml.length;
    _r = readerOfCaptured(xml, maxDepth);
    _controls = scan == null ? null : (scan: scan, start: _r.eventStart);
    try {
      return read();
    } finally {
      _r = outer;
      _controls = outerControls;
    }
  }

  /// Reads the `w:tbl` the reader is on, at the location [path].
  DocxTable _readTable(String path) {
    if (_tableNesting == maxTableNesting) {
      throw DocxReadException(
        DocxReadFailure.limitExceeded,
        'Limit table nesting ($maxTableNesting) exceeded by $path.',
        part: _partName,
      );
    }
    _tableNesting++;
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    PropertyContainer? properties;
    List<double?>? grid;
    final List<Object> children = <Object>[];
    int rows = 0;
    eachChild(r, () {
      if (isW(r, 'tr')) {
        children.add(_readRow('$path/tr[${rows++}]'));
      } else if (rows == 0 && properties == null && isW(r, 'tblPr')) {
        children.add(
          properties = PropertyContainer.read(r, tablePropertiesSchema),
        );
      } else if (rows == 0 && grid == null && isW(r, 'tblGrid')) {
        final List<double?> columns = <double?>[];
        children.add(_captureGrid(columns));
        grid = List<double?>.unmodifiable(columns);
      } else {
        children.add(OpaqueXml.capture(r));
      }
    });
    _tableNesting--;
    return readTable(
      properties: properties ?? const PropertyContainer.empty(),
      attributes: attributes,
      gridColumnsPt: grid,
      children: children,
    );
  }

  /// Captures the `w:tblGrid` the reader is on, adding the width of each
  /// `w:gridCol` child to [columns] in the same walk, and keeping the text of
  /// each other child for a grid written with new widths.
  TableGrid _captureGrid(List<double?> columns) {
    final int depth = r.depth;
    final Map<String, String> declared = <String, String>{};
    final List<String> kept = <String>[];
    int? keptStart;
    final OpaqueXml xml = OpaqueXml.capture(
      r,
      onEvent: (XmlPullReader r) {
        if (r.eventType == XmlEventType.startElement) {
          if (r.depth == depth) {
            declared.addAll(r.declaredNamespaces);
          } else if (r.depth == depth + 1) {
            if (isW(r, 'gridCol')) {
              final int? twips = parseDecimal(
                r.getAttribute('w', namespaceUri: Ns.w),
                min: 0,
                max: _maxGridColumnTwips,
              );
              columns.add(twips == null ? null : ptOfTwips(twips));
            } else if (r.isEmptyElement) {
              kept.add(r.sourceText(r.eventStart, r.eventEnd));
            } else {
              keptStart = r.eventStart;
            }
          }
        } else if (r.eventType == XmlEventType.endElement &&
            r.depth == depth &&
            keptStart != null) {
          kept.add(r.sourceText(keptStart!, r.eventEnd));
          keptStart = null;
        }
      },
    );
    return TableGrid(xml, Map<String, String>.unmodifiable(declared), kept);
  }

  /// Reads the `w:tr` the reader is on, at the location [path].
  DocxTableRow _readRow(String path) {
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    PropertyContainer? properties;
    final List<Object> children = <Object>[];
    int cells = 0;
    eachChild(r, () {
      if (isW(r, 'tc')) {
        children.add(_readCell('$path/tc[${cells++}]'));
      } else if (cells == 0 && properties == null && isW(r, 'trPr')) {
        children.add(
          properties = PropertyContainer.read(r, tableRowPropertiesSchema),
        );
      } else {
        children.add(OpaqueXml.capture(r));
      }
    });
    return readTableRow(
      properties: properties ?? const PropertyContainer.empty(),
      attributes: attributes,
      children: children,
    );
  }

  /// Reads the `w:tc` the reader is on, at the location [path].
  ///
  /// Only a first child `w:tcPr` is the cell's properties: the writer puts
  /// them first, so one anywhere else stays a block, in place.
  DocxTableCell _readCell(String path) {
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    PropertyContainer? properties;
    final List<DocxBlock> blocks = <DocxBlock>[];
    final BlockReader reader = BlockReader(path, blocks);
    eachChild(r, () {
      if (properties == null && blocks.isEmpty && isW(r, 'tcPr')) {
        properties = PropertyContainer.read(r, tableCellPropertiesSchema);
      } else {
        readBlock(reader);
      }
    });
    return readTableCell(
      properties: properties ?? const PropertyContainer.empty(),
      attributes: attributes,
      blocks: blocks,
    );
  }

  /// Reads the `w:p` the reader is on.
  DocxParagraph _readParagraph() {
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    PropertyContainer? properties;
    final List<DocxInline> inlines = <DocxInline>[];
    eachChild(r, () {
      if (properties == null && isW(r, 'pPr')) {
        properties = PropertyContainer.read(r, paragraphPropertiesSchema);
      } else {
        inlines.add(_readInline(inHyperlink: false));
      }
    });
    return readParagraph(
      properties: properties ?? const PropertyContainer.empty(),
      attributes: attributes,
      inlines: groupFields(inlines),
    );
  }

  /// Reads the inline the reader is on, a child of a paragraph or of a content
  /// control there or, when [inHyperlink], one inside a hyperlink.
  DocxInline _readInline({required bool inHyperlink}) {
    final XmlPullReader r = this.r;
    if (isW(r, 'r')) return _readRun();
    if (isW(r, 'bookmarkStart')) return _readBookmarkStart();
    if (isW(r, 'bookmarkEnd')) return _readBookmarkEnd();
    if (!inHyperlink && isW(r, 'hyperlink')) return _readHyperlink();
    if (isW(r, 'sdt')) return _readInlineControl(inHyperlink: inHyperlink);
    return _readOpaqueInline();
  }

  /// Reads the `w:hyperlink` the reader is on: captured as an opaque inline
  /// is, for what a field around it needs to know (and its text bound), then
  /// its slice read again for its start tag and its inlines.
  DocxHyperlink _readHyperlink() {
    final DocxOpaqueInline captured = _readOpaqueInline();
    return _readSlice(opaqueInlineXml(captured), null, () {
      final XmlPullReader r = this.r;
      final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
        keepAttributes(r),
      );
      final List<DocxInline> inlines = <DocxInline>[];
      eachChild(r, () => inlines.add(_readInline(inHyperlink: true)));
      return readHyperlink(
        attributes: attributes,
        inlines: groupFields(inlines),
        resolveUrl: _resolveUrl,
        holdsRuns: opaqueInlineHoldsRuns(captured),
        breaksFields: opaqueInlineBreaksFields(captured),
      );
    });
  }

  /// The bookmark id the reader's element states: `null` unless `w:id` is a
  /// non-negative whole number.
  int? _bookmarkId() => parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w));

  /// Reads the `w:bookmarkStart` the reader is on, keeping its element.
  DocxBookmarkStart _readBookmarkStart() {
    final int? id = _bookmarkId();
    final String name = r.getAttribute('name', namespaceUri: Ns.w) ?? '';
    return readBookmarkStart(OpaqueXml.capture(r), id, name);
  }

  /// Reads the `w:bookmarkEnd` the reader is on, keeping its element.
  DocxBookmarkEnd _readBookmarkEnd() {
    final int? id = _bookmarkId();
    return readBookmarkEnd(OpaqueXml.capture(r), id);
  }

  /// Captures the inline the reader is on, collecting in the same walk its
  /// visible text and what a field around it needs to know of it.
  DocxOpaqueInline _readOpaqueInline() {
    final VisibleTextCollector text = VisibleTextCollector();
    bool holdsRuns = false;
    bool unpaired = false;
    int open = 0;
    final OpaqueXml xml = OpaqueXml.capture(
      r,
      onEvent: (XmlPullReader r) {
        text.add(r);
        if (text.length > _maxTextLength) throw _tooLong();
        if (r.eventType != XmlEventType.startElement) return;
        if (isW(r, 'r') || isW(r, 'fldSimple')) {
          holdsRuns = true;
        } else if (isW(r, 'fldChar')) {
          switch (_fieldMarkType(r)) {
            case DocxFieldMarkType.begin:
              open++;
            case DocxFieldMarkType.separate:
              if (open == 0) unpaired = true;
            case DocxFieldMarkType.end:
              if (open == 0) unpaired = true;
              if (open > 0) open--;
            case null:
              unpaired = true;
          }
        }
      },
    );
    return opaqueInline(
      xml,
      text: text.text,
      holdsRuns: holdsRuns,
      breaksFields: unpaired || open > 0,
    );
  }

  /// What the `w:fldChar` [r] is on marks, or `null` when it is no mark.
  DocxFieldMarkType? _fieldMarkType(XmlPullReader r) =>
      switch (r.getAttribute('fldCharType', namespaceUri: Ns.w)) {
        'begin' => DocxFieldMarkType.begin,
        'separate' => DocxFieldMarkType.separate,
        'end' => DocxFieldMarkType.end,
        _ => null,
      };

  /// Reads the `w:r` the reader is on.
  DocxRun _readRun() {
    final XmlPullReader r = this.r;
    final List<KeptAttribute> attributes = List<KeptAttribute>.unmodifiable(
      keepAttributes(r),
    );
    PropertyContainer? properties;
    final List<DocxRunContent> content = <DocxRunContent>[];
    eachChild(r, () {
      if (r.namespaceUri != Ns.w) {
        content.add(opaqueRunContent(OpaqueXml.capture(r)));
        return;
      }
      switch (r.localName) {
        case 'rPr' when properties == null:
          properties = PropertyContainer.read(r, runPropertiesSchema);
        case 't':
          final List<KeptAttribute> kept = keepAttributes(r);
          content.add(readText(_readText(), kept));
        case 'tab':
          content.add(readTab(keepAttributes(r)));
          r.skip();
        case 'br':
          content.add(_readBreak());
          r.skip();
        case 'cr':
          content.add(readCarriageReturn(keepAttributes(r)));
          r.skip();
        case 'fldChar':
          final DocxFieldMarkType? type = _fieldMarkType(r);
          final OpaqueXml xml = OpaqueXml.capture(r);
          content.add(
            type == null ? opaqueRunContent(xml) : readFieldMark(type, xml),
          );
        case 'instrText':
          content.add(_readInstruction());
        case 'drawing':
          content.add(_readDrawing());
        default:
          content.add(opaqueRunContent(OpaqueXml.capture(r)));
      }
    });
    return readRun(
      properties: properties ?? const PropertyContainer.empty(),
      attributes: attributes,
      content: content,
    );
  }

  /// Reads the `w:drawing` the reader is on: a picture when it is an inline
  /// one ([readInlineDrawing]), a chart when it is one ([readChartDrawing])
  /// whose part is found, else opaque; either way it keeps its element.
  DocxRunContent _readDrawing() {
    final OpaqueXml xml = OpaqueXml.capture(r);
    final InlineDrawing? drawing = readInlineDrawing(
      readerOfCaptured(xml, maxDepth),
    );
    if (drawing == null) return _readChart(xml);
    return readPicture(
      xml,
      widthPt: drawing.widthPt,
      heightPt: drawing.heightPt,
      name: drawing.name,
      description: drawing.description,
      embedId: drawing.embedId,
      resolveImage: _resolveImage,
    );
  }

  /// The chart drawing [xml] holds when its part is found, else opaque
  /// content of [xml].
  DocxRunContent _readChart(OpaqueXml xml) {
    final DocxChartPart? Function(String?, String)? resolve = _resolveChart;
    if (resolve == null) return opaqueRunContent(xml);
    final ChartDrawingFrame? frame = readChartDrawing(
      readerOfCaptured(xml, maxDepth),
    );
    if (frame == null) return opaqueRunContent(xml);
    final DocxChartPart? part = resolve(frame.chartId, frame.name);
    if (part == null) return opaqueRunContent(xml);
    return readChart(
      xml,
      part,
      widthPt: frame.widthPt,
      heightPt: frame.heightPt,
      name: frame.name,
      description: frame.description,
      floating: frame.floating,
    );
  }

  /// The `w:instrText` the reader is on, kept as read, with its own character
  /// data decoded and joined.
  DocxFieldInstruction _readInstruction() {
    final StringBuffer text = StringBuffer();
    final int depth = r.depth;
    final OpaqueXml xml = OpaqueXml.capture(
      r,
      onEvent: (XmlPullReader r) {
        final XmlEventType type = r.eventType;
        if ((type == XmlEventType.characters || type == XmlEventType.cdata) &&
            r.depth == depth) {
          text.write(r.text);
          if (text.length > _maxTextLength) throw _tooLong();
        }
      },
    );
    return readFieldInstruction(text.toString(), xml);
  }

  /// The `w:br` the reader is on; the reader stays on it.
  ///
  /// `w:type` `page` and `column` are typed and not kept. Any other value,
  /// such as `textWrapping`, reads as a line break and is kept as written.
  DocxBreak _readBreak() {
    final XmlPullReader r = this.r;
    final DocxBreakType type = switch (r.getAttribute(
      'type',
      namespaceUri: Ns.w,
    )) {
      'page' => DocxBreakType.page,
      'column' => DocxBreakType.column,
      _ => DocxBreakType.line,
    };
    List<KeptAttribute> kept = keepAttributes(r);
    if (type != DocxBreakType.line) {
      kept = <KeptAttribute>[
        for (final KeptAttribute a in kept)
          if (a.namespaceUri != Ns.w || !a.qualifiedName.endsWith(':type')) a,
      ];
    }
    return readBreak(type, kept);
  }

  /// The character data of the `w:t` the reader is on, entities and CDATA
  /// decoded and joined, leaving the reader on its end event. Child
  /// elements, which the schema does not allow, are skipped.
  String _readText() {
    final XmlPullReader r = this.r;
    if (r.isEmptyElement) {
      r.next();
      return '';
    }
    final StringBuffer buffer = StringBuffer();
    final int depth = r.depth;
    while (r.next()) {
      final XmlEventType type = r.eventType;
      if (type == XmlEventType.endElement && r.depth < depth) break;
      if (type == XmlEventType.characters || type == XmlEventType.cdata) {
        buffer.write(r.text);
        if (buffer.length > _maxTextLength) throw _tooLong();
      } else if (type == XmlEventType.startElement) {
        r.skip();
      }
    }
    return buffer.toString();
  }

  /// The `limitExceeded` failure of a text in the paragraph being read,
  /// named as a warning names it (`body/p[i]`,
  /// `body/tbl[i]/tr[j]/tc[k]/p[m]`, `body/sdt[i]/p[j]`): other blocks do not
  /// shift the index.
  DocxReadException _tooLong() => DocxReadException(
    DocxReadFailure.limitExceeded,
    'Limit maxTextLength ($_maxTextLength) exceeded by '
    '${_paragraphIn.path}/p[${_paragraphIn.paragraphs}].',
    part: _partName,
  );
}

/// What one walk over an outermost `w:sdt` finds of it and of every `w:sdt`
/// inside it, by where each starts in the slice.
final class _ControlScan {
  _ControlScan(this._reader);

  final StoryReader _reader;
  final Map<int, _ControlFacts> _facts = <int, _ControlFacts>{};

  /// The controls open where the walk is, innermost last.
  final List<_ControlFacts> _open = <_ControlFacts>[];
  int _start = -1;

  /// How many fields are open where the walk is, from the start of the slice:
  /// below 0 after the end of one that began before it.
  int _fields = 0;

  /// What was found of the element the walk was over.
  _ControlFacts get outermost => _facts[0]!;

  /// What was found of the `w:sdt` that starts [offset] into the slice.
  _ControlFacts at(int offset) => _facts[offset]!;

  /// Takes the event [r] is on: `onEvent` of [OpaqueXml.capture].
  void add(XmlPullReader r) {
    switch (r.eventType) {
      case XmlEventType.startElement:
        if (_start < 0) _start = r.eventStart;
        if (_open.isNotEmpty) _open.last.child(r);
        if (isW(r, 'sdt')) {
          final _ControlFacts facts = _ControlFacts(r.depth, _fields);
          _facts[r.eventStart - _start] = facts;
          _open.add(facts);
        } else if (isW(r, 'r') || isW(r, 'fldSimple')) {
          if (_open.isNotEmpty) _open.last.holdsRuns = true;
        } else if (isW(r, 'fldChar')) {
          _field(_reader._fieldMarkType(r));
        }
      case XmlEventType.endElement:
        // The end event of an element is one level above its start.
        if (_open.isNotEmpty && r.depth < _open.last.depth) _close();
      default:
        break;
    }
  }

  void _field(DocxFieldMarkType? type) {
    final _ControlFacts inner = _open.last;
    switch (type) {
      case DocxFieldMarkType.begin:
        _fields++;
      case DocxFieldMarkType.separate:
        // It needs an open field, as an end does.
        inner.reach(_fields - 1);
      case DocxFieldMarkType.end:
        inner.reach(--_fields);
      case null:
        inner.hasBadMark = true;
    }
  }

  void _close() {
    final _ControlFacts closed = _open.removeLast();
    closed.close(_fields);
    if (_open.isEmpty) return;
    final _ControlFacts around = _open.last..reach(closed._lowest);
    around
      ..hasBadMark = around.hasBadMark || closed.hasBadMark
      ..holdsRuns = around.holdsRuns || closed.holdsRuns;
  }
}

/// What a [_ControlScan] finds of one `w:sdt`.
final class _ControlFacts {
  _ControlFacts(this.depth, int fields)
    : _fieldsAtStart = fields,
      _lowest = fields;

  /// How deep the element is.
  final int depth;

  final int _fieldsAtStart;

  /// The fewest fields open inside the element.
  int _lowest;

  /// How far the children came: 1 past a `w:sdtPr`, 2 past a `w:sdtEndPr`, 3
  /// past the `w:sdtContent`, and 4 past a child that does not belong there.
  int _stage = 0;

  /// Whether a `w:fldChar` inside names no kind of mark.
  bool hasBadMark = false;

  /// Whether a run or a `w:fldSimple` is inside the element.
  bool holdsRuns = false;

  /// Whether the field marks inside the element do not pair among themselves.
  bool breaksFields = false;

  /// Whether the children are those of the strict form, in its order.
  bool get isStrict => _stage == 3;

  /// Takes the element [r] starts, at any depth inside.
  void child(XmlPullReader r) {
    if (r.depth != depth + 1 || _stage == 4) return;
    final int stage = switch (r.localName) {
      'sdtPr' => 1,
      'sdtEndPr' => 2,
      'sdtContent' => 3,
      _ => 4,
    };
    _stage = r.namespaceUri == Ns.w && stage > _stage ? stage : 4;
  }

  /// Records that [fields] were open inside the element.
  void reach(int fields) {
    if (fields < _lowest) _lowest = fields;
  }

  /// Records that the element ends with [fields] open.
  void close(int fields) {
    breaksFields =
        hasBadMark || _lowest < _fieldsAtStart || fields != _fieldsAtStart;
  }
}

/// The blocks of a story, a cell or a content control being read, with the
/// location of the container and the count of each kind of block that has a location.
final class BlockReader {
  /// Reads into [blocks] under the location [path].
  BlockReader(this.path, this.blocks);

  /// The location of the container, such as `body`.
  final String path;

  /// The blocks read so far.
  final List<DocxBlock> blocks;

  /// How many paragraphs were read.
  int paragraphs = 0;

  /// How many tables were read.
  int tables = 0;

  /// How many content controls were read, those that stay opaque too.
  int controls = 0;
}

/// The bookmark marks and the [carriedMarkNames] marks inside the opaque
/// `w:fldSimple` [field], in document order, read as the reader reads them
/// from a paragraph (each keeps its element), for a fill that replaces
/// [field] whole to put back after its value. Runs, `w:del` and `w:moveFrom`
/// are not looked into: they hold the old result. [field]'s slice is read
/// again, nested at most [maxDepth] deep; it was read under the part's limit
/// already.
List<DocxInline> marksInSimpleField(DocxOpaqueInline field, int maxDepth) {
  final XmlPullReader r = readerOfCaptured(opaqueInlineXml(field), maxDepth);
  final List<DocxInline> out = <DocxInline>[];
  void walk() {
    eachChild(r, () {
      if (isW(r, 'bookmarkStart')) {
        final int? id = parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w));
        final String name = r.getAttribute('name', namespaceUri: Ns.w) ?? '';
        out.add(readBookmarkStart(OpaqueXml.capture(r), id, name));
      } else if (isW(r, 'bookmarkEnd')) {
        final int? id = parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w));
        out.add(readBookmarkEnd(OpaqueXml.capture(r), id));
      } else if (r.namespaceUri == Ns.w &&
          carriedMarkNames.contains(r.localName)) {
        out.add(opaqueInline(OpaqueXml.capture(r), text: ''));
      } else if (isW(r, 'r') || isW(r, 'del') || isW(r, 'moveFrom')) {
        r.skip();
      } else {
        walk();
      }
    });
  }

  walk();
  return out;
}

/// Whether the element [r] is on is `w:<localName>`.
bool isW(XmlPullReader r, String localName) =>
    r.namespaceUri == Ns.w && r.localName == localName;

/// Calls [onChild] with [r] on the start of each child element of the
/// element [r] is on; [onChild] must leave [r] on that child's end event.
/// Character data, comments and processing instructions between the
/// children are dropped. Leaves [r] on the element's end event.
void eachChild(XmlPullReader r, void Function() onChild) {
  if (r.isEmptyElement) {
    r.next();
    return;
  }
  final int depth = r.depth;
  while (r.next()) {
    final XmlEventType type = r.eventType;
    if (type == XmlEventType.endElement && r.depth < depth) return;
    if (type == XmlEventType.startElement) onChild();
  }
}

/// A reader over the element [xml] captured from a part, under a root that
/// declares the bindings the element inherited, so its prefixes resolve as
/// they did in the part. It is left on the element's start tag.
///
/// The wrapping root is one level the part did not have, so [maxDepth] is
/// raised by one: an element read at the depth limit in the part reads again.
XmlPullReader readerOfCaptured(OpaqueXml xml, int maxDepth) {
  final StringBuffer source = StringBuffer('<r');
  xml.inheritedNamespaces.forEach((String prefix, String uri) {
    source
      ..write(prefix.isEmpty ? ' xmlns="' : ' xmlns:$prefix="')
      ..write(escapeXmlAttribute(scrubXmlText(uri).text))
      ..write('"');
  });
  source
    ..write('>')
    ..write(xml.xml)
    ..write('</r>');
  final XmlPullReader r = XmlPullReader(
    source.toString(),
    maxDepth: maxDepth + 1,
  );
  r.nextTag();
  r.nextTag();
  return r;
}
