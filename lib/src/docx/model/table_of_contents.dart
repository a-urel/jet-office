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
/// body in one pass, holds no state but the `begin` mark of the field found,
/// and changes nothing.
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
import 'styles.dart';

/// What a view reads its field from: the blocks of the body now, the styles,
/// which may throw a [DocxReadException], the depth limit the document was read
/// with, and the bookmark names of every story of the document and of its file,
/// which a new one must not take (the blocks' own need not be among them).
typedef ContentsSource = ({
  List<DocxBlock> blocks,
  DocxStyles Function() styles,
  int maxDepth,
  Set<String> Function() bookmarkNames,
});

/// A table of contents of a document: a `TOC` field and the entries cached in
/// it.
///
/// It is a view. The paragraphs of the table stay blocks of the body
/// ([DocxTable] cells and content controls included), which can be edited as
/// any other, and the view finds its field anew on each use, with a pass over
/// the body. Once the field's `begin` mark is out of the body, or its marks no
/// longer pair, every member throws a [StateError].
///
/// Two views of the same field are equal.
final class DocxTableOfContents {
  DocxTableOfContents._(this._source, this._begin);

  final ContentsSource _source;

  final DocxFieldMark _begin;

  /// The instruction of the field, as read, such as ` TOC \o "1-3" \h \z \u `.
  String get instruction => _find().instruction;

  /// The entries cached in the field, in order: one for each paragraph of its
  /// result that shows any text. The list cannot be modified.
  List<DocxContentsEntry> get entries =>
      List<DocxContentsEntry>.unmodifiable(_entriesOf(_find(), _styles()));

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
  ///   around a table row or cell;
  /// * the styles part cannot be read.
  bool get canUpdate {
    final ContentsField field = _find();
    final TocInstruction toc = parseTocInstruction(field.instruction)!;
    if (!toc.isKnown || !field.instructionReads) return false;
    if (_isLocked(_begin, _source.maxDepth)) return false;
    final DocxStyles? styles = _styles();
    if (styles == null) return false;
    final Set<String> anchors = <String>{
      for (final DocxContentsEntry entry in _entriesOf(field, styles))
        ?entry.anchor,
    };
    bool hides = false;
    visitKeptXml(_source.blocks, (OpaqueXml xml) {
      hides =
          hides ||
          _hidesHeading(
            readerOfCaptured(xml, _source.maxDepth),
            toc,
            styles,
            anchors,
          );
    });
    return !hides;
  }

  ContentsField _find() {
    for (final ContentsField field in contentsFieldsIn(
      _source.blocks,
      _source.maxDepth,
    )) {
      if (identical(field.begin, _begin)) return field;
    }
    throw StateError('The table of contents is no longer in the document.');
  }

  /// The styles, or `null` when their part cannot be read.
  DocxStyles? _styles() {
    try {
      return _source.styles();
    } on DocxReadException {
      return null;
    }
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

  /// The text of the entry without its page number: what stands before the
  /// last tab, so a heading's number and the tab after it are in it
  /// (`1.\tScope`).
  final String text;

  /// The level of the entry, 1 to 9, from its paragraph's style (`toc 1` to
  /// `toc 9`, by name, whatever the style's id is), or `null` for another
  /// style.
  final int? level;

  /// The name of the bookmark the entry points at, from its link or from its
  /// page number field, or `null`.
  final String? anchor;

  /// The page number as cached, the text after the last tab, or `null` when
  /// there is none. Nothing here says whether it is still right: only Word
  /// knows the pages.
  final String? pageText;

  @override
  String toString() => 'DocxContentsEntry($text)';
}

/// The tables of contents in [source], in reading order: each `TOC` field
/// that is in no other field and whose `begin` and `end` marks stand in
/// paragraphs of one block list.
List<DocxTableOfContents> tablesOfContentsIn(ContentsSource source) =>
    List<DocxTableOfContents>.unmodifiable(<DocxTableOfContents>[
      for (final ContentsField field in contentsFieldsIn(
        source.blocks,
        source.maxDepth,
      ))
        DocxTableOfContents._(source, field.begin),
    ]);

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
  _OpenField(this.begin, this.blocks, this.index);

  final DocxFieldMark begin;

  /// The list of the block that holds [begin], and its index there.
  final List<DocxBlock> blocks;
  final int index;

  final StringBuffer instruction = StringBuffer();
  bool instructionReads = true;
  bool separated = false;
  bool broken = false;
}

/// Pairs the field marks of a block list and of everything in it, in one pass.
/// Marks pair as brackets do, typed fields' as those that stayed runs.
final class _FieldFinder {
  _FieldFinder(this._maxDepth);

  final int _maxDepth;

  final List<ContentsField> found = <ContentsField>[];

  final List<_OpenField> _open = <_OpenField>[];

  /// The fields open past [maxFieldNesting], which are only counted.
  int _deeper = 0;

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

  /// Nothing says any more which mark belongs to which field.
  void _lose() {
    _open.clear();
    _deeper = 0;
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
            _deeper == 0 &&
            _open.isNotEmpty &&
            !_open.last.separated) {
          _open.last.instructionReads = false;
        }
      }
    }
  }

  void _content(DocxRunContent content, List<DocxBlock> blocks, int index) {
    final _OpenField? top = _open.isEmpty || _deeper > 0 ? null : _open.last;
    switch (content) {
      case DocxFieldMark(type: DocxFieldMarkType.begin):
        if (top != null && !top.separated) top.instructionReads = false;
        if (_open.length >= maxFieldNesting) {
          _deeper++;
        } else {
          _open.add(_OpenField(content, blocks, index));
        }
      case DocxFieldMark(type: DocxFieldMarkType.separate):
        if (top == null) return;
        if (top.separated) top.broken = true;
        top.separated = true;
      case DocxFieldMark(type: DocxFieldMarkType.end):
        if (_deeper > 0) {
          _deeper--;
        } else if (_open.isNotEmpty) {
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
  /// when it is a table of contents.
  void _close(
    _OpenField field,
    DocxFieldMark end,
    List<DocxBlock> blocks,
    int index,
  ) {
    if (_open.isNotEmpty || field.broken || !identical(field.blocks, blocks)) {
      return;
    }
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

/// Whether the kept element [r] is on holds a paragraph [toc] lists, or a
/// bookmark of [anchors]. The element itself is no such bookmark: one between
/// the blocks hides nothing.
bool _hidesHeading(
  XmlPullReader r,
  TocInstruction toc,
  DocxStyles styles,
  Set<String> anchors,
) {
  // The `w:` names of the open elements (empty for another namespace), and
  // the style and level of each open paragraph.
  final List<String> open = <String>[];
  final List<({String? style, int? level})> paragraphs =
      <({String? style, int? level})>[];
  while (true) {
    switch (r.eventType) {
      case XmlEventType.startElement:
        final String name = r.namespaceUri == Ns.w ? r.localName : '';
        final int depth = open.length;
        final bool inProperties =
            depth >= 2 && open[depth - 1] == 'pPr' && open[depth - 2] == 'p';
        if (name == 'p') {
          paragraphs.add((style: null, level: null));
        } else if (name == 'bookmarkStart' && depth > 0) {
          if (anchors.contains(r.getAttribute('name', namespaceUri: Ns.w))) {
            return true;
          }
        } else if (inProperties && name == 'pStyle') {
          paragraphs.last = (
            style: r.getAttribute('val', namespaceUri: Ns.w),
            level: paragraphs.last.level,
          );
        } else if (inProperties && name == 'outlineLvl') {
          paragraphs.last = (
            style: paragraphs.last.style,
            level: int.tryParse(
              r.getAttribute('val', namespaceUri: Ns.w) ?? '',
            ),
          );
        }
        open.add(name);
      case XmlEventType.endElement:
        if (open.isEmpty) return false;
        if (open.removeLast() == 'p') {
          final ({String? style, int? level}) p = paragraphs.removeLast();
          if (contentsLevelOf(toc, styles, p.style, p.level) != null) {
            return true;
          }
        }
      default:
        break;
    }
    if (open.isEmpty || !r.next()) return false;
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

/// The entries in the result of [field].
List<DocxContentsEntry> _entriesOf(ContentsField field, DocxStyles? styles) {
  final _EntryReader reader = _EntryReader(field, styles);
  for (final DocxBlock top in field.blocks) {
    visitBlocks(top, (DocxBlock block) {
      if (block is DocxParagraph) reader.paragraph(block);
    });
  }
  return reader.entries;
}

/// Reads the result of a field found, paragraph by paragraph.
final class _EntryReader {
  _EntryReader(this._field, this._styles)
    : _omitsPages = parseTocInstruction(_field.instruction)!.omitsPages;

  final ContentsField _field;
  final DocxStyles? _styles;

  /// Whether the instruction leaves page numbers out, so that the last tab of
  /// an entry may be the one after its number.
  final bool _omitsPages;

  final List<DocxContentsEntry> entries = <DocxContentsEntry>[];

  /// Whether the field's `begin` was met.
  bool _started = false;

  /// The open fields, the table's own first; each has its instruction until
  /// its `separate`, then `null`.
  final List<StringBuffer?> _open = <StringBuffer?>[];

  // What the paragraph being read gave.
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
    _text.clear();
    _link = _linkField = _page = null;
    _pageStart = -1;
    _inlines(paragraph.inlines);
    final String all = _text.toString();
    if (all.trim().isEmpty) return;
    final int tab = all.lastIndexOf('\t');
    final bool hasPage = tab >= 0 && (!_omitsPages || _pageStart > tab);
    final String page = hasPage ? all.substring(tab + 1) : '';
    entries.add(
      DocxContentsEntry._(
        text: hasPage ? all.substring(0, tab) : all,
        level: _numberInName(_styles, paragraph.style, _entryName),
        anchor: _link ?? _linkField ?? _page,
        pageText: page.trim().isEmpty ? null : page,
      ),
    );
  }

  void _inlines(List<DocxInline> inlines) {
    for (final DocxInline inline in inlines) {
      if (inline is DocxHyperlink && _inResult) _link ??= inline.anchor;
      final List<DocxInline>? held = heldInlinesOf(inline);
      if (held != null) {
        _inlines(held);
      } else if (inline is DocxRun) {
        inline.content.forEach(_content);
      } else if (_inResult) {
        _text.write(inline.text);
      }
    }
  }

  void _content(DocxRunContent content) {
    switch (content) {
      case DocxFieldMark(type: DocxFieldMarkType.begin):
        _started = _started || identical(content, _field.begin);
        if (!_started) return;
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
        if (_open.isEmpty) _started = false;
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
