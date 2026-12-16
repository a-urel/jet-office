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
  final _HeadingFinder finder = _HeadingFinder(
    toc,
    styles,
    contentsFieldsIn(source.blocks, source.maxDepth),
  );
  for (final DocxBlock top in source.blocks) {
    visitBlocks(top, (DocxBlock block) {
      if (block is DocxParagraph) finder.paragraph(block);
    });
  }
  return finder.found;
}

/// Reads the paragraphs of a body in order and keeps the headings.
final class _HeadingFinder {
  _HeadingFinder(this._toc, this._styles, List<ContentsField> fields) {
    for (final ContentsField field in fields) {
      _ends[field.begin] = field.end;
      _edges
        ..add(field.blocks.first)
        ..add(field.blocks.last);
    }
  }

  final TocInstruction _toc;
  final DocxStyles _styles;

  /// The `end` mark of each contents table, by its `begin`.
  final Map<DocxFieldMark, DocxFieldMark> _ends =
      Map<DocxFieldMark, DocxFieldMark>.identity();

  /// The paragraphs a contents table begins or ends in.
  final Set<DocxBlock> _edges = Set<DocxBlock>.identity();

  /// The `end` of the contents table the walk is in, or `null` outside one.
  DocxFieldMark? _until;

  final List<ContentsHeading> found = <ContentsHeading>[];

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
    final int? level = contentsLevelOf(
      _toc,
      _styles,
      paragraph.style,
      paragraph.properties.outlineLevel,
    );
    // An edge is read whatever its style is: it moves the walk in or out.
    if (level == null && !edge) return;
    _text.clear();
    _bookmarks.clear();
    final (int, int) place = _read(paragraph.inlines);
    final String text = _onOneLine(_text.toString());
    if (level == null || text.isEmpty) return;
    found.add(
      ContentsHeading._(
        paragraph,
        level,
        text,
        List<DocxBookmarkStart>.of(_bookmarks),
        place.$1,
        place.$2,
        isNumbered: _isNumbered(paragraph),
      ),
    );
  }

  bool _isNumbered(DocxParagraph paragraph) {
    final DocxNumberingRef? list =
        paragraph.properties.numbering ??
        numberingOfStyle(_styles, paragraph.style);
    return list != null && list.numId != 0;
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
        onStart: (String name) => _taken.add(name.toLowerCase()),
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
    kept: (OpaqueXml xml) =>
        _visitKept(readerOfCaptured(xml, maxDepth), onStart: names.add),
  );
  return names;
}

/// Calls [typed] with every bookmark mark of [blocks], and [kept] with every
/// element the model keeps that may hold one.
void _visitBookmarks(
  List<DocxBlock> blocks, {
  required void Function(DocxInline mark) typed,
  required void Function(OpaqueXml xml) kept,
}) {
  void keep(OpaqueXml xml) {
    if (xml.xml.contains('bookmark')) kept(xml);
  }

  visitKeptXml(blocks, keep);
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

  for (final DocxBlock top in blocks) {
    visitBlocks(top, (DocxBlock block) {
      if (block is! DocxParagraph) return;
      for (final DocxInline held in block.inlines) {
        visitInlines(held, inline);
      }
    });
  }
}

/// Calls [onStart] with the name of each bookmark start in the element [r] is
/// on, and [onEnd] with the id of each end.
void _visitKept(
  XmlPullReader r, {
  required void Function(String name) onStart,
  void Function(int id)? onEnd,
}) {
  do {
    if (r.eventType != XmlEventType.startElement || r.namespaceUri != Ns.w) {
      continue;
    }
    if (r.localName == 'bookmarkStart') {
      final String? name = r.getAttribute('name', namespaceUri: Ns.w);
      if (name != null) onStart(name);
    } else if (r.localName == 'bookmarkEnd') {
      final int? id = parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w));
      if (id != null) onEnd?.call(id);
    }
  } while (r.next());
}
