/// The inline picture of WordprocessingML: the writer of a built one and the
/// reader of what a `w:drawing` that holds one `wp:inline` showing one
/// `pic:pic` states.
///
/// The writer, [writeInlineDrawing], is ported from Quds:
/// `packages/quds_office_engine/lib/src/word/serial/word_drawing_io.dart`
/// (`WordDrawingIo.writeInline` and the inline branch of
/// `_writeAnchorOrInline`), commit `15c5d29`. Changed in the port: it writes
/// the `wp:inline` alone, which the story writer puts in its `w:drawing` and
/// run, not a whole paragraph; the anchored (floating) branch, wrapping,
/// shadow, outline, cropping and the aspect lock switch are left out (plan
/// D5, Ruling 15: a built picture is inline, its aspect locked, its effect
/// extent zero); `descr` is written only when given, not repeated from the
/// name; `pic:cNvPr` repeats the `wp:docPr` id instead of `0`; the `pic:pic`
/// is written by the DrawingML layer both formats share ([writeDrawingPic]);
/// and the `wp`, `a`, `pic` and `r` prefixes are declared where the
/// bindings above do not have them, as Word declares `a` and `pic`.
///
/// The reader is not ported; written for jet_office. [readInlineDrawing]
/// tells a picture from every other drawing (an anchor, a chart, a shape, a
/// group, several objects) so that only a picture is typed (plan D5, Ruling
/// 5). It reads the size, the name and the description the model shows, and
/// the id of the relationship that names the media; the `pic` itself is read
/// by the shared DrawingML layer ([readDrawingPic]).
library;

import '../drawingml/picture.dart';
import '../opc/ooxml.dart' show Ns;
import '../opc/opaque_xml.dart';
import '../xml/xml_escape.dart';
import '../xml/xml_pull_reader.dart';
import '../xml/xml_writer.dart';

/// EMU per point: 914,400 per inch over 72.
const int emuPerPoint = 12700;

final RegExp _wholeNumber = RegExp(r'^[0-9]{1,15}$');

/// The namespace of `a:`, DrawingML's main one.
const String _drawingMain = Ns.drawingMain;

/// What a built inline picture writes: its `wp:docPr` `id` (which
/// `pic:cNvPr` repeats), `name` and `description`, the id of the
/// relationship of its part that names its media (`embedId`, none when
/// `null`), and its size in EMU, `cx` by `cy`.
typedef BuiltInlineDrawing = ({
  int id,
  String name,
  String? description,
  String? embedId,
  int cx,
  int cy,
});

/// Writes the `wp:inline` of [picture] to [w], as Word writes a picture it
/// inserts: no distance from the text, the size in `wp:extent` and in the
/// picture's `a:xfrm`, a zero effect extent, the aspect locked, and the
/// media's relationship in `a:blip/@r:embed`.
///
/// [declaredAbove] is the prefix to namespace bindings in scope where it is
/// written. `wp` is declared on `wp:inline`, `a` on `a:graphicFrameLocks` and
/// on `a:graphic`, and `pic` and `r` on `pic:pic`, each only when
/// [declaredAbove] does not bind it to its namespace; a prefix bound to
/// another namespace is bound again there. The name and the description take
/// plain XML escaping: the caller has refused characters XML forbids.
void writeInlineDrawing(
  XmlWriter w,
  BuiltInlineDrawing picture, {
  Map<String, String> declaredAbove = const <String, String>{},
}) {
  bool bound(String prefix, String uri) => declaredAbove[prefix] == uri;
  final bool declareA = !bound('a', _drawingMain);
  w.start('wp:inline');
  if (!bound('wp', Ns.wp)) w.attribute('xmlns:wp', Ns.wp);
  w
    ..attribute('distT', '0')
    ..attribute('distB', '0')
    ..attribute('distL', '0')
    ..attribute('distR', '0')
    ..empty('wp:extent', <String, String>{
      'cx': '${picture.cx}',
      'cy': '${picture.cy}',
    })
    ..empty('wp:effectExtent', const <String, String>{
      'l': '0',
      't': '0',
      'r': '0',
      'b': '0',
    })
    ..empty('wp:docPr', <String, String>{
      'id': '${picture.id}',
      'name': picture.name,
      if (picture.description != null) 'descr': picture.description!,
    })
    ..start('wp:cNvGraphicFramePr')
    ..empty('a:graphicFrameLocks', <String, String>{
      if (declareA) 'xmlns:a': _drawingMain,
      'noChangeAspect': '1',
    })
    ..end()
    ..start('a:graphic');
  if (declareA) w.attribute('xmlns:a', _drawingMain);
  w
    ..start('a:graphicData')
    ..attribute('uri', drawingPictureNamespace);
  writeDrawingPic(
    w,
    DrawingPic(
      id: picture.id,
      name: picture.name,
      description: picture.description,
      embedId: picture.embedId,
    ),
    prefix: 'pic',
    extent: (cx: picture.cx, cy: picture.cy),
    namespaces: <String, String>{
      if (!bound('pic', drawingPictureNamespace))
        'pic': drawingPictureNamespace,
      if (!bound('r', Ns.rel)) 'r': Ns.rel,
    },
  );
  w
    ..end()
    ..end()
    ..end();
}

/// What an inline picture states.
typedef InlineDrawing = ({
  double? widthPt,
  double? heightPt,
  String name,
  String? description,
  String? embedId,
});

/// Reads the `w:drawing` [r] is on, or `null` when it is not an inline
/// picture: it must have exactly one element child, a `wp:inline` with
/// exactly one `a:graphic`, which holds exactly one `a:graphicData`, with
/// exactly one element child, a `pic:pic` whose `cNvPr` has a whole number
/// `id`.
///
/// The size is `wp:extent`'s `cx` and `cy` in points, each `null` when it is
/// not a non-negative whole number of EMU or the element is missing; the
/// name is `wp:docPr`'s `name` (empty when absent) and the description its
/// `descr`. `embedId` is the `r:embed` of the picture's blip,
/// `null` for none (a linked picture has an `r:link` and none). Throws
/// nothing for what the file holds; [r] must be on a start element and is
/// consumed to the element's end, or past what it read.
InlineDrawing? readInlineDrawing(XmlPullReader r) => _readDrawing(r, 'inline');

/// Reads the `w:drawing` [r] is on as [readInlineDrawing] does, but for an
/// anchored (floating) picture: its one element child must be a `wp:anchor`,
/// which holds what `wp:inline` holds there besides its position and
/// wrapping. `null` when it is not one; [r] is consumed as there.
InlineDrawing? readAnchoredDrawing(XmlPullReader r) =>
    _readDrawing(r, 'anchor');

InlineDrawing? _readDrawing(XmlPullReader r, String wrapper) {
  if (r.eventType != XmlEventType.startElement || r.isEmptyElement) {
    return null;
  }
  final int depth = r.depth;
  int children = 0;
  InlineDrawing? found;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    children++;
    if (children == 1 &&
        r.localName == wrapper &&
        r.namespaceUri == Ns.wp &&
        !r.isEmptyElement) {
      found = _readInline(r);
    } else {
      r.skip();
    }
  }
  return children == 1 ? found : null;
}

InlineDrawing? _readInline(XmlPullReader r) {
  final int depth = r.depth;
  double? widthPt;
  double? heightPt;
  bool extent = false;
  String? name;
  String? description;
  DrawingPic? pic;
  int graphics = 0;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    if (r.localName == 'extent' && r.namespaceUri == Ns.wp && !extent) {
      extent = true;
      widthPt = _points(r.getAttribute('cx'));
      heightPt = _points(r.getAttribute('cy'));
    } else if (r.localName == 'docPr' && r.namespaceUri == Ns.wp) {
      name ??= r.getAttribute('name') ?? '';
      description ??= r.getAttribute('descr');
    } else if (r.localName == 'graphic' && r.namespaceUri == Ns.drawingMain) {
      // A second graphic is not one picture: the drawing stays opaque.
      if (++graphics == 1 && !r.isEmptyElement) pic = _readGraphic(r);
    }
    r.skip();
  }
  if (pic == null || graphics != 1) return null;
  return (
    widthPt: widthPt,
    heightPt: heightPt,
    name: name ?? '',
    description: description,
    embedId: pic.embedId,
  );
}

/// The `pic` of the `a:graphic` [r] is on, when it holds one
/// `a:graphicData` and that holds the `pic` and nothing else; [r] is left on
/// the graphic's end.
DrawingPic? _readGraphic(XmlPullReader r) {
  final int depth = r.depth;
  DrawingPic? pic;
  int data = 0;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth == depth + 1 &&
        r.localName == 'graphicData' &&
        r.namespaceUri == Ns.drawingMain &&
        ++data == 1 &&
        !r.isEmptyElement) {
      pic = _readGraphicData(r);
    }
    r.skip();
  }
  return data == 1 ? pic : null;
}

DrawingPic? _readGraphicData(XmlPullReader r) {
  final int depth = r.depth;
  int children = 0;
  DrawingPic? pic;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    children++;
    if (children == 1 &&
        r.localName == 'pic' &&
        r.namespaceUri == drawingPictureNamespace) {
      pic = readDrawingPic(r);
    } else {
      r.skip();
    }
  }
  return children == 1 ? pic : null;
}

double? _points(String? emu) {
  if (emu == null || !_wholeNumber.hasMatch(emu)) return null;
  return int.parse(emu) / emuPerPoint;
}

/// The DrawingML chart namespace: a chart's `a:graphicData/@uri` and the
/// namespace of `c:chart`.
const String chartGraphicNamespace =
    'http://schemas.openxmlformats.org/drawingml/2006/chart';

/// What a chart drawing states (C3, plan P2, Rulings 1 and 2): the size in
/// points and the name and description, as [InlineDrawing] has them,
/// whether it floats (a `wp:anchor`), and the `r:id` of its `c:chart`,
/// `null` when it has none.
typedef ChartDrawingFrame = ({
  double? widthPt,
  double? heightPt,
  String name,
  String? description,
  bool floating,
  String? chartId,
});

/// Reads the `w:drawing` [r] is on, or `null` when it is not a chart
/// drawing: it must have exactly one element child, a `wp:inline` or a
/// `wp:anchor` with exactly one `a:graphic`, which holds exactly one
/// `a:graphicData` whose `uri` is [chartGraphicNamespace] and whose one
/// element child is a `c:chart` (any prefix).
///
/// The size, name and description read as [readInlineDrawing] reads them;
/// `chartId` is the `c:chart`'s `r:id`. Throws nothing for what the file
/// holds; [r] must be on a start element and is consumed to the element's
/// end, or past what it read.
ChartDrawingFrame? readChartDrawing(XmlPullReader r) {
  if (r.eventType != XmlEventType.startElement || r.isEmptyElement) {
    return null;
  }
  final int depth = r.depth;
  int children = 0;
  ChartDrawingFrame? found;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    children++;
    final bool inline = r.localName == 'inline';
    if (children == 1 &&
        (inline || r.localName == 'anchor') &&
        r.namespaceUri == Ns.wp &&
        !r.isEmptyElement) {
      found = _readChartFrame(r, floating: !inline);
    } else {
      r.skip();
    }
  }
  return children == 1 ? found : null;
}

ChartDrawingFrame? _readChartFrame(XmlPullReader r, {required bool floating}) {
  final int depth = r.depth;
  double? widthPt;
  double? heightPt;
  bool extent = false;
  String? name;
  String? description;
  ({String? id})? chart;
  int graphics = 0;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    if (r.localName == 'extent' && r.namespaceUri == Ns.wp && !extent) {
      extent = true;
      widthPt = _points(r.getAttribute('cx'));
      heightPt = _points(r.getAttribute('cy'));
    } else if (r.localName == 'docPr' && r.namespaceUri == Ns.wp) {
      name ??= r.getAttribute('name') ?? '';
      description ??= r.getAttribute('descr');
    } else if (r.localName == 'graphic' && r.namespaceUri == Ns.drawingMain) {
      // A second graphic is not one chart: the drawing stays opaque.
      if (++graphics == 1 && !r.isEmptyElement) chart = _readChartGraphic(r);
    }
    r.skip();
  }
  if (chart == null || graphics != 1) return null;
  return (
    widthPt: widthPt,
    heightPt: heightPt,
    name: name ?? '',
    description: description,
    floating: floating,
    chartId: chart.id,
  );
}

/// The `r:id` of the one `c:chart` of the `a:graphic` [r] is on, when it
/// holds one `a:graphicData` of the chart `uri` holding that and nothing
/// else; [r] is left on the graphic's end.
({String? id})? _readChartGraphic(XmlPullReader r) {
  final int depth = r.depth;
  ({String? id})? chart;
  int data = 0;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth == depth + 1 &&
        r.localName == 'graphicData' &&
        r.namespaceUri == Ns.drawingMain &&
        ++data == 1 &&
        r.getAttribute('uri') == chartGraphicNamespace &&
        !r.isEmptyElement) {
      chart = _readChartData(r);
    }
    r.skip();
  }
  return data == 1 ? chart : null;
}

({String? id})? _readChartData(XmlPullReader r) {
  final int depth = r.depth;
  int children = 0;
  ({String? id})? chart;
  while (r.next()) {
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (r.eventType != XmlEventType.startElement) continue;
    if (r.depth != depth + 1) {
      r.skip();
      continue;
    }
    children++;
    if (children == 1 &&
        r.localName == 'chart' &&
        r.namespaceUri == chartGraphicNamespace) {
      chart = (id: r.getAttribute('id', namespaceUri: Ns.rel));
    }
    r.skip();
  }
  return children == 1 ? chart : null;
}

/// What an added chart's drawing writes (C3, plan P3, Ruling 6): its
/// `wp:docPr` `id`, `name` and `description`, the id of the chart
/// relationship of its part (`chartId`, none when `null`), and its size in
/// EMU, `cx` by `cy`.
typedef BuiltChartDrawing = ({
  int id,
  String name,
  String? description,
  String? chartId,
  int cx,
  int cy,
});

/// Writes the `wp:inline` of the added [chart] to [w], as Word writes a chart
/// it inserts: no distance from the text, the size in `wp:extent`, a zero
/// effect extent, an empty `wp:cNvGraphicFramePr`, and one `a:graphic`
/// holding one `c:chart` that names the chart relationship.
///
/// Word's own frame (the owner's `chart_reference.docx`, Word for Mac
/// 16.114.4) is this one but for three things it adds, which this writer
/// leaves out: `wp14:anchorId` and `wp14:editId` (random ids under
/// `mc:Ignorable`), an effect extent of the chart's 1 point border on the
/// right and bottom (`r="12700" b="12700"`, which Word computes again), and
/// `w:noProof` on the run. Word writes no `a:graphicFrameLocks` and no
/// distance from the text, and names a chart `Chart N` (`Grafik N` in
/// Turkish) by a counter of its own (`docs/docx-model.md`, "Charts").
///
/// [declaredAbove] is the prefix to namespace bindings in scope where it is
/// written. `wp` is declared on `wp:inline`, `a` on `a:graphic`, and `c` and
/// `r` on `c:chart`, each only when [declaredAbove] does not bind it to its
/// namespace. The name and the description take plain XML escaping: the
/// caller has refused characters XML forbids.
void writeChartInline(
  XmlWriter w,
  BuiltChartDrawing chart, {
  Map<String, String> declaredAbove = const <String, String>{},
}) {
  bool bound(String prefix, String uri) => declaredAbove[prefix] == uri;
  w.start('wp:inline');
  if (!bound('wp', Ns.wp)) w.attribute('xmlns:wp', Ns.wp);
  w
    ..attribute('distT', '0')
    ..attribute('distB', '0')
    ..attribute('distL', '0')
    ..attribute('distR', '0')
    ..empty('wp:extent', <String, String>{
      'cx': '${chart.cx}',
      'cy': '${chart.cy}',
    })
    ..empty('wp:effectExtent', const <String, String>{
      'l': '0',
      't': '0',
      'r': '0',
      'b': '0',
    })
    ..empty('wp:docPr', <String, String>{
      'id': '${chart.id}',
      'name': chart.name,
      if (chart.description != null) 'descr': chart.description!,
    })
    ..empty('wp:cNvGraphicFramePr', const <String, String>{})
    ..start('a:graphic');
  if (!bound('a', _drawingMain)) w.attribute('xmlns:a', _drawingMain);
  w
    ..start('a:graphicData')
    ..attribute('uri', chartGraphicNamespace)
    ..empty('c:chart', <String, String>{
      if (!bound('c', chartGraphicNamespace)) 'xmlns:c': chartGraphicNamespace,
      if (!bound('r', Ns.rel)) 'xmlns:r': Ns.rel,
      if (chart.chartId != null) 'r:id': chart.chartId!,
    })
    ..end()
    ..end()
    ..end();
}

/// Writes the read chart drawing [drawing] to [w] with its `wp:extent` set
/// to [extent] (EMU) when given, and its `c:chart/@r:id` set to [chartId]
/// when given; nothing else changes (plan P3, Rulings 8 and 10). Position,
/// wrapping, effect extent and every other attribute and element stay as
/// read. The prefixes the drawing uses and the bindings [declaredAbove]
/// lacks are declared on its start tag, as [OpaqueXml.writeTo] declares
/// them.
void writeRewrittenChartDrawing(
  XmlWriter w,
  OpaqueXml drawing, {
  ({int cx, int cy})? extent,
  String? chartId,
  Map<String, String> declaredAbove = const <String, String>{},
}) {
  final XmlPullReader r = _readerOver(drawing);
  final StringBuffer out = StringBuffer();
  int copied = r.eventEnd;
  void flush(int to) {
    if (to > copied) out.write(r.sourceText(copied, to));
  }

  final List<(String, String)> open = <(String, String)>[];
  bool sized = false;
  while (r.next()) {
    final XmlEventType type = r.eventType;
    if (type == XmlEventType.endElement) {
      if (r.depth == 0) break;
      if (r.eventEnd - r.eventStart != 2 && open.isNotEmpty) open.removeLast();
      continue;
    }
    if (type != XmlEventType.startElement) continue;
    final String ns = r.namespaceUri;
    final String name = r.localName;
    final (String, String)? parent = open.lastOrNull;
    _Edit? edit;
    if (open.length == 2 &&
        ns == Ns.wp &&
        name == 'extent' &&
        extent != null &&
        !sized) {
      sized = true;
      edit = _Edit()
        ..set('', 'cx', '${extent.cx}')
        ..set('', 'cy', '${extent.cy}');
    } else if (ns == chartGraphicNamespace &&
        name == 'chart' &&
        parent == (_drawingMain, 'graphicData') &&
        chartId != null) {
      edit = _Edit()..set(Ns.rel, 'id', chartId);
    }
    if (edit != null) {
      final String? tag = edit.startTag(r);
      if (tag != null) {
        flush(r.eventStart);
        out.write(tag);
        copied = r.eventEnd;
      }
    }
    if (!r.isEmptyElement) open.add((ns, name));
  }
  flush(r.eventStart);
  w.raw(_withDeclarations(out.toString(), drawing, declaredAbove));
}

/// What [writeRewrittenDrawing] gives a read picture's drawing for a new
/// image (T3, plan P1, Rulings 7 and 8): the box, `cx` by `cy` EMU, which
/// `wp:extent` and the picture's `a:xfrm/a:ext` take; the [description],
/// which `wp:docPr/@descr` becomes (removed when `null`); and whether the
/// `wp:docPr/@name` held a template tag, so it becomes `Picture <id>`
/// after the drawing's `wp:docPr/@id` as read ([renameFromTag]).
final class DrawingImageRewrite {
  /// A rewrite to a box of [cx] by [cy] EMU (each at least 1), with
  /// [description] and [renameFromTag] as the class says.
  const DrawingImageRewrite({
    required this.cx,
    required this.cy,
    this.description,
    this.renameFromTag = false,
  });

  /// The width of the box in EMU.
  final int cx;

  /// The height of the box in EMU.
  final int cy;

  /// The new alternative text, or `null` to remove it.
  final String? description;

  /// Whether `wp:docPr/@name` held the tag and becomes `Picture <id>`.
  final bool renameFromTag;
}

/// The Word 2010 drawing namespace, of `wp14:sizeRelH` and `wp14:sizeRelV`.
const String _wp14 =
    'http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing';

/// Writes the `w:drawing` [drawing], a read picture's (a `wp:inline` or a
/// `wp:anchor` showing one `pic:pic`), to [w] with [rewrite] applied, and
/// nothing else changed (plan P1, Ruling 8):
///
/// - `wp:extent` and the `a:ext` of the picture's `a:xfrm` take the box,
///   except in a drawing sized relative to the page (`wp14:sizeRelH` or
///   `wp14:sizeRelV`), which keeps its size;
/// - `wp:docPr/@descr` becomes the description or goes, and `@name` becomes
///   `Picture <id>` when [DrawingImageRewrite.renameFromTag];
/// - `pic:cNvPr/@descr` and `@name` follow the `wp:docPr` attribute they
///   were equal to as read (a `descr` both lacked stays absent there);
/// - `a:blip/@r:embed` becomes [embedId] (goes when `null`), `a:blip/@r:link`
///   goes, and every `a:ext` of the blip's `a:extLst` that names a part by an
///   attribute of the relationships namespace (`asvg:svgBlip`,
///   `a14:imgProps`) goes, as it would show the old image.
///
/// Position, wrapping, effect extent, crop, rotation, border, blip effects
/// and every other extension are written as read. The prefixes the drawing
/// uses and the bindings [declaredAbove] lack are declared on its start tag,
/// as [OpaqueXml.writeTo] declares them.
void writeRewrittenDrawing(
  XmlWriter w,
  OpaqueXml drawing,
  DrawingImageRewrite rewrite, {
  required String? embedId,
  Map<String, String> declaredAbove = const <String, String>{},
}) {
  final _DrawingFacts facts = _drawingFacts(drawing);
  final XmlPullReader r = _readerOver(drawing);
  final StringBuffer out = StringBuffer();
  int copied = r.eventEnd;
  void flush(int to) {
    if (to > copied) out.write(r.sourceText(copied, to));
  }

  final bool resize = !facts.sizeRelative;
  final String cx = '${rewrite.cx}';
  final String cy = '${rewrite.cy}';
  final String? newName = rewrite.renameFromTag
      ? renamedPictureName(facts.docPrId)
      : null;
  // The namespace and local name of each open element, innermost last.
  final List<(String, String)> open = <(String, String)>[];
  while (r.next()) {
    final XmlEventType type = r.eventType;
    if (type == XmlEventType.endElement) {
      if (r.depth == 0) break;
      if (r.eventEnd - r.eventStart != 2 && open.isNotEmpty) open.removeLast();
      continue;
    }
    if (type != XmlEventType.startElement) continue;
    final String ns = r.namespaceUri;
    final String name = r.localName;
    final (String, String)? parent = open.lastOrNull;
    final (String, String)? grand = open.length > 1
        ? open[open.length - 2]
        : null;
    final int depth = open.length;
    if (facts.droppedExtensions.contains(r.eventStart)) {
      flush(r.eventStart);
      r.skip();
      copied = r.eventEnd;
      continue;
    }
    _Edit? edit;
    if (depth == 2 && ns == Ns.wp && name == 'extent' && resize) {
      edit = _Edit()
        ..set('', 'cx', cx)
        ..set('', 'cy', cy);
    } else if (depth == 2 && ns == Ns.wp && name == 'docPr') {
      edit = _Edit()..set('', 'descr', rewrite.description);
      if (newName != null) edit.set('', 'name', newName);
    } else if (ns == drawingPictureNamespace &&
        name == 'cNvPr' &&
        parent == (drawingPictureNamespace, 'nvPicPr')) {
      edit = _Edit();
      final String? descr = r.getAttribute('descr', namespaceUri: '');
      if (descr != null && descr == facts.docPrDescr) {
        edit.set('', 'descr', rewrite.description);
      }
      final String? own = r.getAttribute('name', namespaceUri: '');
      if (newName != null && own != null && own == facts.docPrName) {
        edit.set('', 'name', newName);
      }
    } else if (ns == _drawingMain &&
        name == 'blip' &&
        parent == (drawingPictureNamespace, 'blipFill')) {
      edit = _Edit()
        ..set(Ns.rel, 'embed', embedId)
        ..set(Ns.rel, 'link', null);
    } else if (ns == _drawingMain &&
        name == 'ext' &&
        parent == (_drawingMain, 'xfrm') &&
        grand == (drawingPictureNamespace, 'spPr') &&
        resize) {
      edit = _Edit()
        ..set('', 'cx', cx)
        ..set('', 'cy', cy);
    }
    if (edit != null) {
      final String? tag = edit.startTag(r);
      if (tag != null) {
        flush(r.eventStart);
        out.write(tag);
        copied = r.eventEnd;
      }
    }
    if (!r.isEmptyElement) open.add((ns, name));
  }
  flush(r.eventStart);
  w.raw(_withDeclarations(out.toString(), drawing, declaredAbove));
}

/// What [writeRewrittenDrawing] reads of a drawing before it writes it.
final class _DrawingFacts {
  bool sizeRelative = false;
  String? docPrId;
  String? docPrName;
  String? docPrDescr;
  int? extentCx;
  int? extentCy;

  /// The source offsets, in [_readerOver]'s text, of the blip extensions
  /// that name another image.
  final Set<int> droppedExtensions = <int>{};
}

_DrawingFacts _drawingFacts(OpaqueXml drawing) {
  final _DrawingFacts facts = _DrawingFacts();
  final XmlPullReader r = _readerOver(drawing);
  final List<(String, String)> open = <(String, String)>[];
  // The start of the blip extension open, and whether it names a part.
  int? extension;
  int extensionDepth = 0;
  bool docPr = false;
  bool extent = false;
  while (r.next()) {
    final XmlEventType type = r.eventType;
    if (type == XmlEventType.endElement) {
      if (r.depth == 0) break;
      if (r.eventEnd - r.eventStart != 2 && open.isNotEmpty) open.removeLast();
      if (extension != null && open.length < extensionDepth) extension = null;
      continue;
    }
    if (type != XmlEventType.startElement) continue;
    final String ns = r.namespaceUri;
    final String name = r.localName;
    final int depth = open.length;
    final (String, String)? parent = open.lastOrNull;
    if (depth == 2 &&
        ns == _wp14 &&
        (name == 'sizeRelH' || name == 'sizeRelV')) {
      facts.sizeRelative = true;
    } else if (depth == 2 && ns == Ns.wp && name == 'extent' && !extent) {
      extent = true;
      facts
        ..extentCx = _wholeEmu(r.getAttribute('cx', namespaceUri: ''))
        ..extentCy = _wholeEmu(r.getAttribute('cy', namespaceUri: ''));
    } else if (depth == 2 && ns == Ns.wp && name == 'docPr' && !docPr) {
      docPr = true;
      facts
        ..docPrId = r.getAttribute('id', namespaceUri: '')
        ..docPrName = r.getAttribute('name', namespaceUri: '')
        ..docPrDescr = r.getAttribute('descr', namespaceUri: '');
    } else if (ns == _drawingMain &&
        name == 'ext' &&
        parent == (_drawingMain, 'extLst') &&
        depth >= 2 &&
        open[depth - 2] == (_drawingMain, 'blip')) {
      extension = r.eventStart;
      extensionDepth = depth + 1;
    }
    if (extension != null) {
      for (int i = 0; i < r.attributeCount; i++) {
        if (r.attributeNamespace(i) == Ns.rel) {
          facts.droppedExtensions.add(extension);
          break;
        }
      }
    }
    if (!r.isEmptyElement) {
      open.add((ns, name));
    } else if (extension != null && open.length < extensionDepth) {
      extension = null;
    }
  }
  return facts;
}

/// The name a picture whose name held a template tag takes: `Picture <id>`
/// with its `wp:docPr` id [docPrId] as read, or `Picture` when it has none.
String renamedPictureName(String? docPrId) =>
    docPrId == null ? 'Picture' : 'Picture $docPrId';

/// The box of the read picture [drawing], its `wp:extent` in exact EMU
/// (each side `null` when missing or not a non-negative whole number, as
/// `readInlineDrawing` reads it), and its `wp:docPr/@id` as written, `null`
/// when absent: what a picture whose image is replaced is fitted in and
/// renamed after (plan P1, Rulings 7 and 8).
({int? cx, int? cy, String? docPrId}) readDrawingBox(OpaqueXml drawing) {
  final _DrawingFacts facts = _drawingFacts(drawing);
  return (cx: facts.extentCx, cy: facts.extentCy, docPrId: facts.docPrId);
}

/// Whether the read picture [drawing] is sized relative to the page: its
/// wrapper holds `wp14:sizeRelH` or `wp14:sizeRelV`, so
/// [writeRewrittenDrawing] keeps its size.
bool drawingSizedToPage(OpaqueXml drawing) =>
    _drawingFacts(drawing).sizeRelative;

/// The `wp:docPr/@name` of the read picture [drawing], empty when absent.
String drawingName(OpaqueXml drawing) => _drawingFacts(drawing).docPrName ?? '';

int? _wholeEmu(String? emu) =>
    emu == null || !_wholeNumber.hasMatch(emu) ? null : int.parse(emu);

/// A reader of [drawing] inside a root that binds what it inherits, on that
/// root's start.
XmlPullReader _readerOver(OpaqueXml drawing) {
  final StringBuffer source = StringBuffer('<r');
  drawing.inheritedNamespaces.forEach((String prefix, String uri) {
    source
      ..write(prefix.isEmpty ? ' xmlns="' : ' xmlns:$prefix="')
      ..write(escapeXmlAttribute(scrubXmlText(uri).text))
      ..write('"');
  });
  source
    ..write('>')
    ..write(drawing.xml)
    ..write('</r>');
  // The element was read under the part's limits; it nests no deeper now.
  final XmlPullReader r = XmlPullReader(source.toString(), maxDepth: 1 << 16);
  r.next();
  return r;
}

/// [xml], the rewritten [drawing], with the bindings it inherits that
/// [declaredAbove] lacks declared on its start tag.
String _withDeclarations(
  String xml,
  OpaqueXml drawing,
  Map<String, String> declaredAbove,
) {
  final StringBuffer missing = StringBuffer();
  drawing.inheritedNamespaces.forEach((String prefix, String uri) {
    final String? above = declaredAbove[prefix] ?? (prefix.isEmpty ? '' : null);
    if (above == uri) return;
    missing
      ..write(prefix.isEmpty ? ' xmlns="' : ' xmlns:$prefix="')
      ..write(escapeXmlAttribute(scrubXmlText(uri).text))
      ..write('"');
  });
  if (missing.isEmpty) return xml;
  int at = 1;
  while (at < xml.length) {
    final int c = xml.codeUnitAt(at);
    if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x2F) break;
    if (c == 0x3E) break;
    at++;
  }
  return '${xml.substring(0, at)}$missing${xml.substring(at)}';
}

/// The attributes one start tag of a drawing takes: each by namespace and
/// local name, a new value or `null` to remove it.
final class _Edit {
  final Map<(String, String), String?> _values = <(String, String), String?>{};

  void set(String namespace, String local, String? value) {
    _values[(namespace, local)] = value;
  }

  /// The start tag [r] is on with the edits applied (a value it lacks added
  /// last), or `null` when nothing changes.
  String? startTag(XmlPullReader r) {
    final Map<(String, String), String?> pending = <(String, String), String?>{
      ..._values,
    };
    bool changed = false;
    String relPrefix = '';
    String? declaredR;
    final StringBuffer tag = StringBuffer('<')..write(r.qualifiedName);
    for (int i = 0; i < r.attributeCount; i++) {
      final String qualified = r.attributeQualifiedName(i);
      final String value = r.attributeValue(i);
      if (qualified == 'xmlns:r') declaredR = value;
      final String ns = r.attributeNamespace(i);
      if (ns == Ns.rel && relPrefix.isEmpty) relPrefix = r.attributePrefix(i);
      final (String, String) key = (ns, r.attributeLocalName(i));
      String? written = value;
      if (pending.containsKey(key)) {
        written = pending.remove(key);
        if (written != value) changed = true;
      }
      if (written == null) continue;
      tag
        ..write(' ')
        ..write(qualified)
        ..write('="')
        ..write(escapeXmlAttribute(scrubXmlText(written).text))
        ..write('"');
    }
    pending.forEach(((String, String) key, String? value) {
      if (value == null) return;
      changed = true;
      String qualified = key.$2;
      if (key.$1 == Ns.rel) {
        if (relPrefix.isEmpty) {
          // No attribute of the tag binds the namespace: bind one here.
          relPrefix = declaredR == null || declaredR == Ns.rel ? 'r' : 'rel';
          if (declaredR != Ns.rel) {
            tag
              ..write(' xmlns:')
              ..write(relPrefix)
              ..write('="${Ns.rel}"');
          }
        }
        qualified = '$relPrefix:${key.$2}';
      }
      tag
        ..write(' ')
        ..write(qualified)
        ..write('="')
        ..write(escapeXmlAttribute(scrubXmlText(value).text))
        ..write('"');
    });
    if (!changed) return null;
    tag.write(r.isEmptyElement ? '/>' : '>');
    return tag.toString();
  }
}
