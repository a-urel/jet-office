/// What one save adds to the package for what the model built: the
/// relationships of built hyperlinks and pictures, by the part they are in,
/// and the media parts of built pictures (plan D5, Rulings 7, 9, 12 and A).
///
/// Not ported from Quds; written for jet_office.
///
/// A built object holds no relationship in the model. Before the package is
/// written, the save walks every part it writes from the model
/// ([SavePlan.planPart]): the blocks of the body, of each header and footer,
/// and of their table cells and nested tables, the inlines of each paragraph
/// with those of its fields and hyperlinks. Each built hyperlink to an
/// address gets a relationship of the part it is in now, from
/// [SaveIds.addRelationship], so the relationships part, which the package
/// writes before the part, holds it, and the part's writer reads its id
/// through [SavePlan.relationshipIdsOf]. [SaveIds.restoreRelationships]
/// takes every one back once the package is written: the next save adds them
/// again, with the same ids.
///
/// [SavePlan.relate] is the one way to add a relationship for a built
/// object: one per part and key, so a key that stands for something shared
/// (an image's media part, for pictures) gives one relationship however many
/// objects use it, while a hyperlink, its own key, gets one of its own, as
/// Word writes two links to one address.
///
/// A built picture's image, and the new image of a read picture whose image
/// was replaced, goes in a media part: one of the package that
/// holds the same image ([DrawingMediaIndex.partFor]: the same bytes, then
/// equal ones), else a new `word/media/image<n>.png` or `.jpeg` with the
/// next free number and a default content type for its extension. A part of
/// the file already related from the picture's part as an image keeps that
/// relationship, and the picture uses it. What the plan adds to the package
/// is this save's alone: [SavePlan.restore] takes the new media parts and
/// content type defaults back after the package is written, as
/// [SaveIds.restoreRelationships] does the relationships, so the package and
/// the media index are as they were and the next save adds them again.
library;

import 'dart:typed_data';

import '../common/image.dart';
import '../drawingml/chart/chart_space.dart'
    show drawingChartContentType, drawingChartRelationshipType;
import '../drawingml/media.dart';
import '../opc/ooxml.dart' show RelType;
import '../opc/package.dart'
    show
        DetachedPart,
        OpcFormatException,
        OpcPackage,
        OpcRelationship,
        PartContent,
        RelationshipsMark;
import '../opc/visit_count.dart';
import '../xml/xml_escape.dart' show scrubXmlText;
import 'docx_package.dart';
import 'model/blocks.dart';
import 'model/inlines.dart';
import 'model/run_content.dart';
import 'read_exception.dart' show DocxReadException;
import 'related_part.dart' show relationshipTargetFrom, relationshipsPartOf;
import 'save_ids.dart';

/// The image relationships of one part in the file: the id of the first to
/// each part, by the part's lower-cased name, and those whose target names no
/// part, in file order.
typedef _FileImages = ({
  Map<String, String> byTarget,
  List<OpcRelationship> dangling,
});

/// The relationships one save gives what the model built.
final class SavePlan {
  /// A plan for a save of `_package`, whose ids are `_ids` and whose media
  /// parts `_media` knows.
  SavePlan(this._package, this._ids, this._media);

  final DocxPackage _package;
  final SaveIds _ids;
  final DrawingMediaIndex _media;

  /// The media parts this save added, each with the extension of the
  /// content type default it declared (`null` when the extension had one),
  /// in the order added.
  final List<({String part, String? extension})> _added =
      <({String part, String? extension})>[];

  /// The relationships added, by part name and then key.
  final Map<String, Map<Object, String>> _relationships =
      <String, Map<Object, String>>{};

  /// Relates what the API built in [blocks], the story of [part] (a part
  /// name), from that part: a relationship for each built hyperlink to an
  /// address, and for each media part of a built picture, which is added to
  /// the package when none holds its image. Throws a [DocxReadException]
  /// naming the part's relationships part when it cannot be read, and one
  /// naming the main part when a media part of the package, which is read to
  /// find the image, cannot be.
  void planPart(String part, List<DocxBlock> blocks) {
    visitStoryInlines(blocks, (DocxInline inline) {
      if (inline is DocxRun) {
        for (final DocxRunContent content in inline.content) {
          if (content is DocxPicture) {
            _planPicture(
              part,
              content,
              builtPictureImage(content) ?? pictureReplacement(content)?.image,
            );
          } else if (content is DocxOpaqueRunContent) {
            _planPicture(
              part,
              content,
              anchoredPictureReplacement(content)?.image,
            );
          } else if (content is DocxChartDrawing) {
            _package.guard(part, () => _planChart(part, content));
          }
        }
        return;
      }
      if (inline is! DocxHyperlink || !hyperlinkIsBuilt(inline)) return;
      final String? url = inline.url;
      if (url == null) return;
      relate(
        part,
        inline,
        type: RelType.hyperlink,
        target: url,
        external: true,
      );
    });
  }

  /// The id of the relationship of [part] for [key]: the one added for it in
  /// this save, else a new one of [type] to [target] (outside the package
  /// when [external]). Throws a [DocxReadException] naming the part's
  /// relationships part when it cannot be read.
  String relate(
    String part,
    Object key, {
    required String type,
    required String target,
    bool external = false,
  }) {
    final Map<Object, String> ids = _relationships.putIfAbsent(
      part,
      () => <Object, String>{},
    );
    return ids[key] ??= _package.guard(
      relationshipsPartOf(part),
      () => _ids.addRelationship(
        part,
        type: type,
        target: target,
        external: external,
      ),
    );
  }

  /// Gives [picture] of [part], a built picture or a read one whose image
  /// was replaced, or an anchored picture's opaque content whose image was
  /// (T3, plan Rulings 10 and 16), the media part of [image] and the image
  /// relationship of [part] to it, under the picture for the writer; nothing
  /// when [image] is `null`.
  void _planPicture(String part, DocxRunContent picture, OfficeImage? image) {
    if (image == null) return;
    final String media = _mediaPartFor(image);
    final Map<Object, String> ids = _relationships.putIfAbsent(
      part,
      () => <Object, String>{},
    );
    final String key = media.toLowerCase();
    ids[picture] = ids[key] ??=
        _fileImageRelationship(part, media) ??
        relate(
          part,
          key,
          type: RelType.image,
          target: relationshipTargetFrom(part, media),
        );
  }

  /// The id of a relationship of [part] in the file that relates it to the
  /// image part [media], internal and of the image type, which a reference
  /// by that id finds (the first relationship of that id); `null` for none.
  ///
  /// An id holding a character XML cannot write (a `&#xFFFE;` read from the
  /// file) is passed over: a picture's `r:embed` could not name it.
  ///
  /// The relationships of [part] are walked once per save. An image
  /// relationship this save adds later is under its media part's key
  /// already, so only one of the file that names no part yet can come to
  /// name a part this save adds.
  String? _fileImageRelationship(String part, String media) {
    final _FileImages file = _fileImages[part] ??= _readFileImages(part);
    final String key = media.toLowerCase();
    final String? known = file.byTarget[key];
    if (known != null) return known;
    final OpcPackage opc = _package.package;
    for (final OpcRelationship rel in file.dangling) {
      visits++;
      final String? target = opc.canonicalPartName(
        opc.resolve(part, rel.target),
      );
      if (target?.toLowerCase() == key) return rel.id;
    }
    return null;
  }

  /// The image relationships of the file's parts, by part name.
  final Map<String, _FileImages> _fileImages = <String, _FileImages>{};

  _FileImages _readFileImages(String part) {
    final OpcPackage opc = _package.package;
    final List<OpcRelationship> relationships = _package.guard(
      relationshipsPartOf(part),
      () => opc.peekRelationships(part),
    );
    final _FileImages file = (
      byTarget: <String, String>{},
      dangling: <OpcRelationship>[],
    );
    final Set<String> seen = <String>{};
    for (final OpcRelationship rel in relationships) {
      visits++;
      if (!seen.add(rel.id) ||
          rel.external ||
          rel.type != RelType.image ||
          scrubXmlText(rel.id).removed != 0) {
        continue;
      }
      final String? target = opc.canonicalPartName(
        opc.resolve(part, rel.target),
      );
      if (target == null) {
        file.dangling.add(rel);
      } else {
        file.byTarget.putIfAbsent(target.toLowerCase(), () => rel.id);
      }
    }
    return file;
  }

  /// The absolute name of the media part that holds [image]: one of the
  /// package holding the same image, else one this save adds.
  String _mediaPartFor(OfficeImage image) {
    final OpcPackage opc = _package.package;
    final String? shared = _package.guard(
      _package.mainPart,
      () => _media.partFor(image),
    );
    if (shared != null) return opc.canonicalPartName(shared) ?? '/$shared';
    // The format was checked when the picture was built; bytes changed since
    // are written as a PNG's.
    final OfficeImageFormat format = image.format ?? OfficeImageFormat.png;
    final String extension = format.extension;
    final String folder = opc.isNewPartName('/word/media/_')
        ? '/word/media/'
        : '/';
    int n = _media.nextNumber();
    // A name a relationship targets, a dangling one, is not free: the
    // reference would come to show the new image (Ruling M).
    final Set<String> targets = _relationshipTargets();
    while (!opc.isNewPartName('${folder}image$n.$extension') ||
        targets.contains('${folder}image$n.$extension'.toLowerCase())) {
      n++;
    }
    final bool declared = opc.ensureDefault(extension, format.contentType);
    final String name = opc.addPart(
      '${folder}image$n.$extension',
      format.contentType,
      DrawingMediaContent(image.bytes),
      byExtension: true,
    );
    _media.add(name, image);
    _added.add((part: name, extension: declared ? extension : null));
    return name;
  }

  /// The lower-cased absolute names every internal relationship of the
  /// package targets, found once per save; relationships parts are peeked,
  /// never marked for rewriting, and one that cannot be read is passed over
  /// (it targets nothing that blocks a name): a broken part elsewhere must
  /// not keep a picture from the file.
  Set<String> _relationshipTargets() {
    final Set<String>? known = _targets;
    if (known != null) return known;
    final OpcPackage opc = _package.package;
    final Set<String> targets = <String>{};
    for (final String source in <String>['', ...opc.partNames]) {
      final List<OpcRelationship> relationships;
      try {
        relationships = opc.peekRelationships(source);
      } on OpcFormatException {
        continue;
      }
      for (final OpcRelationship rel in relationships) {
        if (rel.external) continue;
        final String target = opc.resolve(source, rel.target);
        targets.add(
          (target.startsWith('/') ? target : '/$target').toLowerCase(),
        );
      }
    }
    return _targets = targets;
  }

  Set<String>? _targets;

  /// The chart parts and embedded workbooks this save added, in the order
  /// added.
  final List<String> _addedChartParts = <String>[];

  /// The read parts whose content this save switched (a replaced chart's
  /// part and its embedded workbook), in the order switched.
  final List<_SwitchedContent> _switched = <_SwitchedContent>[];

  /// The relationships of the read chart parts this save changed, as they
  /// were before, by the part's lower-cased name.
  final Map<String, RelationshipsMark> _chartMarks =
      <String, RelationshipsMark>{};

  /// The chart style and colour style parts this save took out, in order.
  final List<DetachedPart> _detached = <DetachedPart>[];

  /// The lower-cased names of the read chart parts this save rewrote.
  final Set<String> _rewritten = <String>{};

  /// Whether this save declared the `xlsx` default content type.
  bool _declaredWorkbook = false;

  /// Gives the chart drawing [chart] of the story part [story] what its part
  /// needs (C3, plan P3, Rulings 6, 7 and 10):
  ///
  /// - an added chart, or a template copy of a read one: a chart part of its
  ///   own (`chart{n}.xml`, n the lowest free), with its content type
  ///   override, the story's chart relationship to it under the drawing for
  ///   the writer, and its embedded workbook; a copy's part holds the read
  ///   part's bytes (or its replacement's) and relationships, each target
  ///   without relationships of its own copied too, the rest shared;
  /// - a read chart that was replaced: its part rewritten in place, its
  ///   embedded workbook rewritten in place or a new one related, and its
  ///   chart style and colour style relationships dropped on a kind change;
  /// - a read chart otherwise: nothing.
  ///
  /// A read part whose relationships part cannot be read is never rewritten
  /// nor its relationships copied: a replaced chart's part is then a new one
  /// as an added chart's (the read part, its relationships and the story's
  /// relationship to it stay as read, as after a removal), and a copy's part
  /// holds the read bytes without relationships.
  void _planChart(String story, DocxChartDrawing chart) {
    final DocxChartContent? content = chartDrawingContent(chart);
    final DocxChartPart? read = chartDrawingPart(chart);
    final bool readable = read != null && _relationshipsReadable(read.partName);
    if (read != null && !isCopiedChart(chart)) {
      if (content == null) return;
      if (readable) {
        _rewriteChart(read.partName, content);
        return;
      }
    }
    final OpcPackage opc = _package.package;
    final ({String name, int number}) free = _freeChartName();
    final _PlannedContent planned = _PlannedContent();
    final String name = opc.addPart(
      free.name,
      drawingChartContentType,
      planned,
    );
    _addedChartParts.add(name);
    if (content == null) {
      // A template copy of a read chart as read.
      planned.bytes = _currentBytes(read!.partName);
      if (readable) _copyRelationships(read.partName, name);
    } else {
      if (readable) {
        final String? kept = content.workbookPart == null
            ? null
            : content.externalData?.relationshipId;
        _copyRelationships(
          read.partName,
          name,
          skip: (OpcRelationship rel) =>
              rel.id == kept || (content.dropStyles && _isStyle(rel)),
        );
      }
      final String id = _relateWorkbook(name, content);
      planned.bytes = _joined(content.part(free.number, externalId: id));
    }
    relate(
      story,
      chart,
      type: drawingChartRelationshipType,
      target: relationshipTargetFrom(story, name),
    );
  }

  /// Whether the relationships of the part [name] can be read (it has none,
  /// or a relationships part that parses).
  bool _relationshipsReadable(String name) {
    try {
      _package.package.peekRelationships(name);
      return true;
    } on OpcFormatException {
      return false;
    }
  }

  /// Rewrites the read chart part [name] for [content], once per save: the
  /// first replaced drawing of the part in document order gives it.
  void _rewriteChart(String name, DocxChartContent content) {
    final OpcPackage opc = _package.package;
    final String key = name.toLowerCase();
    if (!opc.hasPart(name) || !_rewritten.add(key)) return;
    _chartMarks.putIfAbsent(key, () => opc.markRelationships(name));
    if (content.dropStyles) {
      for (final OpcRelationship rel in opc.peekRelationships(name).toList()) {
        if (rel.external || !_isStyle(rel)) continue;
        opc.removeRelationship(name, rel.id);
        final String? target = opc.canonicalPartName(
          opc.resolve(name, rel.target),
        );
        if (target == null) continue;
        bool shared;
        try {
          shared = opc.isReferenced(target);
        } on OpcFormatException {
          shared = true;
        }
        if (!shared) _detached.add(opc.detachPart(target));
      }
    }
    if (content.workbookPart == null) {
      // A new workbook takes the place of the read one: a chart part has one
      // package relationship at most. The read workbook part stays (Ruling 9).
      for (final OpcRelationship rel in opc.peekRelationships(name).toList()) {
        if (!rel.external && rel.type == chartPackageRelationshipType) {
          opc.removeRelationship(name, rel.id);
        }
      }
    }
    final String id = _relateWorkbook(name, content);
    final int number =
        int.tryParse(
          RegExp(
                r'chart(\d{1,9})\.xml$',
                caseSensitive: false,
              ).firstMatch(name)?[1] ??
              '',
        ) ??
        1;
    _switch(name, _joined(content.part(number, externalId: id)));
  }

  /// The id of the relationship of the chart part [chart] to the embedded
  /// workbook of [content]: the read one rewritten in place, whose content
  /// this save switches, or a new part this save adds, related under the
  /// lowest `rId<n>` the part's relationships leave free.
  String _relateWorkbook(String chart, DocxChartContent content) {
    final OpcPackage opc = _package.package;
    final String? inPlace = content.workbookPart;
    final String? kept = content.externalData?.relationshipId;
    if (inPlace != null && kept != null) {
      if (opc.hasPart(inPlace)) {
        _switch(inPlace, content.workbook);
      } else {
        // A template copy: the read workbook is not related from the copy.
        _addWorkbook(chart, content.workbook, id: kept);
      }
      return kept;
    }
    return _addWorkbook(chart, content.workbook);
  }

  /// Adds an embedded workbook of [bytes] at
  /// `word/embeddings/Microsoft_Excel_Worksheet{k}.xlsx` (k none, then 1, 2,
  /// ... as Word numbers them), declares the `xlsx` default when missing,
  /// and relates it from [chart] under [id] or the lowest free `rId<n>`.
  ///
  /// The name is English Word's whatever the document's language: Word
  /// names the part after its own name of the object type, each character
  /// outside ASCII letters and digits a `_` (Turkish Word's "Microsoft Excel
  /// Çalışma Sayfası" gives `Microsoft_Excel__al__ma_Sayfas_.xlsx`, then
  /// `..._1.xlsx`; the owner's `chart_reference.docx`), and finds it by the
  /// relationship, never by the name. With no chart style or colour part
  /// beside it, the relationship is `rId1` where Word's is `rId3`.
  String _addWorkbook(String chart, Uint8List bytes, {String? id}) {
    final OpcPackage opc = _package.package;
    final String folder = opc.isNewPartName('/word/embeddings/_')
        ? '/word/embeddings/'
        : '/';
    final String name = _freeName(
      (int k) => '${folder}Microsoft_Excel_Worksheet${k == 0 ? '' : '$k'}.xlsx',
      from: 0,
    );
    if (opc.ensureDefault('xlsx', embeddedWorkbookContentType)) {
      _declaredWorkbook = true;
    }
    final String added = opc.addPart(
      name,
      embeddedWorkbookContentType,
      DrawingMediaContent(bytes),
      byExtension: true,
    );
    _addedChartParts.add(added);
    _chartMarks.putIfAbsent(
      chart.toLowerCase(),
      () => opc.markRelationships(chart),
    );
    final Set<String> taken = <String>{
      for (final OpcRelationship rel in opc.peekRelationships(chart)) rel.id,
    };
    String? given = id;
    if (given == null) {
      int n = 1;
      while (taken.contains('rId$n')) {
        n++;
      }
      given = 'rId$n';
    }
    return opc.addRelationship(
      chart,
      type: chartPackageRelationshipType,
      target: _relativeTarget(chart, added),
      id: given,
    );
  }

  /// Copies the relationships of the read chart part [from] to the new part
  /// [to], each under its own id, but those [skip] names: an external one as
  /// it is, one whose target has relationships of its own (user shapes) to
  /// the same target, one whose target is no part as written, and any other
  /// to a copy of its target, a part of its own with the same content type.
  void _copyRelationships(
    String from,
    String to, {
    bool Function(OpcRelationship rel)? skip,
  }) {
    final OpcPackage opc = _package.package;
    final Set<String> seen = <String>{};
    for (final OpcRelationship rel in opc.peekRelationships(from).toList()) {
      if (!seen.add(rel.id) || (skip?.call(rel) ?? false)) continue;
      if (rel.external) {
        opc.addRelationship(
          to,
          type: rel.type,
          target: rel.target,
          external: true,
          id: rel.id,
        );
        continue;
      }
      final String? target = opc.canonicalPartName(
        opc.resolve(from, rel.target),
      );
      final String? type = target == null ? null : opc.contentTypeOf(target);
      bool leaf = false;
      if (target != null && type != null) {
        try {
          leaf = opc.peekRelationships(target).isEmpty;
        } on OpcFormatException {
          leaf = false;
        }
      }
      if (target == null || type == null || !leaf) {
        opc.addRelationship(
          to,
          type: rel.type,
          target: target == null ? rel.target : _relativeTarget(to, target),
          id: rel.id,
        );
        continue;
      }
      final int slash = target.lastIndexOf('/');
      final String file = target.substring(slash + 1);
      final int dot = file.lastIndexOf('.');
      final String stem = (dot <= 0 ? file : file.substring(0, dot))
          .replaceFirst(RegExp(r'\d+$'), '');
      final String extension = dot <= 0 ? '' : file.substring(dot);
      final String folder = target.substring(0, slash + 1);
      final bool byExtension = !opc.declaresPart(target);
      final String name = _freeName(
        (int k) => '$folder$stem$k$extension',
        from: 1,
      );
      final String added = opc.addPart(
        name,
        type,
        DrawingMediaContent(_currentBytes(target)),
        byExtension: byExtension,
      );
      _addedChartParts.add(added);
      opc.addRelationship(
        to,
        type: rel.type,
        target: _relativeTarget(to, added),
        id: rel.id,
      );
    }
  }

  /// The name of a new chart part, `chart{n}.xml` in `word/charts/`, and n.
  ({String name, int number}) _freeChartName() {
    final OpcPackage opc = _package.package;
    final String folder = opc.isNewPartName('/word/charts/_')
        ? '/word/charts/'
        : '/';
    int number = 1;
    final String name = _freeName((int n) {
      number = n;
      return '${folder}chart$n.xml';
    }, from: 1);
    return (name: name, number: number);
  }

  /// The first of [nameOf] from [from] up that no part has, no override
  /// declares, no part lives under and no relationship targets.
  String _freeName(String Function(int n) nameOf, {required int from}) {
    final OpcPackage opc = _package.package;
    final Set<String> targets = _relationshipTargets();
    int n = from;
    while (true) {
      final String name = nameOf(n);
      if (opc.isNewPartName(name) &&
          !opc.declaresPart(name) &&
          !targets.contains(name.toLowerCase())) {
        return name;
      }
      n++;
    }
  }

  /// The bytes of the part [name] as the file holds them, before any switch
  /// of this save.
  Uint8List _currentBytes(String name) {
    final OpcPackage opc = _package.package;
    final PartContent? content = opc.contentOf(name);
    if (content is _SwitchedContent) return _joined(content.unswitched());
    return opc.bytesOf(name);
  }

  /// Gives the read part [name] [bytes] for this save.
  void _switch(String name, Uint8List bytes) {
    final OpcPackage opc = _package.package;
    final PartContent? content = opc.contentOf(name);
    final _SwitchedContent switched;
    if (content is _SwitchedContent) {
      switched = content;
    } else {
      switched = _SwitchedContent(content, () => opc.originalBytes(name));
      opc.setContent(name, switched);
    }
    switched.current = bytes;
    _switched.add(switched);
  }

  static bool _isStyle(OpcRelationship rel) =>
      rel.type == chartStyleRelationshipType ||
      rel.type == chartColorStyleRelationshipType;

  static Uint8List _joined(PartContent content) {
    final List<Uint8List> chunks = content.encode();
    if (chunks.length == 1) return chunks.single;
    final BytesBuilder builder = BytesBuilder(copy: false);
    chunks.forEach(builder.add);
    return builder.takeBytes();
  }

  /// Takes back what the plan added to the package, newest first: each
  /// media part, the content type default it declared, and its entry in the
  /// media index; each chart part and embedded workbook, the read parts'
  /// content and relationships it switched, the style parts it took out and
  /// the `xlsx` default it declared. The relationships of the story parts
  /// to them are [SaveIds]'s to take back.
  void restore() {
    final OpcPackage opc = _package.package;
    for (final _SwitchedContent switched in _switched) {
      switched.current = null;
    }
    _switched.clear();
    for (final RelationshipsMark mark in _chartMarks.values.toList().reversed) {
      opc.restoreRelationships(mark);
    }
    _chartMarks.clear();
    for (final DetachedPart part in _detached.reversed) {
      opc.restorePart(part);
    }
    _detached.clear();
    for (final String part in _addedChartParts.reversed) {
      opc.removePart(part, sources: const <String>[]);
    }
    _addedChartParts.clear();
    if (_declaredWorkbook) opc.removeDefault('xlsx');
    _declaredWorkbook = false;
    _rewritten.clear();
    for (final ({String part, String? extension}) added in _added.reversed) {
      opc.removePart(added.part, sources: const <String>[]);
      final String? extension = added.extension;
      if (extension != null) opc.removeDefault(extension);
      _media.forget(added.part);
    }
    _added.clear();
  }

  /// What the writer of [part] asks for the relationship of a built object:
  /// its id, or `null` when this save gave it none in that part.
  String? Function(Object built) relationshipIdsOf(String part) {
    final Map<Object, String> ids = _relationships.putIfAbsent(
      part,
      () => <Object, String>{},
    );
    return (Object built) => ids[built];
  }
}

/// Calls [visit] with every inline of the paragraphs of [blocks], those in
/// table cells and nested tables among them, in document order: each inline
/// of a paragraph, and after a field or a hyperlink every inline it holds.
void visitStoryInlines(
  List<DocxBlock> blocks,
  void Function(DocxInline inline) visit,
) {
  void inline(DocxInline i) {
    visit(i);
    heldInlinesOf(i)?.forEach(inline);
  }

  for (final DocxBlock block in blocks) {
    visitBlocks(block, (DocxBlock b) {
      if (b is DocxParagraph) b.inlines.forEach(inline);
    });
  }
}

/// The target of a relationship of [source] to the part [part], relative to
/// [source]'s folder as Word writes it (`../embeddings/x.xlsx` from
/// `word/charts/chart1.xml`).
String _relativeTarget(String source, String part) {
  final List<String> from =
      (source.startsWith('/') ? source.substring(1) : source).split('/')
        ..removeLast();
  final List<String> to = (part.startsWith('/') ? part.substring(1) : part)
      .split('/');
  int common = 0;
  while (common < from.length &&
      common < to.length - 1 &&
      from[common].toLowerCase() == to[common].toLowerCase()) {
    common++;
  }
  return <String>[
    for (int i = common; i < from.length; i++) '..',
    ...to.skip(common),
  ].join('/');
}

/// The content of a part this save added, whose bytes are known once its
/// relationships are.
final class _PlannedContent implements PartContent {
  Uint8List bytes = Uint8List(0);

  @override
  List<Uint8List> encode() => <Uint8List>[bytes];
}

/// The content of a read part a save may switch: the [current] bytes during
/// the save that set them, else what the part held before ([_before], or its
/// original bytes), so the part writes as it did once the save is over.
final class _SwitchedContent implements PartContent {
  _SwitchedContent(this._before, this._original);

  final PartContent? _before;
  final Uint8List Function() _original;

  /// The bytes of the save running now; `null` outside it.
  Uint8List? current;

  /// What the part writes outside a save.
  PartContent unswitched() => _before ?? _Bytes(_original());

  @override
  List<Uint8List> encode() {
    final Uint8List? bytes = current;
    if (bytes != null) return <Uint8List>[bytes];
    return unswitched().encode();
  }
}

final class _Bytes implements PartContent {
  _Bytes(this._bytes);

  final Uint8List _bytes;

  @override
  List<Uint8List> encode() => <Uint8List>[_bytes];
}
