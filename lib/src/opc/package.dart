/// A format-neutral Open Packaging Conventions package: parts, content types
/// and relationships.
///
/// Not ported from Quds; written for jet_office.
///
/// `OpcPackage.read` opens a ZIP and reads only `[Content_Types].xml`;
/// everything else is loaded on demand. A part keeps its original bytes until
/// a model replaces them with `setContent`, so a package that is
/// read and written again carries every part the library does not understand,
/// byte for byte. `[Content_Types].xml` and the `.rels` parts are package
/// metadata, not parts: they are not in `partNames` and
/// `writeTo` always writes them from the model, with the unknown
/// defaults, overrides and relationships kept.
///
/// Part names are absolute (`/xl/workbook.xml`) and matched without regard to
/// case or slash direction. Nothing here knows about spreadsheets, and
/// nothing under `lib/src/opc` imports `lib/src/xlsx`.
library;

import 'dart:typed_data';

import '../xml/utf8_buffer.dart';
import '../xml/xml_pull_reader.dart';
import '../xml/xml_writer.dart';
import '../zip/archive_adapter.dart';
import 'content_types.dart';
import 'number_tally.dart';
import 'relationships.dart';
import 'visit_count.dart';

export 'relationships.dart' show OpcRelationship;

const String _contentTypesPart = '[Content_Types].xml';

/// What a model gives a part to be written: its XML or other content as
/// UTF-8 chunks.
abstract interface class PartContent {
  /// The part's bytes as UTF-8 chunks, in order. The chunks are written
  /// back to back, so they may split anywhere.
  List<Uint8List> encode();
}

/// The kinds of failure of an [OpcFormatException].
enum OpcFormatKind {
  /// The ZIP entry cannot be read; [OpcFormatException.cause] is the
  /// `ZipReadError`.
  zip,

  /// A package XML part cannot be read; [OpcFormatException.cause] is the
  /// `XmlParseException`.
  xml,

  /// There is no such part.
  missingPart,
}

/// A package could not be read.
///
/// It is the only exception [OpcPackage] throws for what a file contains.
final class OpcFormatException implements Exception {
  /// Creates an exception of [kind] about [part], caused by [cause].
  const OpcFormatException(this.kind, {this.part, this.cause});

  /// What went wrong.
  final OpcFormatKind kind;

  /// The ZIP entry name concerned, without a leading `/`, when known.
  final String? part;

  /// The underlying `ZipReadError` or `XmlParseException`, when there is
  /// one.
  final Object? cause;

  @override
  String toString() =>
      'OpcFormatException(${kind.name}'
      '${part == null ? '' : ', $part'}'
      '${cause == null ? '' : ': $cause'})';
}

/// One part of the package.
final class _Part {
  _Part(this.name, this.zipName);

  /// The absolute name, as stored or as added.
  final String name;

  /// The ZIP entry name when the part came from the file, else `null`.
  final String? zipName;

  PartContent? content;
}

/// A part taken out of a package by [OpcPackage.detachPart]: the part, its
/// content type override and its own relationships.
///
/// Opaque; give it back to [OpcPackage.restorePart] of the same package.
final class DetachedPart {
  DetachedPart._(
    this._key,
    this._part,
    this._index,
    this._overrideType,
    this._relsEntry,
    this._rels,
  );

  final String _key;
  final _Part _part;
  final int _index;
  final String? _overrideType;
  final String? _relsEntry;
  final ({String source, Relationships rels, bool fromInput})? _rels;

  /// The absolute name the part had, as stored.
  String get name => _part.name;
}

/// The relationships of one source as they stood at
/// [OpcPackage.markRelationships], which [OpcPackage.restoreRelationships]
/// puts back.
///
/// Opaque; give it back to the package that made it.
final class RelationshipsMark {
  RelationshipsMark._(
    this._key,
    this._entry,
    this._after,
    this._known,
    this._length,
  );

  final String _key;
  final String? _entry;

  /// The keys of the entries never parsed that followed [_entry] then, so it
  /// goes back to its place in the write order.
  final List<String> _after;
  final ({String source, Relationships rels, bool fromInput})? _known;
  final int _length;
}

/// An OPC package held in memory.
///
/// Parts load lazily; see the library documentation. Methods that take a part
/// name accept it with or without a leading `/` and with `\` for `/`.
final class OpcPackage {
  OpcPackage._(this._zip, this._maxDepth, this._contentTypes) {
    if (_zip != null) {
      for (final String name in _zip.names) {
        final String key = _key(name);
        if (key == _contentTypesPart.toLowerCase()) continue;
        final String? source = _sourceOfRels(name);
        if (source != null) {
          _relsEntries[_key(source)] = name;
          _relsOrder[_key(source)] ??= _relsOrder.length;
          continue;
        }
        _parts[key] = _Part('/${_plain(name)}', name);
      }
    }
  }

  /// Opens [zip], reading `[Content_Types].xml` (a missing one is read as
  /// empty).
  ///
  /// XML deeper than [maxDepth] is refused. Throws an [OpcFormatException]
  /// when the content types part cannot be read.
  factory OpcPackage.read(ZipReader zip, {required int maxDepth}) {
    ContentTypes types = ContentTypes();
    if (zip.contains(_contentTypesPart)) {
      final Uint8List bytes = _readEntry(zip, _contentTypesPart);
      types = _parseXml(
        _contentTypesPart,
        () => ContentTypes.parse(_pull(bytes, maxDepth)),
      );
    }
    return OpcPackage._(zip, maxDepth, types);
  }

  /// A package with no parts, for writing a new one.
  factory OpcPackage.empty() => OpcPackage._(null, 256, ContentTypes());

  final ZipReader? _zip;
  final int _maxDepth;
  final ContentTypes _contentTypes;
  final Map<String, _Part> _parts = <String, _Part>{};
  // Lower-cased source part name (no slash, '' for the package) to the ZIP
  // entry of its relationships, for entries not parsed yet.
  final Map<String, String> _relsEntries = <String, String>{};
  // The place of each relationships entry of the input among them, by the
  // same key: the write order of the relationships parts, whether parsed or
  // not, so reading a part's relationships never moves them in the ZIP.
  final Map<String, int> _relsOrder = <String, int>{};
  // Parsed or created relationships by the same key, in first-use order.
  final Map<String, ({String source, Relationships rels, bool fromInput})>
  _rels = <String, ({String source, Relationships rels, bool fromInput})>{};
  // What [peekRelationships] read of a relationships entry not parsed, by
  // the entry's name: an input entry never changes, so neither does this.
  final Map<String, List<OpcRelationship>> _peeked =
      <String, List<OpcRelationship>>{};

  // A number ([_hashUpTo]) for every folder a part has lived in, at any
  // depth; `null` until [isNewPartName] asks. Never the folders' names: those
  // of one part name of a hostile file can take gigabytes.
  Set<int>? _folders;
  // The numbers the parts below a folder end their names with, by the folder
  // [highestNumberBelow] was asked about.
  final Map<String, ({RegExp names, NumberTally tally})> _numbers =
      <String, ({RegExp names, NumberTally tally})>{};

  /// The names of the parts, in original ZIP order, then added parts in the
  /// order they were added. Absolute, as stored.
  Iterable<String> get partNames => _parts.values.map((_Part p) {
    visits++;
    return p.name;
  });

  /// The lower-cased absolute names that have a content type override, in
  /// file order. A name need not belong to a part.
  Iterable<String> get overridePartNames => _contentTypes.overrideNames;

  /// Whether the package has a part named [name].
  bool hasPart(String name) => _parts.containsKey(_key(name));

  /// Whether a content type override declares the name [name] (matched
  /// without regard to case or slash direction), whether or not a part has
  /// it.
  bool declaresPart(String name) => _contentTypes.overrideTypeOf(name) != null;

  /// [preferredName] (absolute) when no part has it and no override
  /// declares it, else the first name past it, numbered as [addPart] numbers
  /// a taken name, that neither a part has nor an override declares.
  ///
  /// A new part made at this name never takes over the declaration of a
  /// part the file lacks, so taking the new part out again, which removes
  /// its override, leaves the file's own declarations as they were.
  String freePartName(String preferredName) {
    final String name = _raised(
      _plain(preferredName),
      (String key) => _parts.containsKey(key) || declaresPart(key),
    );
    return '/$name';
  }

  /// The part's name spelled as stored, or `null` when there is no such part.
  String? canonicalPartName(String name) => _parts[_key(name)]?.name;

  /// The content type of the part [name]: its override, else the default for
  /// its extension, else `null`.
  String? contentTypeOf(String name) => _contentTypes.typeOf(name);

  /// Whether a model gave the part its content ([setContent] or [addPart]).
  ///
  /// False for an unknown name and for package metadata.
  bool isLoaded(String name) => _parts[_key(name)]?.content != null;

  /// The content a model gave the part ([setContent] or [addPart]), or
  /// `null` for a part saved from its original bytes or an unknown name. A
  /// reader that caches what it read of a part can compare it by identity
  /// to see whether the part changed since.
  PartContent? contentOf(String name) => _parts[_key(name)]?.content;

  /// The uncompressed size the file declares for the part's original bytes,
  /// or `null` for an unknown part or one that was added. Reading nothing,
  /// it tells the size [originalBytes] would give (never more).
  int? declaredSize(String name) {
    final String? zipName = _parts[_key(name)]?.zipName;
    return zipName == null ? null : _zip!.declaredSize(zipName);
  }

  /// The part's original bytes from the file: inflated, CRC-checked and not
  /// cached, so each call inflates again.
  ///
  /// Throws an [OpcFormatException] of kind `missingPart` for an unknown
  /// part or one that was added, and of kind `zip` for a corrupt entry.
  Uint8List originalBytes(String name) {
    final String? zipName = _parts[_key(name)]?.zipName;
    if (zipName == null) {
      throw OpcFormatException(
        OpcFormatKind.missingPart,
        part: _key(name).isEmpty ? null : _plain(name),
      );
    }
    return _readEntry(_zip!, zipName);
  }

  /// A pull reader over the part [name], from its content when a model set
  /// it, else from its original bytes.
  ///
  /// Throws an [OpcFormatException] for an unknown part, a corrupt entry or
  /// XML that cannot start. XML errors that only surface while reading are
  /// [XmlParseException]s from the returned reader.
  XmlPullReader openXml(String name) {
    final Uint8List bytes = bytesOf(name);
    return _parseXml(_plain(name), () => _pull(bytes, _maxDepth));
  }

  /// The bytes of the part [name] as the package would write it now: its
  /// content encoded when a model set it, else its original bytes, inflated
  /// and not cached.
  ///
  /// Throws an [OpcFormatException] for an unknown part or a corrupt entry.
  Uint8List bytesOf(String name) {
    final _Part? part = _parts[_key(name)];
    if (part == null) {
      throw OpcFormatException(OpcFormatKind.missingPart, part: _plain(name));
    }
    final PartContent? content = part.content;
    if (content == null) return _readEntry(_zip!, part.zipName!);
    final BytesBuilder builder = BytesBuilder(copy: false);
    content.encode().forEach(builder.add);
    return builder.takeBytes();
  }

  /// The relationships of [source], in file order, external ones included.
  ///
  /// [source] is a part name, or `''` for the package root. A part without a
  /// relationships part has none. Targets are as the file states them; see
  /// [resolve]. Throws an [OpcFormatException] when the relationships part
  /// cannot be read.
  List<OpcRelationship> relationshipsOf(String source) {
    final Relationships? rels = _relsOf(source, create: false);
    return rels == null ? const <OpcRelationship>[] : rels.items;
  }

  /// The relationships of [source] as [relationshipsOf] gives them, without
  /// registering them for rewriting: relationships not parsed yet are read
  /// from their entry and stay unparsed, so [writeTo] copies the entry byte
  /// for byte. Relationships parsed or added since are given as they are now.
  ///
  /// [source] is a part name, or `''` for the package root; one without
  /// relationships, or no part at all, has none. Throws an
  /// [OpcFormatException] when the relationships part cannot be read.
  List<OpcRelationship> peekRelationships(String source) {
    final String key = _key(source);
    final known = _rels[key];
    if (known != null) return known.rels.items;
    final String? entry = _relsEntries[key];
    if (entry == null) return const <OpcRelationship>[];
    return _peeked[entry] ??= _parseXml(
      _relsName(_plain(source)),
      () => Relationships.parse(_pull(_readEntry(_zip!, entry), _maxDepth)),
    ).items;
  }

  /// The absolute part name that [target], a relationship target of
  /// [source], points at.
  ///
  /// A target starting with `/` is from the package root; otherwise it is
  /// relative to the folder of [source] (`''` is the package root). `.` and
  /// `..` are applied, `\` is read as `/`, and a result that names no part is
  /// retried percent-decoded. When neither names a part, the literal result
  /// is returned. The spelling is the target's, not the part's; use
  /// [canonicalPartName] for that.
  String resolve(String source, String target) {
    final String name = _plain(source);
    final int slash = name.lastIndexOf('/');
    final String folder = slash < 0 ? '' : name.substring(0, slash + 1);
    final String slashed = target.replaceAll(r'\', '/');
    final String joined = slashed.startsWith('/') ? slashed : '$folder$slashed';
    final String resolved = _applySegments(joined);
    if (_parts.containsKey(resolved.toLowerCase())) return '/$resolved';
    try {
      final String decoded = _applySegments(Uri.decodeFull(joined));
      if (_parts.containsKey(decoded.toLowerCase())) return '/$decoded';
    } on ArgumentError {
      // Not valid percent-encoding: keep the literal name.
    } on FormatException {
      // The escapes do not decode to UTF-8: keep the literal name.
    }
    return '/$resolved';
  }

  /// Gives the existing part [name] new content, which is written instead of
  /// its original bytes. The part is loaded from now on.
  ///
  /// Throws [ArgumentError] when there is no such part.
  void setContent(String name, PartContent content) {
    final _Part? part = _parts[_key(name)];
    if (part == null) {
      throw ArgumentError.value(name, 'name', 'The package has no such part.');
    }
    part.content = content;
  }

  /// Whether [name] can name a new part as given: it names no part yet, is
  /// not a folder (empty, or ending with `/`), is neither
  /// `[Content_Types].xml` nor a relationships part (`_rels/….rels`), no
  /// part lives under it (`/word` while `/word/document.xml` exists), and it
  /// does not live under a part. Names are compared without regard to case
  /// or slash direction. A name holding `%` is refused, since it may be
  /// percent-encoded (`%5BContent_Types%5D.xml`).
  ///
  /// A relationship target read from a file is untrusted: check it with
  /// this before [addPart] creates a part at it, since [addPart] throws on
  /// package metadata and a name that is a prefix of another part's makes
  /// an invalid package.
  bool isNewPartName(String name) {
    final String slashed = name.replaceAll(r'\', '/');
    final String plain = _plain(slashed);
    if (plain.isEmpty ||
        slashed.endsWith('/') ||
        plain.contains('%') ||
        plain.toLowerCase() == _contentTypesPart.toLowerCase() ||
        _sourceOfRels(plain) != null) {
      return false;
    }
    final String key = plain.toLowerCase();
    if (_parts.containsKey(key)) {
      return false;
    }
    if (key.length > _longName) return !_touchesPart(key);
    // A part it would be below.
    for (int at = key.indexOf('/'); at >= 0; at = key.indexOf('/', at + 1)) {
      if (_parts.containsKey(key.substring(0, at))) return false;
    }
    // A part below it. Two folders may share a number, and a part may have
    // left its folder, so a number known is looked up in the names.
    Set<int>? folders = _folders;
    if (folders == null) {
      folders = _folders = <int>{};
      for (final String other in _parts.keys) {
        visits++;
        _addFolders(folders, other);
      }
    }
    return !folders.contains(_hashUpTo(key, (_) {})) || !_touchesPart(key);
  }

  /// The longest name [isNewPartName] looks up folder by folder: cutting a
  /// long name at each `/` takes time with the square of its length.
  static const int _longName = 256;

  /// Whether a part lives under the lower-cased name [key], or [key] under a
  /// part: a walk over every part.
  bool _touchesPart(String key) {
    final String below = '$key/';
    for (final String other in _parts.keys) {
      visits++;
      if (other.startsWith(below) || key.startsWith('$other/')) return true;
    }
    return false;
  }

  static void _addFolders(Set<int> folders, String key) =>
      _hashUpTo(key, folders.add);

  /// A hash of [key]. [onFolder] gets the hash of each folder it is in, the
  /// beginnings of [key] that a `/` follows, on the way.
  static int _hashUpTo(String key, void Function(int hash) onFolder) {
    int hash = 7;
    for (int i = 0; i < key.length; i++) {
      final int unit = key.codeUnitAt(i);
      if (unit == 0x2F) onFolder(hash);
      hash = (hash * 31 + unit) & 0x3FFFFFFF;
    }
    return hash;
  }

  static final RegExp _trailingNumber = RegExp(r'(\d+)\.[^/.]*$');

  /// The number [name] ends with before its extension (`image7.png` is 7);
  /// `null` for none, or one too large to read.
  static int? _numberOf(String name) =>
      int.tryParse(_trailingNumber.firstMatch(name)?.group(1) ?? '');

  /// The highest number a part below [folder] (lower case, such as
  /// `xl/media`), at any depth, ends its name with before its extension
  /// (`image7.png` is 7), or 0 when there is none.
  ///
  /// The first call for a folder walks the parts; the package keeps the
  /// answer true from then on.
  int highestNumberBelow(String folder) {
    final known = _numbers[folder];
    if (known != null) return known.tally.highest ?? 0;
    final RegExp names = RegExp(
      '^/${RegExp.escape(folder)}/',
      caseSensitive: false,
    );
    final NumberTally tally = NumberTally();
    _numbers[folder] = (names: names, tally: tally);
    for (final _Part part in _parts.values) {
      visits++;
      if (!names.hasMatch(part.name)) continue;
      final int? number = _numberOf(part.name);
      if (number != null) tally.add(number);
    }
    return tally.highest ?? 0;
  }

  /// Puts [part] in the package as [key], after every other part, and
  /// counts it.
  void _insertPart(String key, _Part part) {
    _parts[key] = part;
    _joined(key, part);
  }

  /// Follows [part], which just joined the package as [key], in the counts
  /// made so far.
  void _joined(String key, _Part part) {
    final Set<int>? folders = _folders;
    if (folders != null) _addFolders(folders, key);
    _countNumber(part, (NumberTally tally) => tally.add);
  }

  /// Takes the part [key], which the package has, out of it and of the
  /// counts.
  void _takePart(String key) =>
      _countNumber(_parts.remove(key)!, (NumberTally tally) => tally.remove);

  void _countNumber(
    _Part part,
    void Function(int number) Function(NumberTally tally) count,
  ) {
    for (final (:RegExp names, :NumberTally tally) in _numbers.values) {
      if (!names.hasMatch(part.name)) continue;
      final int? number = _numberOf(part.name);
      if (number != null) count(tally)(number);
    }
  }

  /// Adds a part of [contentType] with [content] and returns its name.
  ///
  /// When [preferredName] is taken, its number is raised until the name is
  /// free: `/xl/worksheets/sheet3.xml` becomes `sheet4.xml`, and a name
  /// without a number gets `2`, `3` and so on. Names are compared without
  /// regard to case. The content type is declared as an override; with
  /// [byExtension] it is declared as a default for the name's extension
  /// instead, added when there is none, reused when it has the same type,
  /// and replaced by an override when the extension maps to another type.
  ///
  /// Throws [ArgumentError] when [preferredName] is empty, names a folder, or
  /// is `[Content_Types].xml` or a relationships part.
  String addPart(
    String preferredName,
    String contentType,
    PartContent content, {
    bool byExtension = false,
  }) {
    final String plain = _plain(preferredName);
    if (plain.isEmpty ||
        plain.endsWith('/') ||
        plain.toLowerCase() == _contentTypesPart.toLowerCase() ||
        _sourceOfRels(plain) != null) {
      throw ArgumentError.value(
        preferredName,
        'preferredName',
        'Must name a part, not a folder or package metadata.',
      );
    }
    final String name = _raised(plain, _parts.containsKey);
    final _Part part = _Part('/$name', null)..content = content;
    final int dot = name.lastIndexOf('.');
    final String extension = dot > name.lastIndexOf('/') + 1
        ? name.substring(dot + 1)
        : '';
    _insertPart(name.toLowerCase(), part);
    if (byExtension && extension.isNotEmpty && !extension.contains('/')) {
      ensureDefault(extension, contentType);
      if (_sameType(_contentTypes.defaultTypeOf(extension), contentType)) {
        return part.name;
      }
    }
    _contentTypes.replaceOverride(part.name, contentType);
    return part.name;
  }

  /// Declares [type] as the default for [extension] (without the dot) when
  /// it has none, and returns whether it added one. An extension that
  /// already maps to a type, the same or another, is left as it is and gives
  /// `false`.
  ///
  /// Throws [ArgumentError] when [extension] is empty or contains a dot.
  bool ensureDefault(String extension, String type) {
    if (_contentTypes.defaultTypeOf(extension) != null) return false;
    _contentTypes.addDefault(extension, type);
    return true;
  }

  /// Removes the default content type of [extension] (without the dot), if
  /// it has one.
  void removeDefault(String extension) =>
      _contentTypes.removeDefault(extension);

  /// Whether a relationship of any part, or of the package root, targets the
  /// part [name].
  ///
  /// Relationships of [exceptSource] (a part name, or `''` for the root) are
  /// not looked at. A relationships part never parsed is parsed into a
  /// throwaway, so it stays byte-copied on writing. Throws an
  /// [OpcFormatException] when one cannot be read.
  bool isReferenced(String name, {String? exceptSource}) {
    final String key = _key(name);
    final String? skip = exceptSource == null ? null : _key(exceptSource);
    final List<String> sourceKeys = <String>{
      ..._relsEntries.keys,
      ..._rels.keys,
    }.toList();
    for (final String sourceKey in sourceKeys) {
      if (sourceKey == skip) continue;
      final String source = _sourceName(sourceKey);
      final Relationships rels;
      final known = _rels[sourceKey];
      if (known != null) {
        rels = known.rels;
      } else {
        final String entry = _relsEntries[sourceKey]!;
        final Uint8List bytes = _readEntry(_zip!, entry);
        rels = _parseXml(
          entry,
          () => Relationships.parse(_pull(bytes, _maxDepth)),
        );
      }
      for (final OpcRelationship r in rels.items) {
        if (!r.external && _key(resolve(source, r.target)) == key) return true;
      }
    }
    return false;
  }

  /// Takes the part [name] out of the package with its content type override
  /// and its own relationships, and returns what [restorePart] needs to put
  /// it back exactly.
  ///
  /// Relationships that point at the part stay; removing them is the
  /// caller's job. Never parses the part's own relationships. Throws
  /// [ArgumentError] when there is no such part.
  DetachedPart detachPart(String name) {
    final String key = _key(name);
    final _Part? part = _parts[key];
    if (part == null) {
      throw ArgumentError.value(name, 'name', 'The package has no such part.');
    }
    final int index = _parts.keys.toList().indexOf(key);
    final String? type = _contentTypes.overrideTypeOf(part.name);
    final DetachedPart detached = DetachedPart._(
      key,
      part,
      index,
      type,
      _relsEntries.remove(key),
      _rels.remove(key),
    );
    _takePart(key);
    _contentTypes.removeOverride(part.name);
    return detached;
  }

  /// Puts [part], from [detachPart] of this package, back: at its place in
  /// [partNames], with its override and its relationships. Throws
  /// [StateError] when a part of that name exists now.
  void restorePart(DetachedPart part) {
    final String key = part._key;
    if (_parts.containsKey(key)) {
      throw StateError('The package already has the part ${part.name}.');
    }
    if (part._index >= _parts.length) {
      _insertPart(key, part._part);
    } else {
      final List<MapEntry<String, _Part>> entries = _parts.entries.toList()
        ..insert(part._index, MapEntry<String, _Part>(key, part._part));
      _parts
        ..clear()
        ..addEntries(entries);
      _joined(key, part._part);
    }
    final String? type = part._overrideType;
    if (type != null) _contentTypes.replaceOverride(part.name, type);
    final String? relsEntry = part._relsEntry;
    if (relsEntry != null) _relsEntries[key] = relsEntry;
    final rels = part._rels;
    if (rels != null) _rels[key] = rels;
  }

  static bool _sameType(String? a, String b) =>
      a != null && a.toLowerCase() == b.toLowerCase();

  /// Adds a relationship to [source] (a part name, or `''` for the package
  /// root) and returns its id: [id] when given, else `rId<n>` with the
  /// lowest `n` free and not in [reservedIds], ids something names without a
  /// relationship that a new one must not answer.
  ///
  /// [target] is written as given, relative to [source] or absolute. With
  /// [external] it is an outside address. Throws [ArgumentError] when
  /// [source] is neither `''` nor a part, [type] or [target] is empty, or
  /// [id] is empty or already used, and an [OpcFormatException] when the
  /// existing relationships cannot be read.
  String addRelationship(
    String source, {
    required String type,
    required String target,
    bool external = false,
    String? id,
    Set<String> reservedIds = const <String>{},
  }) {
    if (_key(source).isNotEmpty && !hasPart(source)) {
      throw ArgumentError.value(
        source,
        'source',
        'The package has no such part.',
      );
    }
    final Relationships rels = _relsOf(source, create: true)!;
    if (id != null) return rels.add(type, target, id: id, external: external);
    return rels.add(
      type,
      target,
      id: rels.lowestFreeId(reservedIds.contains),
      external: external,
    );
  }

  /// The id `rId<n>` with the lowest `n` that no relationship of [source] (a
  /// part name, or `''` for the package root) has and [reserved] does not
  /// hold back; nothing is added.
  ///
  /// Throws an [OpcFormatException] when the relationships cannot be read.
  String freeRelationshipId(String source, bool Function(String id) reserved) =>
      (_relsOf(source, create: false) ?? Relationships()).lowestFreeId(
        reserved,
      );

  /// Marks the relationships of [source] (a part name, or `''` for the
  /// package root) as they are now, for [restoreRelationships]: how what is
  /// added for one write only is taken back after it. Reads nothing.
  RelationshipsMark markRelationships(String source) {
    final String key = _key(source);
    final known = _rels[key];
    final String? entry = _relsEntries[key];
    final List<String> keys = _relsEntries.keys.toList();
    return RelationshipsMark._(
      key,
      entry,
      entry == null ? const <String>[] : keys.sublist(keys.indexOf(key) + 1),
      known,
      known?.rels.items.length ?? 0,
    );
  }

  /// Puts the relationships of the source of [mark] back as they were when
  /// it was made, after relationships were only added to them: an input
  /// entry never parsed then is copied from its bytes again, at its place
  /// among the entries never parsed (before the first of those that followed
  /// it then and still are), so the write order is the same, the
  /// relationships parsed then keep those they had, and a source that had
  /// none has none.
  void restoreRelationships(RelationshipsMark mark) {
    final String key = mark._key;
    final String? entry = mark._entry;
    final known = mark._known;
    if (entry != null) {
      _rels.remove(key);
      _relsEntries.remove(key);
      final Set<String> after = mark._after.toSet();
      final List<MapEntry<String, String>> entries = _relsEntries.entries
          .toList();
      int at = entries.indexWhere(
        (MapEntry<String, String> e) => after.contains(e.key),
      );
      if (at < 0) at = entries.length;
      entries.insert(at, MapEntry<String, String>(key, entry));
      _relsEntries
        ..clear()
        ..addEntries(entries);
    } else if (known == null) {
      _rels.remove(key);
    } else {
      _rels[key] = known;
      known.rels.truncate(mark._length);
    }
  }

  /// Removes the relationship [id] of [source] (a part name, or `''` for the
  /// package root), every one of them when a file repeats the id. An id or a
  /// source that has none does nothing.
  ///
  /// Throws an [OpcFormatException] when the relationships cannot be read.
  void removeRelationship(String source, String id) {
    _relsOf(
      source,
      create: false,
    )?.removeWhere((OpcRelationship r) => r.id == id);
  }

  /// Removes the part [name], its content type override, its own
  /// relationships and every relationship that targets it. An unknown name
  /// does nothing.
  ///
  /// Without [sources] it reads every relationships part of the package, so
  /// it throws an [OpcFormatException] when one cannot be read. With
  /// [sources] (part names, `''` for the package root) only the
  /// relationships of those sources are read and searched; the caller
  /// vouches that no other part refers to [name], and every other
  /// relationships part stays as it was, an unread one byte for byte.
  void removePart(String name, {Iterable<String>? sources}) {
    final String key = _key(name);
    final _Part? part = _parts[key];
    if (part == null) return;
    final List<String> sourceKeys = sources == null
        ? <String>{..._relsEntries.keys, ..._rels.keys}.toList()
        : <String>[
            for (final String source in sources)
              if (_relsEntries.containsKey(_key(source)) ||
                  _rels.containsKey(_key(source)))
                _key(source),
          ];
    for (final String sourceKey in sourceKeys) {
      // The part's own relationships go with it; never parse them.
      if (sourceKey == key) continue;
      final String source = _sourceName(sourceKey);
      _relsOf(source, create: false)!.removeWhere(
        (OpcRelationship r) =>
            !r.external && _key(resolve(source, r.target)) == key,
      );
    }
    _takePart(key);
    _contentTypes.removeOverride(part.name);
    _rels.remove(key);
    _relsEntries.remove(key);
  }

  /// Checks that every entry of the input archive can be read (declared
  /// size and CRC-32), parsing and keeping nothing, so that [writeTo] cannot
  /// fail on a part never loaded. A package without input has nothing to
  /// check.
  ///
  /// Throws an [OpcFormatException] of kind [OpcFormatKind.zip] naming the
  /// first damaged entry.
  void verifyEntries() {
    final ZipReader? zip = _zip;
    if (zip == null) return;
    try {
      zip.verifyEntries();
    } on ZipReadError catch (e) {
      throw OpcFormatException(OpcFormatKind.zip, part: e.entry, cause: e);
    }
  }

  /// Writes the package to [zip]: `[Content_Types].xml`, the relationships
  /// parts (the package's first, then the input's in its order, then new
  /// ones in the order they were made), then every part in [partNames] order,
  /// from its content when a model set it, else from its original bytes.
  ///
  /// A relationships part of the input that was never parsed is copied from
  /// its original bytes, so a malformed one does not stop the write. Throws
  /// an [OpcFormatException] when an entry cannot be read. The archive is
  /// incomplete then; abandon it.
  void writeTo(ZipWriter zip) {
    final Utf8Buffer types = Utf8Buffer();
    _contentTypes.write(XmlWriter(types));
    zip.addChunks(_contentTypesPart, types.takeChunks());

    // Package relationships first, then the rest. An input part never
    // parsed is copied from its bytes; a parsed or new one is written from
    // the model (an input one even when empty, a new empty one not at all).
    // Those of the input in its order, parsed or not, then the new ones in
    // the order they were made.
    final List<String> all = <String>[..._relsEntries.keys, ..._rels.keys];
    final List<String> input = <String>[
      for (final String k in all)
        if (_relsOrder.containsKey(k)) k,
    ]..sort((String a, String b) => _relsOrder[a]!.compareTo(_relsOrder[b]!));
    final List<String> ordered = <String>[
      ...input,
      ...all.where((String k) => !_relsOrder.containsKey(k)),
    ];
    final List<String> keys = <String>[
      ...ordered.where((String k) => k.isEmpty),
      ...ordered.where((String k) => k.isNotEmpty),
    ];
    for (final String key in keys) {
      final String? pending = _relsEntries[key];
      if (pending != null) {
        zip.add(pending, _readEntry(_zip!, pending));
        continue;
      }
      final entry = _rels[key]!;
      if (entry.rels.items.isEmpty && !entry.fromInput) continue;
      final Utf8Buffer out = Utf8Buffer();
      entry.rels.write(XmlWriter(out));
      zip.addChunks(_relsName(entry.source), out.takeChunks());
    }

    for (final _Part part in _parts.values) {
      final String entry = part.name.substring(1);
      final PartContent? content = part.content;
      if (content != null) {
        zip.addChunks(entry, content.encode());
      } else {
        zip.add(entry, _readEntry(_zip!, part.zipName!));
      }
    }
  }

  /// The relationships of [source], parsed on first use.
  Relationships? _relsOf(String source, {required bool create}) {
    final String plain = _plain(source);
    final String key = plain.toLowerCase();
    final known = _rels[key];
    if (known != null) return known.rels;
    final String? entry = _relsEntries[key];
    Relationships? rels;
    if (entry != null) {
      final Uint8List bytes = _readEntry(_zip!, entry);
      rels = _parseXml(
        _relsName(plain),
        () => Relationships.parse(_pull(bytes, _maxDepth)),
      );
      _relsEntries.remove(key);
    } else if (create) {
      rels = Relationships();
    }
    if (rels != null) {
      _rels[key] = (source: plain, rels: rels, fromInput: entry != null);
    }
    return rels;
  }

  /// The source part name (no slash) for the lower-cased [key], from the
  /// parsed or pending relationships.
  String _sourceName(String key) {
    final known = _rels[key];
    if (known != null) return known.source;
    final String entry = _relsEntries[key]!;
    return _sourceOfRels(entry)!;
  }

  static String _relsName(String source) {
    final int slash = source.lastIndexOf('/');
    final String folder = slash < 0 ? '' : source.substring(0, slash + 1);
    final String name = slash < 0 ? source : source.substring(slash + 1);
    return '${folder}_rels/$name.rels';
  }

  /// The source part of a relationships entry name (`''` for the package),
  /// or `null` when [name] is not `<folder>/_rels/<name>.rels`.
  static String? _sourceOfRels(String name) {
    final String plain = _plain(name);
    if (!plain.toLowerCase().endsWith('.rels')) return null;
    final int slash = plain.lastIndexOf('/');
    final String folder = slash < 0 ? '' : plain.substring(0, slash);
    final String file = plain.substring(slash + 1, plain.length - 5);
    final int up = folder.lastIndexOf('/');
    final String last = up < 0 ? folder : folder.substring(up + 1);
    if (last.toLowerCase() != '_rels') return null;
    final String parent = up < 0 ? '' : folder.substring(0, up + 1);
    return '$parent$file';
  }

  static bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

  /// [name] (no leading slash) when [taken] refuses its lower-cased form,
  /// else [name] with its number raised until [taken] refuses it:
  /// `xl/worksheets/sheet3.xml` becomes `sheet4.xml`, and a name without a
  /// number gets `2`, `3` and so on.
  static String _raised(String name, bool Function(String key) taken) {
    if (!taken(name.toLowerCase())) return name;
    final int slash = name.lastIndexOf('/') + 1;
    final int dot = name.lastIndexOf('.');
    final int end = dot > slash ? dot : name.length;
    int digits = end;
    while (digits > slash && _isDigit(name.codeUnitAt(digits - 1))) {
      digits--;
    }
    final String stem = name.substring(0, digits);
    final String ext = name.substring(end);
    int n = digits == end ? 2 : int.parse(name.substring(digits, end)) + 1;
    while (taken('$stem$n$ext'.toLowerCase())) {
      n++;
    }
    return '$stem$n$ext';
  }

  /// [name] with `/` separators and no leading `/`.
  static String _plain(String name) =>
      name.replaceAll(r'\', '/').replaceFirst(RegExp('^/+'), '');

  static String _key(String name) => _plain(name).toLowerCase();

  static String _applySegments(String path) {
    final List<String> out = <String>[];
    for (final String segment in path.split('/')) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (out.isNotEmpty) out.removeLast();
        continue;
      }
      out.add(segment);
    }
    return out.join('/');
  }

  static XmlPullReader _pull(Uint8List bytes, int maxDepth) =>
      XmlPullReader.fromBytes(bytes, maxDepth: maxDepth);

  static Uint8List _readEntry(ZipReader zip, String name) {
    try {
      return zip.read(name);
    } on ZipReadError catch (e) {
      throw OpcFormatException(OpcFormatKind.zip, part: name, cause: e);
    }
  }

  static T _parseXml<T>(String part, T Function() body) {
    try {
      return body();
    } on XmlParseException catch (e) {
      throw OpcFormatException(OpcFormatKind.xml, part: part, cause: e);
    }
  }
}
