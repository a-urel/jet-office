/// What the entries of a table of contents are made from: the headings its
/// field lists ([contentsHeadingsIn]) and the bookmark each entry links to
/// ([ContentsBookmarks]).
///
/// New in jet_office (decision 0032); quds_office_engine has no table of
/// contents, so this is not ported from Quds.
///
/// Which paragraphs Word lists in the cases its documentation leaves open (a
/// heading in a table cell, one without text, a level that comes from a custom
/// style) is compared with `contents_reference.docx`, a file Word for Mac
/// wrote, in `test/docx/model/table_of_contents_owner_test.dart`.
library;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart' show OpaqueXml;
import '../../xml/xml_pull_reader.dart';
import '../save_ids.dart' show parseOfficeId;
import '../story_reader.dart' show readerOfCaptured;
import '../toc_instruction.dart';
import 'blocks.dart';
import 'formatting.dart' show DocxNumberingRef;
import 'inlines.dart';
import 'run_content.dart';
import 'styles.dart';
import 'table_of_contents.dart';

/// A paragraph a table of contents lists.
///
/// It is found in one walk and not followed: the place of its text
/// ([ContentsBookmarks.nameFor] uses it) holds until the paragraph's inlines
/// change.
final class ContentsHeading {
  ContentsHeading._(
    this.paragraph,
    this.level,
    this.text,
    this._bookmarks,
    this._start,
    this._end, {
    required this.isNumbered,
  });

  /// The paragraph.
  final DocxParagraph paragraph;

  /// The level of its entry, 1 to 9.
  final int level;

  /// What an entry shows of it: its text on one line, each break and tab a
  /// space, without the space around it and without the number a list gives it.
  /// Where a contents table begins or ends in the paragraph, it is the text
  /// outside that table.
  final String text;

  /// Whether a list gives it a number (or a bullet), its own or its style's.
  final bool isNumbered;

  /// The bookmarks that start in the paragraph, outside a contents table.
  final List<DocxBookmarkStart> _bookmarks;

  /// The inlines of the paragraph a new bookmark goes around, `[_start, _end)`.
  final int _start;
  final int _end;

  /// Whether [entry] is right for this heading but for its page number and its
  /// link: the same level and text. The number Word writes before a numbered
  /// heading, up to the entry's first tab, is not compared.
  bool isShownBy(DocxContentsEntry entry) {
    if (entry.level != level) return false;
    final String shown = entry.text;
    if (_onOneLine(shown) == text) return true;
    final int tab = isNumbered ? shown.indexOf('\t') : -1;
    return tab >= 0 && _onOneLine(shown.substring(tab + 1)) == text;
  }

  @override
  String toString() => 'ContentsHeading($level, $text)';
}

final RegExp _breakOrTab = RegExp(r'[\n\t]');

String _onOneLine(String text) => text.replaceAll(_breakOrTab, ' ').trim();

/// The headings a table of contents with the instruction [toc] lists, in
/// reading order: in the body, its table cells and its content controls, but
/// not in a contents table. One that shows no text is left out.
///
/// [styles] are those of [source], which may fail to load.
List<ContentsHeading> contentsHeadingsIn(
  ContentsSource source,
  TocInstruction toc,
  DocxStyles styles,
) {
  final List<ContentsHeading> found = <ContentsHeading>[];
  _readOutside(
    source,
    reads: (DocxParagraph p) => _levelOf(p, toc, styles) != null,
    take: (_Outside read) {
      final DocxParagraph p = read.paragraph;
      final int? level = _levelOf(p, toc, styles);
      if (level == null) return;
      final DocxNumberingRef? list =
          p.properties.numbering ?? numberingOfStyle(styles, p.style);
      found.add(
        ContentsHeading._(
          p,
          level,
          read.text,
          read.bookmarks,
          read.start,
          read.end,
          isNumbered: list != null && list.numId != 0,
        ),
      );
    },
  );
  return found;
}

int? _levelOf(DocxParagraph p, TocInstruction toc, DocxStyles styles) =>
    contentsLevelOf(toc, styles, p.style, p.properties.outlineLevel);

/// A paragraph that shows text outside every contents table, and that text
/// ([ContentsHeading.text]).
typedef ContentsParagraph = ({DocxParagraph paragraph, String text});

/// Every [ContentsParagraph] of [source], in reading order: those a heading
/// can be among. It asks nothing of the styles.
List<ContentsParagraph> contentsParagraphsIn(ContentsSource source) {
  final List<ContentsParagraph> found = <ContentsParagraph>[];
  _readOutside(
    source,
    reads: (_) => true,
    take: (_Outside read) =>
        found.add((paragraph: read.paragraph, text: read.text)),
  );
  return found;
}

/// Those of [paragraphs] a table of contents with the instruction [toc] lists.
List<ContentsParagraph> headingsAmong(
  List<ContentsParagraph> paragraphs,
  TocInstruction toc,
  DocxStyles styles,
) => <ContentsParagraph>[
  for (final ContentsParagraph p in paragraphs)
    if (_levelOf(p.paragraph, toc, styles) != null) p,
];

/// What was read of a paragraph outside the contents tables: the text, the
/// bookmarks that start there and the inlines a new bookmark goes around.
typedef _Outside = ({
  DocxParagraph paragraph,
  String text,
  List<DocxBookmarkStart> bookmarks,
  int start,
  int end,
});

/// Calls [take] with each paragraph of [source] that [reads] says to read and
/// that shows text outside the contents tables, in reading order. One a table
/// begins or ends in is read whatever [reads] says.
void _readOutside(
  ContentsSource source, {
  required bool Function(DocxParagraph paragraph) reads,
  required void Function(_Outside read) take,
}) {
  final _OutsideReader reader = _OutsideReader(
    contentsFieldsIn(source.blocks, source.maxDepth),
    reads,
    take,
  );
  for (final DocxBlock top in source.blocks) {
    visitBlocks(top, (DocxBlock block) {
      if (block is DocxParagraph) reader.paragraph(block);
    });
  }
}

/// The headings of one document for each of its contents tables, read once for
/// all that list the same kinds and levels. It holds until the document
/// changes.
final class ContentsHeadings {
  /// The headings of the document of a source, whose styles are given.
  ContentsHeadings(this._source, this._styles);

  final ContentsSource _source;
  final DocxStyles _styles;

  final Map<(bool, bool, int, int), List<ContentsHeading>> _read =
      <(bool, bool, int, int), List<ContentsHeading>>{};

  /// What [contentsHeadingsIn] gives for [toc]; the same list for every
  /// instruction that asks for the same.
  List<ContentsHeading> of(TocInstruction toc) =>
      _read[(
        toc.headingStyles,
        toc.outlineLevels,
        toc.firstLevel,
        toc.lastLevel,
      )] ??= contentsHeadingsIn(
        _source,
        toc,
        _styles,
      );
}

/// Reads the paragraphs of a body in order, for [_readOutside].
final class _OutsideReader {
  _OutsideReader(List<ContentsField> fields, this._reads, this._take) {
    for (final ContentsField field in fields) {
      _ends[field.begin] = field.end;
      _edges
        ..add(field.blocks.first)
        ..add(field.blocks.last);
    }
  }

  final bool Function(DocxParagraph paragraph) _reads;
  final void Function(_Outside read) _take;

  /// The `end` mark of each contents table, by its `begin`.
  final Map<DocxFieldMark, DocxFieldMark> _ends =
      Map<DocxFieldMark, DocxFieldMark>.identity();

  /// The paragraphs a contents table begins or ends in.
  final Set<DocxBlock> _edges = Set<DocxBlock>.identity();

  /// The `end` of the contents table the walk is in, or `null` outside one.
  DocxFieldMark? _until;

  // What the paragraph being read gave.
  final StringBuffer _text = StringBuffer();
  final List<DocxBookmarkStart> _bookmarks = <DocxBookmarkStart>[];

  /// Whether a mark of a contents table was met in the inline being read, and
  /// whether that inline showed text outside one.
  bool _crossed = false;
  bool _shows = false;

  void paragraph(DocxParagraph paragraph) {
    final bool edge = _edges.contains(paragraph);
    if (!edge && _until != null) return;
    // An edge is always read: it moves the walk in or out.
    if (!edge && !_reads(paragraph)) return;
    _text.clear();
    _bookmarks.clear();
    final (int, int) place = _read(paragraph.inlines);
    final String text = _onOneLine(_text.toString());
    if (text.isEmpty) return;
    _take((
      paragraph: paragraph,
      text: text,
      bookmarks: List<DocxBookmarkStart>.of(_bookmarks),
      start: place.$1,
      end: place.$2,
    ));
  }

  /// Reads [inlines], those of a paragraph, and returns where a new bookmark
  /// goes: around the first inlines in a row that are wholly outside a contents
  /// table, from the first to the last that show text. When the text outside
  /// shares its inline with a mark of the table, it is an empty place beside
  /// that inline.
  (int, int) _read(List<DocxInline> inlines) {
    int? start;
    int end = 0;
    bool closed = false;
    int? beside;
    for (int i = 0; i < inlines.length; i++) {
      final bool outside = _until == null;
      _crossed = _shows = false;
      _inline(inlines[i]);
      if (_crossed) beside ??= outside ? i : i + 1;
      if (_crossed || !outside) {
        closed = start != null;
      } else if (!closed && _shows) {
        start ??= i;
        end = i + 1;
      }
    }
    if (start != null) return (start, end);
    return (beside ?? 0, beside ?? 0);
  }

  void _inline(DocxInline inline) {
    final List<DocxInline>? held = heldInlinesOf(inline);
    if (held != null) {
      held.forEach(_inline);
    } else if (inline is DocxRun) {
      inline.content.forEach(_content);
    } else if (_until == null) {
      if (inline is DocxBookmarkStart) _bookmarks.add(inline);
      _write(inline.text);
    }
  }

  void _write(String text) {
    _shows = _shows || text.trim().isNotEmpty;
    _text.write(text);
  }

  void _content(DocxRunContent content) {
    if (content is DocxFieldMark) {
      if (_until == null) {
        _until = _ends[content];
        _crossed = _crossed || _until != null;
      } else if (identical(content, _until)) {
        _until = null;
        _crossed = true;
      }
    } else if (_until == null) {
      _write(textOfRunContent(content));
    }
  }
}

/// The bookmarks the entries of a document's contents tables link to: one for
/// each heading, whichever tables list it.
///
/// It reads the bookmark names of the document once, when made, so one serves
/// one update; nothing else may add a bookmark meanwhile.
final class ContentsBookmarks {
  /// The bookmarks of the document of a source; [used] are the names the
  /// entries there now link to, which are kept where they can be.
  ContentsBookmarks(this._source, {Set<String> used = const <String>{}})
    : _used = <String>{for (final String name in used) name.toLowerCase()} {
    _readBody();
    for (final String name in _source.bookmarkNames()) {
      _taken.add(name.toLowerCase());
    }
  }

  final ContentsSource _source;
  final Set<String> _used;

  // Word compares the names without case, so they are kept in lower case.

  /// Every name a new bookmark may not take.
  final Set<String> _taken = <String>{};

  /// The first typed start of each name. Word keeps the first bookmark of a
  /// name, so a link to a later one would go there.
  final Map<String, DocxBookmarkStart> _first = <String, DocxBookmarkStart>{};

  /// The ids, and the starts, that have an end.
  final Set<int> _endedIds = <int>{};
  final Set<DocxBookmarkStart> _ended = Set<DocxBookmarkStart>.identity();

  final Map<DocxParagraph, String> _names =
      Map<DocxParagraph, String>.identity();

  int _next = 100000001;

  /// The name of the bookmark of [heading]: one that starts in it and that an
  /// entry links to now, else the last of Word's own (`_Toc…`) there, else a
  /// new one around its text, with the smallest free name from
  /// `_Toc100000001`. Nothing is ever removed, as a reference elsewhere may
  /// use it.
  String nameFor(ContentsHeading heading) =>
      _names[heading.paragraph] ??= _existing(heading) ?? _add(heading);

  /// Whether a link to the bookmark [name] leads to [heading].
  bool leadsTo(ContentsHeading heading, String name) => heading._bookmarks.any(
    (DocxBookmarkStart start) =>
        start.name.toLowerCase() == name.toLowerCase() && _works(start),
  );

  /// Whether Word finds [start] by its name: the first of it, with an end.
  bool _works(DocxBookmarkStart start) =>
      identical(_first[start.name.toLowerCase()], start) &&
      (_ended.contains(start) || _endedIds.contains(start.id));

  String? _existing(ContentsHeading heading) {
    String? own;
    for (final DocxBookmarkStart start in heading._bookmarks.reversed) {
      final String name = start.name.toLowerCase();
      if (!_works(start)) continue;
      if (_used.contains(name)) return start.name;
      if (name.startsWith('_toc')) own ??= start.name;
    }
    return own;
  }

  String _add(ContentsHeading heading) {
    while (!_taken.add('_toc$_next')) {
      _next++;
    }
    final DocxBookmarkStart start = newContentsBookmarkStart('_Toc$_next');
    heading.paragraph
      ..insertInline(heading._end, newBookmarkEnd(start))
      ..insertInline(heading._start, start);
    return start.name;
  }

  void _readBody() {
    _visitBookmarks(
      _source.blocks,
      typed: (DocxInline mark) {
        if (mark is DocxBookmarkStart) {
          final String name = mark.name.toLowerCase();
          _taken.add(name);
          _first.putIfAbsent(name, () => mark);
        } else if (mark is DocxBookmarkEnd) {
          final DocxBookmarkStart? start = mark.start;
          final int? id = mark.id;
          if (start != null) _ended.add(start);
          if (id != null) _endedIds.add(id);
        }
      },
      kept: (OpaqueXml xml) => _visitKept(
        readerOfCaptured(xml, _source.maxDepth),
        onStart: (String name, int? _) => _taken.add(name.toLowerCase()),
        onEnd: _endedIds.add,
      ),
    );
  }
}

/// The names of the bookmarks of [blocks], a story of a document read with the
/// depth limit [maxDepth], those in XML the model keeps among them.
Set<String> bookmarkNamesIn(List<DocxBlock> blocks, int maxDepth) {
  final Set<String> names = <String>{};
  _visitBookmarks(
    blocks,
    typed: (DocxInline mark) {
      if (mark is DocxBookmarkStart) names.add(mark.name);
    },
    kept: (OpaqueXml xml) => _visitKept(
      readerOfCaptured(xml, maxDepth),
      onStart: (String name, int? _) => names.add(name),
    ),
  );
  return names;
}

/// Whether every bookmark mark of [units], blocks, table rows or inlines of a
/// document read with the depth limit [maxDepth], is one Word made for a
/// contents table (`_Toc…`): a start by its name, an end by the start it
/// belongs to, which must be in [units] too.
bool onlyContentsBookmarksIn(Iterable<Object> units, int maxDepth) {
  bool only = true;
  final Set<int> ids = <int>{};
  final Set<DocxBookmarkStart> starts = Set<DocxBookmarkStart>.identity();
  final List<(DocxBookmarkStart?, int?)> ends = <(DocxBookmarkStart?, int?)>[];
  void started(String name, int? id) {
    if (!name.toLowerCase().startsWith('_toc')) only = false;
    if (id != null) ids.add(id);
  }

  void typed(DocxInline mark) {
    if (mark is DocxBookmarkStart) {
      starts.add(mark);
      started(mark.name, mark.id);
    } else if (mark is DocxBookmarkEnd) {
      ends.add((mark.start, mark.id));
    }
  }

  void kept(OpaqueXml xml) => _visitKept(
    readerOfCaptured(xml, maxDepth),
    onStart: started,
    onEnd: (int id) => ends.add((null, id)),
  );

  for (final Object unit in units) {
    switch (unit) {
      case DocxBlock():
        _visitBookmarks(<DocxBlock>[unit], typed: typed, kept: kept);
      case DocxTableRow():
        for (final Object child in rowChildrenOf(unit)) {
          if (child is OpaqueXml) {
            kept(child);
          } else if (child is DocxTableCell) {
            _visitBookmarks(child.blocks, typed: typed, kept: kept);
          }
        }
      case DocxInline():
        _visitInlineBookmarks(<DocxInline>[unit], typed: typed, kept: kept);
      default:
        throw ArgumentError.value(unit, 'units', 'holds no bookmarks');
    }
  }
  return only &&
      ends.every(
        ((DocxBookmarkStart?, int?) end) =>
            starts.contains(end.$1) || ids.contains(end.$2),
      );
}

/// Calls [typed] with every bookmark mark of [blocks], and [kept] with every
/// element the model keeps that may hold one.
void _visitBookmarks(
  List<DocxBlock> blocks, {
  required void Function(DocxInline mark) typed,
  required void Function(OpaqueXml xml) kept,
}) {
  visitKeptXml(blocks, (OpaqueXml xml) {
    if (xml.xml.contains('bookmark')) kept(xml);
  });
  for (final DocxBlock top in blocks) {
    visitBlocks(top, (DocxBlock block) {
      if (block is! DocxParagraph) return;
      _visitInlineBookmarks(block.inlines, typed: typed, kept: kept);
    });
  }
}

/// [_visitBookmarks] for [inlines].
void _visitInlineBookmarks(
  List<DocxInline> inlines, {
  required void Function(DocxInline mark) typed,
  required void Function(OpaqueXml xml) kept,
}) {
  void keep(OpaqueXml xml) {
    if (xml.xml.contains('bookmark')) kept(xml);
  }

  void inline(DocxInline inline) {
    switch (inline) {
      case DocxBookmarkStart() || DocxBookmarkEnd():
        typed(inline);
      case DocxOpaqueInline():
        keep(opaqueInlineXml(inline));
      case DocxRun():
        for (final DocxRunContent content in inline.content) {
          if (content is DocxOpaqueRunContent) {
            keep(opaqueRunContentXml(content));
          }
        }
      case DocxField() || DocxHyperlink() || DocxInlineContentControl():
        break;
    }
  }

  for (final DocxInline held in inlines) {
    visitInlines(held, inline);
  }
}

/// Calls [onStart] with the name (empty when it has none) and the id of each
/// bookmark start in the element [r] is on, and [onEnd] with the id of each
/// end.
void _visitKept(
  XmlPullReader r, {
  required void Function(String name, int? id) onStart,
  void Function(int id)? onEnd,
}) {
  do {
    if (r.eventType != XmlEventType.startElement || r.namespaceUri != Ns.w) {
      continue;
    }
    if (r.localName == 'bookmarkStart') {
      onStart(
        r.getAttribute('name', namespaceUri: Ns.w) ?? '',
        parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w)),
      );
    } else if (r.localName == 'bookmarkEnd') {
      final int? id = parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w));
      if (id != null) onEnd?.call(id);
    }
  } while (r.next());
}
