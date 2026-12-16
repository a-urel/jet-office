/// Tables of contents: [DocxTableOfContents], a view of a `TOC` field of a
/// document's body, and its entries as they stand in the file.
///
/// New in jet_office (decision 0032); quds_office_engine has no table of
/// contents, so this is not ported from Quds.
///
/// A `TOC` field spreads over paragraphs: its `begin` mark and its first entry
/// share one, and its `end` mark often stands in a paragraph of its own. The
/// model keeps those paragraphs as blocks and the marks as run content
/// (`fields.dart`), and this library reads them: it pairs the marks over the
/// body in one pass, keeps what it read until the next edit ([ContentsIndex]),
/// and changes nothing. What makes the entries anew is in
/// `table_of_contents_rebuild.dart`.
library;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart' show OpaqueXml;
import '../../xml/xml_pull_reader.dart';
import '../read_exception.dart' show DocxReadException;
import '../story_reader.dart' show readerOfCaptured;
import '../toc_instruction.dart';
import 'blocks.dart';
import 'inlines.dart';
import 'run_content.dart';
import 'sections.dart';
import 'styles.dart';
import 'table_of_contents_rebuild.dart';

/// What a view reads its field from: the blocks of the body now, the styles,
/// which may throw a [DocxReadException], the depth limit the document was read
/// with, a number that changes with every edit of the document, and the bookmark
/// names of every story of the document and of its file, which a new one must
/// not take (the blocks' own need not be among them); and for an update, the
/// last section, and what runs the edits as one change.
typedef ContentsSource = ({
  List<DocxBlock> blocks,
  DocxStyles Function() styles,
  int maxDepth,
  int Function() revision,
  Set<String> Function() bookmarkNames,
  DocxSection Function() finalSection,
  void Function(void Function() edit) transaction,
});

/// A table of contents of a document: a `TOC` field and the entries cached in
/// it.
///
/// It is a view. The paragraphs of the table stay blocks of the body
/// ([DocxTable] cells and content controls included), which can be edited as
/// any other, and the view follows them: the first use after an edit reads the
/// body again, once for every view. Once the field's `begin` mark is out of the body, or its marks no
/// longer pair, every member throws a [StateError].
///
/// Two views of the same field are equal.
final class DocxTableOfContents {
  DocxTableOfContents._(this._index, this._begin);

  final ContentsIndex _index;

  final DocxFieldMark _begin;

  /// The instruction of the field, as read, such as ` TOC \o "1-3" \h \z \u `.
  String get instruction => _index.fieldOf(_begin).instruction;

  /// The entries cached in the field, in order: one for each paragraph of its
  /// result that shows any text. The list cannot be modified.
  List<DocxContentsEntry> get entries =>
      List<DocxContentsEntry>.unmodifiable(_index.entriesOf(_begin));

  /// Whether the entries could be made anew from the headings of the document.
  ///
  /// It is `false` when:
  ///
  /// * the instruction holds a switch other than `\o`, `\u`, `\h`, `\z` and
  ///   `\* MERGEFORMAT`, a range that does not read, neither `\o` nor `\u`, or
  ///   a field;
  /// * the field is locked (`w:fldLock`);
  /// * a heading the table would list, or the bookmark an entry names, stands
  ///   where the model does not read paragraphs, such as a content control
  ///   around a table row or cell (a bookmark in a tracked change of a
  ///   paragraph that is read does not count: the heading gets another one);
  /// * a paragraph of the table but the last ends a section, the field begins
  ///   or ends in a hyperlink or a content control of a paragraph, text stands
  ///   on both sides of it in one paragraph, or a bookmark that only begins or
  ///   only ends in the table does so inside a link, a cell or a control;
  /// * the styles part cannot be read.
  bool get canUpdate => _index.canUpdate(_index.fieldOf(_begin));

  /// Makes the entries anew from the headings of the document, and returns
  /// whether that changed anything.
  ///
  /// The headings are those the instruction asks for, as Word finds them: the
  /// paragraphs of the styles `heading 1` to `heading 9` (`\o`) and those with
  /// an outline level (`\u`), in table cells and content controls too. Each
  /// entry holds the heading's text on one line and a link to a bookmark
  /// around it, which is added when the heading has none.
  ///
  /// The new entries show **no page number**, as only Word knows the pages,
  /// and the old numbers are dropped. Word fills them in when it updates the
  /// field: set `DocxDocument.updateFieldsOnOpen` to have it ask when it opens
  /// the file. A number a list gives a heading is not in its new entry either,
  /// until then.
  ///
  /// When the entries already are what the headings give, nothing changes and
  /// the page numbers stay. The instruction, the paragraphs around the table,
  /// its title and a content control around it stay in any case, and each
  /// entry takes the paragraph formatting of the first old one of its level.
  /// A document without headings leaves an empty table.
  ///
  /// The update is one change. It throws a [StateError], before anything
  /// changes, when [canUpdate] is `false`.
  bool updateEntries() {
    if (!canUpdate) {
      throw StateError('The table of contents cannot be updated.');
    }
    return updateContents(_index.source, _index.fieldOf(_begin), entries);
  }

  @override
  bool operator ==(Object other) =>
      other is DocxTableOfContents && identical(other._begin, _begin);

  @override
  int get hashCode => identityHashCode(_begin);

  @override
  String toString() => 'DocxTableOfContents';
}

/// One entry of a [DocxTableOfContents] as the file has it. It is a value: a
/// later edit of the document does not change it.
final class DocxContentsEntry {
  const DocxContentsEntry._({
    required this.text,
    required this.level,
    required this.anchor,
    required this.pageText,
  });

  /// The text of the entry without its page number, so a heading's number and
  /// the tab after it are in it (`1.\tScope`).
  ///
  /// The page number is the last `PAGEREF` field of the entry and is left out
  /// with the tab or the space before it. Without such a field it is what
  /// follows the last tab; a numbered entry with no page number at all, which
  /// nothing tells from one with a page, then loses its title to [pageText].
  final String text;

  /// The level of the entry, 1 to 9, from its paragraph's style (`toc 1` to
  /// `toc 9`, by name, whatever the style's id is), or `null` for another
  /// style.
  final int? level;

  /// The name of the bookmark the entry points at, from its link or from its
  /// page number field, or `null`.
  final String? anchor;

  /// The page number as cached ([text] says where it is read from), or `null`
  /// when there is none. Nothing here says whether it is still right: only Word
  /// knows the pages.
  final String? pageText;

  @override
  String toString() => 'DocxContentsEntry($text)';
}

/// What the contents tables of one body are read into, once for all of them:
/// each field, its entries, and what the model keeps without reading. It is
/// made anew on the first use after an edit, so using each of many tables does
/// not read the body for each.
final class ContentsIndex {
  /// The contents tables of [source], not read yet.
  ContentsIndex(this.source);

  /// What the tables are read from.
  final ContentsSource source;

  int? _revision;

  final Map<DocxFieldMark, ContentsField> _fields =
      Map<DocxFieldMark, ContentsField>.identity();

  Map<DocxFieldMark, List<DocxContentsEntry>>? _entries;

  _Kept? _kept;

  ContentsPieces _pieces = ContentsPieces();

  /// Whether a table of these settings would list a kept paragraph.
  final Map<(bool, bool, int, int), bool> _hides =
      <(bool, bool, int, int), bool>{};

  /// Drops what was read before the last edit and finds the fields.
  void _refresh() {
    final int revision = source.revision();
    if (_revision == revision) return;
    _entries = null;
    _kept = null;
    _pieces = ContentsPieces();
    _hides.clear();
    _fields.clear();
    for (final ContentsField field in contentsFieldsIn(
      source.blocks,
      source.maxDepth,
    )) {
      _fields[field.begin] = field;
    }
    _revision = revision;
  }

  /// The tables, in reading order: each `TOC` field that is in no other field
  /// and whose `begin` and `end` marks stand in paragraphs of one block list.
  List<DocxTableOfContents> tables() {
    _refresh();
    return List<DocxTableOfContents>.unmodifiable(<DocxTableOfContents>[
      for (final DocxFieldMark begin in _fields.keys)
        DocxTableOfContents._(this, begin),
    ]);
  }

  /// The table whose field [begin] starts.
  DocxTableOfContents tableOf(DocxFieldMark begin) =>
      DocxTableOfContents._(this, begin);

  /// Whether a block put at [index] of the body would stand inside a table.
  bool surrounds(int index) {
    _refresh();
    return index > 0 &&
        index < source.blocks.length &&
        _fields.values.any(
          (ContentsField field) =>
              _holds(field, source.blocks[index - 1]) &&
              _holds(field, source.blocks[index]),
        );
  }

  static bool _holds(ContentsField field, DocxBlock block) =>
      field.blocks.any((DocxBlock b) => identical(b, block));

  /// The field [begin] starts; throws a [StateError] when it is gone.
  ContentsField fieldOf(DocxFieldMark begin) {
    _refresh();
    return _fields[begin] ??
        (throw StateError(
          'The table of contents is no longer in the document.',
        ));
  }

  /// The fields of the tables, in reading order; they hold until the next edit.
  List<ContentsField> fields() {
    _refresh();
    return _fields.values.toList();
  }

  /// Whether the entries of [field], one of [fields], could be made anew
  /// ([DocxTableOfContents.canUpdate]).
  bool canUpdate(ContentsField field) {
    final TocInstruction toc = parseTocInstruction(field.instruction)!;
    return toc.isKnown &&
        field.instructionReads &&
        !_isLocked(field.begin, source.maxDepth) &&
        canRebuildContents(field, source.maxDepth, _pieces) &&
        !hidesHeading(toc, entriesOf(field.begin));
  }

  /// The entries of the field [begin] starts; throws as [fieldOf] does.
  List<DocxContentsEntry> entriesOf(DocxFieldMark begin) {
    fieldOf(begin);
    return (_entries ??= _readEntries())[begin]!;
  }

  Map<DocxFieldMark, List<DocxContentsEntry>> _readEntries() {
    final _EntryReader reader = _EntryReader(_fields, _styles());
    // A paragraph one table ends in and another begins in is read once.
    final Set<DocxBlock> read = Set<DocxBlock>.identity();
    for (final ContentsField field in _fields.values) {
      for (final DocxBlock top in field.blocks) {
        if (!read.add(top)) continue;
        visitBlocks(top, (DocxBlock block) {
          if (block is DocxParagraph) reader.paragraph(block);
        });
      }
    }
    return reader.entries;
  }

  /// Whether a paragraph [toc] lists, or a bookmark one of [entries] names,
  /// may stand where the model does not read paragraphs; `true` when the
  /// styles cannot be read, as nothing tells then.
  bool hidesHeading(TocInstruction toc, List<DocxContentsEntry> entries) {
    _refresh();
    final DocxStyles? styles = _styles();
    if (styles == null) return true;
    final _Kept kept = _kept ??= _readKept();
    return (_hides[(
          toc.headingStyles,
          toc.outlineLevels,
          toc.firstLevel,
          toc.lastLevel,
        )] ??= kept.paragraphs.any(
          (_KeptParagraph p) =>
              contentsLevelOf(toc, styles, p.style, p.level) != null,
        )) ||
        entries.any(
          (DocxContentsEntry entry) => kept.bookmarks.contains(entry.anchor),
        );
  }

  _Kept _readKept() {
    final _Kept kept = _Kept();
    visitKeptXml(
      source.blocks,
      (OpaqueXml xml) => kept.add(readerOfCaptured(xml, source.maxDepth)),
    );
    return kept;
  }

  /// The styles, or `null` when their part cannot be read.
  DocxStyles? _styles() {
    try {
      return source.styles();
    } on DocxReadException {
      return null;
    }
  }
}

/// A `TOC` field found: its `begin` and `end` marks, its instruction, whether
/// nothing but instruction text makes that up, and the blocks from the
/// paragraph that holds the `begin` to the one that holds the `end`.
typedef ContentsField = ({
  DocxFieldMark begin,
  DocxFieldMark end,
  String instruction,
  bool instructionReads,
  List<DocxBlock> blocks,
});

/// The `TOC` fields of [blocks] a [DocxTableOfContents] can show, in reading
/// order.
List<ContentsField> contentsFieldsIn(List<DocxBlock> blocks, int maxDepth) =>
    (_FieldFinder(maxDepth)..list(blocks)).found;

/// A field whose `begin` was met and whose `end` was not.
final class _OpenField {
  _OpenField(this.begin, this.blocks, this.index, this.foundBefore);

  final DocxFieldMark begin;

  /// The list of the block that holds [begin], and its index there.
  final List<DocxBlock> blocks;
  final int index;

  /// How many tables were found before it: those after are inside it, if its
  /// `end` comes.
  final int foundBefore;

  final StringBuffer instruction = StringBuffer();
  bool instructionReads = true;
  bool separated = false;
  bool broken = false;
}

/// Pairs the field marks of a block list and of everything in it, in one pass.
/// Marks pair as brackets do, typed fields' as those that stayed runs; a `begin`
/// whose `end` never comes opens nothing, so it hides no table after it.
final class _FieldFinder {
  _FieldFinder(this._maxDepth);

  final int _maxDepth;

  final List<ContentsField> found = <ContentsField>[];

  final List<_OpenField> _open = <_OpenField>[];

  void list(List<DocxBlock> blocks) {
    for (int i = 0; i < blocks.length; i++) {
      switch (blocks[i]) {
        case final DocxParagraph paragraph:
          _inlines(paragraph.inlines, blocks, i);
        case final DocxTable table:
          for (final Object child in tableChildrenOf(table)) {
            if (child is OpaqueXml) _opaque(child);
            if (child is! DocxTableRow) continue;
            for (final Object cell in rowChildrenOf(child)) {
              if (cell is OpaqueXml) _opaque(cell);
              if (cell is DocxTableCell) list(cell.blocks);
            }
          }
        case final DocxBlockContentControl control:
          list(control.blocks);
        case final DocxOpaqueBlock block:
          _opaque(opaqueBlockXml(block));
      }
    }
  }

  /// Nothing says any more which mark belongs to which field. The mark lost
  /// may be the `end` of any open field, so what they may hold is not listed.
  void _lose() {
    if (_open.isNotEmpty) found.length = _open.first.foundBefore;
    _open.clear();
  }

  void _opaque(OpaqueXml xml) {
    if (xml.xml.contains('fldChar') &&
        !_marksPair(readerOfCaptured(xml, _maxDepth))) {
      _lose();
    }
  }

  void _inlines(List<DocxInline> inlines, List<DocxBlock> blocks, int index) {
    for (final DocxInline inline in inlines) {
      final List<DocxInline>? held = heldInlinesOf(inline);
      if (held != null) {
        _inlines(held, blocks, index);
      } else if (inline is DocxRun) {
        for (final DocxRunContent content in inline.content) {
          _content(content, blocks, index);
        }
      } else if (inline is DocxOpaqueInline) {
        if (opaqueInlineBreaksFields(inline)) {
          _lose();
        } else if (opaqueInlineHoldsRuns(inline) &&
            _open.isNotEmpty &&
            !_open.last.separated) {
          _open.last.instructionReads = false;
        }
      }
    }
  }

  void _content(DocxRunContent content, List<DocxBlock> blocks, int index) {
    final _OpenField? top = _open.lastOrNull;
    switch (content) {
      case DocxFieldMark(type: DocxFieldMarkType.begin):
        if (top != null && !top.separated) top.instructionReads = false;
        _open.add(_OpenField(content, blocks, index, found.length));
      case DocxFieldMark(type: DocxFieldMarkType.separate):
        if (top == null) return;
        if (top.separated) top.broken = true;
        top.separated = true;
      case DocxFieldMark(type: DocxFieldMarkType.end):
        if (_open.isNotEmpty) {
          _close(_open.removeLast(), content, blocks, index);
        }
      case DocxFieldInstruction(:final String text):
        if (top != null && !top.separated) top.instruction.write(text);
      case DocxOpaqueRunContent(
            :final String localName,
            :final String namespaceUri,
          )
          when localName == 'fldChar' && namespaceUri == Ns.w:
        _lose();
      default:
        break;
    }
  }

  /// Keeps [field], whose `end` is [end], in the block at [index] of [blocks],
  /// when it is a table of contents, and drops the tables inside it.
  void _close(
    _OpenField field,
    DocxFieldMark end,
    List<DocxBlock> blocks,
    int index,
  ) {
    found.length = field.foundBefore;
    if (field.broken || !identical(field.blocks, blocks)) return;
    final String instruction = field.instruction.toString();
    if (parseTocInstruction(instruction) == null) return;
    found.add((
      begin: field.begin,
      end: end,
      instruction: instruction,
      instructionReads: field.instructionReads,
      blocks: blocks.sublist(field.index, index + 1),
    ));
  }
}

/// Whether the field marks in the element [r] is on pair among themselves.
bool _marksPair(XmlPullReader r) {
  int open = 0;
  final int depth = r.depth;
  while (true) {
    if (r.eventType == XmlEventType.startElement &&
        r.localName == 'fldChar' &&
        r.namespaceUri == Ns.w) {
      switch (r.getAttribute('fldCharType', namespaceUri: Ns.w)) {
        case 'begin':
          open++;
        case 'separate' when open > 0:
          break;
        case 'end' when open > 0:
          open--;
        default:
          return false;
      }
    }
    if (r.eventType == XmlEventType.endElement && r.depth < depth) break;
    if (!r.next()) break;
  }
  return open == 0;
}

/// Calls [visit] with every element of [blocks] the model keeps without
/// reading its paragraphs: an opaque block, and a child of a table or a row
/// that is no row or cell.
void visitKeptXml(List<DocxBlock> blocks, void Function(OpaqueXml xml) visit) {
  for (final DocxBlock top in blocks) {
    visitBlocks(top, (DocxBlock block) {
      switch (block) {
        case DocxOpaqueBlock():
          visit(opaqueBlockXml(block));
        case DocxTable():
          for (final Object child in tableChildrenOf(block)) {
            if (child is OpaqueXml) visit(child);
            if (child is DocxTableRow) {
              rowChildrenOf(child).whereType<OpaqueXml>().forEach(visit);
            }
          }
        case DocxParagraph() || DocxBlockContentControl():
          break;
      }
    });
  }
}

/// Whether the field [begin] starts is locked (`w:fldLock`).
bool _isLocked(DocxFieldMark begin, int maxDepth) {
  final OpaqueXml? xml = fieldMarkXml(begin);
  if (xml == null) return false;
  final String? lock = readerOfCaptured(
    xml,
    maxDepth,
  ).getAttribute('fldLock', namespaceUri: Ns.w);
  return lock == '1' || lock == 'true' || lock == 'on';
}

/// The built-in heading styles by name, in any case.
final RegExp _headingName = RegExp(r'^heading ([1-9])$', caseSensitive: false);

/// The built-in entry styles by name, in any case.
final RegExp _entryName = RegExp(r'^toc ([1-9])$', caseSensitive: false);

/// The number in the name of the style [id] when [pattern] matches it.
int? _numberInName(DocxStyles? styles, String? id, RegExp pattern) {
  final String? name = id == null ? null : styles?.byId(id)?.name;
  final String? number = name == null ? null : pattern.firstMatch(name)?[1];
  return number == null ? null : int.parse(number);
}

/// The level, 1 to 9, of an entry whose paragraph has the style [id], or `null`
/// for a style that is no entry's.
int? contentsEntryLevel(DocxStyles? styles, String? id) =>
    _numberInName(styles, id, _entryName);

/// The level, 1 to 9, at which [toc] lists a paragraph of the style [styleId]
/// whose own outline level is [ownLevel] (0 to 9), or `null` when it does not
/// list it. A heading style's number goes before an outline level.
int? contentsLevelOf(
  TocInstruction toc,
  DocxStyles styles,
  String? styleId,
  int? ownLevel,
) {
  bool inRange(int level) => level >= toc.firstLevel && level <= toc.lastLevel;
  if (toc.headingStyles) {
    final int? level = _numberInName(styles, styleId, _headingName);
    if (level != null && inRange(level)) return level;
  }
  if (!toc.outlineLevels) return null;
  final int? outline = ownLevel ?? outlineLevelOfStyle(styles, styleId);
  return outline != null && outline < 9 && inRange(outline + 1)
      ? outline + 1
      : null;
}

/// The style and the own outline level of a paragraph the model keeps.
typedef _KeptParagraph = ({String? style, int? level});

/// What the elements a body keeps without reading their paragraphs hold.
final class _Kept {
  /// Their paragraphs, each style and level once.
  final Set<_KeptParagraph> paragraphs = <_KeptParagraph>{};

  /// The names of the bookmarks inside them. An element that is a bookmark
  /// itself, one between the blocks, hides nothing and is not among them.
  final Set<String> bookmarks = <String>{};

  /// Adds what the element [r] is on holds.
  void add(XmlPullReader r) {
    // The `w:` names of the open elements (empty for another namespace), and
    // the style and level of each open paragraph.
    final List<String> open = <String>[];
    final List<_KeptParagraph> inside = <_KeptParagraph>[];
    while (true) {
      switch (r.eventType) {
        case XmlEventType.startElement:
          final String name = r.namespaceUri == Ns.w ? r.localName : '';
          final int depth = open.length;
          final bool inProperties =
              depth >= 2 && open[depth - 1] == 'pPr' && open[depth - 2] == 'p';
          if (name == 'p') {
            inside.add((style: null, level: null));
          } else if (name == 'bookmarkStart' && depth > 0) {
            final String? bookmark = r.getAttribute('name', namespaceUri: Ns.w);
            if (bookmark != null) bookmarks.add(bookmark);
          } else if (inProperties && name == 'pStyle') {
            inside.last = (
              style: r.getAttribute('val', namespaceUri: Ns.w),
              level: inside.last.level,
            );
          } else if (inProperties && name == 'outlineLvl') {
            inside.last = (
              style: inside.last.style,
              level: int.tryParse(
                r.getAttribute('val', namespaceUri: Ns.w) ?? '',
              ),
            );
          }
          open.add(name);
        case XmlEventType.endElement:
          if (open.isEmpty) return;
          if (open.removeLast() == 'p') paragraphs.add(inside.removeLast());
        default:
          break;
      }
      if (open.isEmpty || !r.next()) return;
    }
  }
}

final RegExp _hyperlinkTarget = RegExp(
  r'^\s*HYPERLINK\s(?:.*\s)?\\l\s*(?:"([^"]*)"|([^\s"\\]+))',
  caseSensitive: false,
  dotAll: true,
);

final RegExp _pageTarget = RegExp(
  r'^\s*PAGEREF\s+(?:"([^"]*)"|([^\s"\\]+))',
  caseSensitive: false,
);

/// Reads the results of the contents tables found, paragraph by paragraph.
final class _EntryReader {
  _EntryReader(this._fields, this._styles);

  final Map<DocxFieldMark, ContentsField> _fields;
  final DocxStyles? _styles;

  /// The entries of each table, by its `begin`.
  final Map<DocxFieldMark, List<DocxContentsEntry>> entries =
      Map<DocxFieldMark, List<DocxContentsEntry>>.identity();

  /// The entries of the table being read, or `null` outside one.
  List<DocxContentsEntry>? _table;

  /// Whether that table's instruction leaves page numbers out, so that the last
  /// tab of an entry may be the one after its number.
  bool _omitsPages = false;

  /// The open fields, the table's own first; each has its instruction until
  /// its `separate`, then `null`.
  final List<StringBuffer?> _open = <StringBuffer?>[];

  // What the paragraph being read gave of that table.
  final StringBuffer _text = StringBuffer();
  String? _link;
  String? _linkField;
  String? _page;

  /// Where the text of the last page number field starts.
  int _pageStart = -1;

  /// How many of [_open] are still in their instruction.
  int _instructions = 0;

  bool get _inResult => _open.isNotEmpty && _instructions == 0;

  void paragraph(DocxParagraph paragraph) {
    _inlines(paragraph.inlines, paragraph);
    _finish(paragraph);
  }

  /// Adds the entry [paragraph] gave the table being read, when it shows text.
  void _finish(DocxParagraph paragraph) {
    final String all = _text.toString();
    if (all.trim().isNotEmpty) {
      String text = all;
      String page = '';
      final int tab = all.lastIndexOf('\t');
      if (_pageStart >= 0) {
        page = all.substring(_pageStart);
        text = all.substring(0, _pageStart);
        text = text.endsWith('\t')
            ? text.substring(0, text.length - 1)
            : text.trimRight();
      } else if (tab >= 0 && !_omitsPages) {
        page = all.substring(tab + 1);
        text = all.substring(0, tab);
      }
      _table?.add(
        DocxContentsEntry._(
          text: text,
          level: contentsEntryLevel(_styles, paragraph.style),
          anchor: _link ?? _linkField ?? _page,
          pageText: page.trim().isEmpty ? null : page,
        ),
      );
    }
    _text.clear();
    _link = _linkField = _page = null;
    _pageStart = -1;
  }

  void _inlines(List<DocxInline> inlines, DocxParagraph paragraph) {
    for (final DocxInline inline in inlines) {
      if (inline is DocxHyperlink && _inResult) _link ??= inline.anchor;
      final List<DocxInline>? held = heldInlinesOf(inline);
      if (held != null) {
        _inlines(held, paragraph);
      } else if (inline is DocxRun) {
        for (final DocxRunContent content in inline.content) {
          _content(content, paragraph);
        }
      } else if (_inResult) {
        _text.write(inline.text);
      }
    }
  }

  void _content(DocxRunContent content, DocxParagraph paragraph) {
    switch (content) {
      case DocxFieldMark(type: DocxFieldMarkType.begin):
        if (_table == null) {
          final ContentsField? field = _fields[content];
          if (field == null) return;
          _table = entries[field.begin] = <DocxContentsEntry>[];
          _omitsPages = parseTocInstruction(field.instruction)!.omitsPages;
        }
        _open.add(StringBuffer());
        _instructions++;
      case DocxFieldMark(type: DocxFieldMarkType.separate):
        final String? instruction = _open.lastOrNull?.toString();
        if (instruction == null) return;
        _open.last = null;
        _instructions--;
        if (_open.length > 1) _target(instruction);
      case DocxFieldMark(type: DocxFieldMarkType.end):
        if (_open.isNotEmpty && _open.removeLast() != null) _instructions--;
        // What follows the table in its last paragraph is not of it.
        if (_open.isEmpty && _table != null) {
          _finish(paragraph);
          _table = null;
        }
      case DocxFieldInstruction(:final String text):
        if (_open.isNotEmpty) _open.last?.write(text);
      case DocxText(:final String text):
        if (_inResult) _text.write(text);
      case DocxTab():
        if (_inResult) _text.write('\t');
      case DocxBreak() || DocxCarriageReturn():
        if (_inResult) _text.write('\n');
      default:
        break;
    }
  }

  /// Takes the bookmark the [instruction] of a field of the entry names.
  void _target(String instruction) {
    String? nameIn(RegExp pattern) {
      final RegExpMatch? match = pattern.firstMatch(instruction);
      return match?[1] ?? match?[2];
    }

    _linkField ??= nameIn(_hyperlinkTarget);
    final String? page = nameIn(_pageTarget);
    if (page == null) return;
    _page ??= page;
    _pageStart = _text.length;
  }
}
