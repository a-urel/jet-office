/// The ids a save gives what the model built: drawing ids, bookmark ids and
/// relationship ids (plan D5, Rulings 7, 11 and 12), and the ids a save
/// renews in the template fill's copies: drawing, annotation and content
/// control ids (plan T2, Rulings 4 and 9).
///
/// Not ported from Quds; written for jet_office.
///
/// A built picture or bookmark holds no id in the model: each save allocates
/// one here and stores nothing back, so a save stays a function of the model
/// (Ruling A). One [SaveIds] serves one save; it is made only when something
/// new needs an id, and it reads the package only on the first question of
/// each kind.
///
/// The ids already used are found in the original bytes of the parts, with
/// the pull parser and without loading any part as a model (spec §4.5): an id
/// a file holds counts even where the model does not type it, in a part the
/// model never loaded, and in a block an edit removed, which an undo brings
/// back. Each scan stops at the end of the part's root, as the part's reader
/// does, so what a file holds after it does not fail a save.
///
/// A part that cannot be read keeps the ids found before it broke, and the
/// rest are unknown: a load of that part is what reports it, and a save of a
/// document whose broken part is copied as read must not fail on it. So
/// nothing here throws a [DocxReadException].
library;

import '../opc/ooxml.dart' show ContentType, Ns, RelType;
import '../opc/package.dart'
    show OpcPackage, OpcRelationship, RelationshipsMark;
import '../xml/xml_pull_reader.dart';
import 'docx_package.dart';
import 'model/content_controls.dart' show DocxContentControl;
import 'read_exception.dart';

/// The ids of one save, found in the package of a [DocxPackage].
final class SaveIds {
  /// Ids for a save of the package of a document; nothing is read until
  /// asked.
  SaveIds(DocxPackage package) : _package = package;

  final DocxPackage _package;

  _IdSpace? _drawing;

  /// The annotation ids: bookmark ids and the `w:id` of comment ranges, move
  /// ranges and revisions share them (plan T2, Ruling 4).
  _IdSpace? _annotation;

  _IdSpace? _contentControl;

  /// Whether [nextContentControlId] counted the controls of the model.
  bool _heldTaken = false;
  final Map<String, Set<String>> _references = <String, Set<String>>{};

  /// The relationships of each part [addRelationship] added to, as they were
  /// before the first, by the part's lower-cased name.
  final Map<String, RelationshipsMark> _marks = <String, RelationshipsMark>{};

  /// The content types of the WordprocessingML story parts: the main part
  /// in each of its four types, headers, footers, footnotes, endnotes and
  /// comments. A drawing or a bookmark id is unique across all of them.
  static const Set<String> storyTypes = <String>{
    ContentType.wmlDocument,
    ContentType.wmlTemplate,
    ContentType.wmlMacroDocument,
    ContentType.wmlMacroTemplate,
    ContentType.wmlHeader,
    ContentType.wmlFooter,
    ContentType.wmlFootnotes,
    ContentType.wmlEndnotes,
    ContentType.wmlComments,
  };

  /// A new `wp:docPr/@id` (which a picture's `pic:cNvPr/@id` repeats): one
  /// more than the highest `wp:docPr/@id` or `cNvPr/@id` (of any
  /// DrawingML namespace) in the original bytes of every story part and
  /// than any this save gave before, and at least 1; past the largest
  /// `xsd:unsignedInt` the type allows, the lowest id from 1 that no part
  /// holds and this save did not give.
  int nextDrawingId() {
    if (_drawing == null) _scanIds();
    return _drawing!.next();
  }

  /// A new bookmark id (`w:id` of `w:bookmarkStart` and its `w:bookmarkEnd`),
  /// as [nextAnnotationId]: bookmarks share one id space with comment ranges
  /// and revisions (plan T2, Ruling 4).
  int nextBookmarkId() => nextAnnotationId();

  /// A new annotation id, for a built bookmark or for a revision of a copy
  /// (plan T2, Rulings 4 and 9): one more than the highest `w:id` of every
  /// bookmark mark, comment range mark, move range mark and revision element
  /// ([revisionNames]) in the original bytes of every story part and than any
  /// this save gave before, and at least 0; past 2147483647, the largest
  /// 32-bit integer, which Word reads, the lowest id from 0 that no part
  /// holds and this save did not give.
  int nextAnnotationId() {
    if (_annotation == null) _scanIds();
    return _annotation!.next();
  }

  /// A new content control id (`w:sdtPr/w:id/@w:val`), for a copy (plan T2,
  /// Ruling 9): one more than the highest `w:val` of a `w:id` element in the
  /// original bytes of every story part and than any this save gave before,
  /// and at least 1; past 2147483647 (Word writes random 32-bit ids), the
  /// lowest id from 1 that no part holds and this save did not give. A
  /// negative id, which Word also writes, is below it anyway; `w:id` is an
  /// element of `w:sdtPr` alone, so every one counts.
  ///
  /// The ids of [held] count too, the controls the model has now: one that
  /// came from another document is in no part of this one yet. It is read on
  /// the first call only.
  int nextContentControlId(Iterable<DocxContentControl> Function() held) {
    if (_contentControl == null) _scanIds();
    if (!_heldTaken) {
      _heldTaken = true;
      for (final DocxContentControl control in held()) {
        final int? id = control.id;
        if (id != null) _contentControl!.take(id);
      }
    }
    return _contentControl!.next();
  }

  /// Every relationship id the original bytes of [part] name: the value of
  /// each attribute in the relationships namespace (`r:id`, `r:embed`,
  /// `r:link` and the like) of any element, whether a relationship answers
  /// it or not. A new relationship of [part] takes none of them, or a
  /// reference that names nothing would come to name it.
  ///
  /// Empty for a part the file does not have, such as one this save adds.
  Set<String> fileReferenceIds(String part) {
    final OpcPackage opc = _package.package;
    final String key = opc.canonicalPartName(part) ?? part;
    final Set<String>? known = _references[key];
    if (known != null) return known;
    final Set<String> ids = <String>{};
    _references[key] = ids;
    _scan(key, (XmlPullReader r) {
      for (int i = 0; i < r.attributeCount; i++) {
        if (r.attributeNamespace(i) == Ns.rel) ids.add(r.attributeValue(i));
      }
    });
    return ids;
  }

  /// Adds a relationship of [type] to [target] to [part] (a part name) and
  /// returns its id: `rId<n>` with the lowest `n` that the part's
  /// relationships and [fileReferenceIds] leave free. With [external] the
  /// target is an outside address (`TargetMode="External"`).
  ///
  /// It parses the part's relationships, which the package then writes
  /// anew; call it only for a part that gets something new. What it adds is
  /// this save's alone: [restoreRelationships] takes it back once the
  /// package is written (Ruling A). Throws an `OpcFormatException` when the
  /// part's relationships cannot be read.
  String addRelationship(
    String part, {
    required String type,
    required String target,
    bool external = false,
  }) {
    final OpcPackage opc = _package.package;
    _marks.putIfAbsent(
      (opc.canonicalPartName(part) ?? part).toLowerCase(),
      () => opc.markRelationships(part),
    );
    return opc.addRelationship(
      part,
      type: type,
      target: target,
      external: external,
      reservedIds: fileReferenceIds(part),
    );
  }

  /// Takes back every relationship [addRelationship] added, so the package
  /// holds the relationships it had before the save: a relationships part
  /// of the file never parsed before is copied as read again.
  void restoreRelationships() {
    final OpcPackage opc = _package.package;
    for (final RelationshipsMark mark in _marks.values.toList().reversed) {
      opc.restoreRelationships(mark);
    }
    _marks.clear();
  }

  /// Finds the highest drawing, annotation and content control ids of every
  /// story part.
  void _scanIds() {
    final _IdSpace drawing = _IdSpace(1, _maxUnsignedInt);
    final _IdSpace annotation = _IdSpace(0, _maxInt32);
    final _IdSpace contentControl = _IdSpace(1, _maxInt32);
    for (final String part in _storyPartNames()) {
      _scan(part, (XmlPullReader r) {
        final String ns = r.namespaceUri;
        final String name = r.localName;
        // A picture of a group repeats no drawing's id but has one of its
        // own (`pic:cNvPr`), which a copy's new ids must not take either.
        if ((ns == Ns.wp && name == 'docPr') || name == 'cNvPr') {
          final int? id = parseOfficeId(r.getAttribute('id', namespaceUri: ''));
          if (id != null) drawing.take(id);
        } else if (ns == Ns.w && annotationNames.contains(name)) {
          final int? id = parseOfficeId(
            r.getAttribute('id', namespaceUri: Ns.w),
          );
          if (id != null) annotation.take(id);
        } else if (ns == Ns.w && name == 'id') {
          final int? id = parseOfficeId(
            r.getAttribute('val', namespaceUri: Ns.w),
          );
          if (id != null) contentControl.take(id);
        }
      });
    }
    _drawing ??= drawing;
    _annotation ??= annotation;
    _contentControl ??= contentControl;
  }

  /// The name of every bookmark in the original bytes of every story part, as
  /// written; a new one of a table of contents takes none of them.
  Set<String> fileBookmarkNames() {
    final Set<String> names = <String>{};
    for (final String part in _storyPartNames()) {
      _scan(part, (XmlPullReader r) {
        if (r.localName != 'bookmarkStart' || r.namespaceUri != Ns.w) return;
        final String? name = r.getAttribute('name', namespaceUri: Ns.w);
        if (name != null) names.add(name);
      });
    }
    return names;
  }

  /// The names of the story parts of the package: the main part, those of
  /// [storyTypes], and those the main part names as a header or footer.
  List<String> _storyPartNames() {
    final OpcPackage opc = _package.package;
    final String main = _package.mainPart;
    // D4 accepts a header or footer part of any content type when a
    // relationship of the main part names it, so its ids count too.
    final Set<String> named = <String>{};
    for (final OpcRelationship rel in opc.relationshipsOf(main)) {
      if (rel.external ||
          (rel.type != RelType.header && rel.type != RelType.footer)) {
        continue;
      }
      final String? name = opc.canonicalPartName(opc.resolve(main, rel.target));
      if (name != null) named.add(name);
    }
    return <String>[
      for (final String part in opc.partNames)
        // The main part is read as a Word main part whatever its type.
        if (part == main ||
            storyTypes.contains(opc.contentTypeOf(part)) ||
            named.contains(part))
          part,
    ];
  }

  /// Calls [onStart] on every start element of the original bytes of
  /// [part] up to the end of its root. A part the file lacks has none; one
  /// that breaks stops there (see the library comment).
  void _scan(String part, void Function(XmlPullReader r) onStart) {
    final OpcPackage opc = _package.package;
    if (!opc.hasPart(part)) return;
    try {
      _package.guard(part, () {
        final XmlPullReader r = XmlPullReader.fromBytes(
          opc.originalBytes(part),
          maxDepth: _package.limits.maxDepth,
        );
        while (r.next()) {
          if (r.eventType == XmlEventType.endElement && r.depth == 0) break;
          if (r.eventType == XmlEventType.startElement) onStart(r);
        }
      });
    } on DocxReadException {
      // Unknown from here on: see the library comment.
    }
  }
}

/// The largest 32-bit integer, the largest annotation or content control id
/// Word reads.
const int _maxInt32 = 2147483647;

/// The largest `xsd:unsignedInt`, the type of `wp:docPr/@id`.
const int _maxUnsignedInt = 4294967295;

/// The ids of one kind: those the parts hold and this save gave, and the
/// highest of them.
final class _IdSpace {
  _IdSpace(this._lowest, this._max) : _highest = _lowest - 1;

  /// The lowest id of the kind.
  final int _lowest;

  /// The largest id the kind's type allows.
  final int _max;

  int _highest;

  final Set<int> _used = <int>{};

  /// Where the search for a free id below [_max] goes on from.
  int? _cursor;

  /// Records [id] as held.
  void take(int id) {
    _used.add(id);
    if (id > _highest) _highest = id;
  }

  /// A new id: one more than the highest, or the lowest free one once that
  /// would pass [_max].
  int next() {
    if (_highest < _max) {
      take(_highest + 1);
      return _highest;
    }
    int id = _cursor ?? _lowest;
    while (_used.contains(id)) {
      id++;
    }
    _cursor = id + 1;
    _used.add(id);
    return id;
  }
}

/// The local names, in WordprocessingML, of the revision elements whose
/// `w:id` a save renews in a copy (plan T2, Ruling 9).
const Set<String> revisionNames = <String>{
  'ins',
  'del',
  'moveFrom',
  'moveTo',
  'rPrChange',
  'pPrChange',
  'sectPrChange',
  'tblPrChange',
  'tblGridChange',
  'trPrChange',
  'tcPrChange',
  'cellIns',
  'cellDel',
  'cellMerge',
  'numberingChange',
};

/// The local names, in WordprocessingML, of the elements whose `w:id` is in
/// the one annotation id space ([SaveIds.nextAnnotationId], plan T2,
/// Ruling 4): bookmark, comment range, move range and custom XML range marks,
/// and the [revisionNames].
const Set<String> annotationNames = <String>{
  'bookmarkStart',
  'bookmarkEnd',
  'commentRangeStart',
  'commentRangeEnd',
  'moveFromRangeStart',
  'moveFromRangeEnd',
  'moveToRangeStart',
  'moveToRangeEnd',
  'customXmlInsRangeStart',
  'customXmlInsRangeEnd',
  'customXmlDelRangeStart',
  'customXmlDelRangeEnd',
  'customXmlMoveFromRangeStart',
  'customXmlMoveFromRangeEnd',
  'customXmlMoveToRangeStart',
  'customXmlMoveToRangeEnd',
  ...revisionNames,
};

/// The largest id the model reads or counts: 15 decimal digits, which keeps
/// every value exact on the web. Reading a bookmark's id and reserving ids at
/// save use this one bound, so an id the model reads is an id a save avoids.
const int maxOfficeId = 999999999999999;

/// The id [value] states: decimal digits, surrounding white space allowed as
/// XML Schema collapses it, at most [maxOfficeId]; `null` for anything else.
int? parseOfficeId(String? value) {
  if (value == null) return null;
  final String digits = value.trim();
  if (digits.isEmpty || digits.length > 15) return null;
  for (int i = 0; i < digits.length; i++) {
    final int unit = digits.codeUnitAt(i);
    if (unit < 0x30 || unit > 0x39) return null;
  }
  return int.parse(digits);
}
