/// Makes the entries of a table of contents anew ([updateContents]): the write
/// side of `table_of_contents.dart`.
///
/// New in jet_office (decisions 0032 and 0033); quds_office_engine has no table
/// of contents, so this is not ported from Quds.
///
/// The field keeps its `begin` and `end` marks, as the view of a table is found
/// by its `begin`, and its instruction. Each entry is a new paragraph. The old
/// paragraphs go, except where one holds more than the table:
///
/// * text before the `begin` keeps its paragraph, and the first entry follows
///   it;
/// * the paragraph of the `end` stays when it holds no entry, as Word writes
///   it, text after the `end`, or a section break; otherwise (LibreOffice and
///   Google Docs end the field in the last entry) the last entry takes the
///   `end`.
///
/// What else stands beside the marks (bookmarks, empty runs) moves with them,
/// and so does a bookmark mark of the result whose other half is outside it.
library;

import '../../opc/ooxml.dart' show Ns;
import '../../xml/xml_pull_reader.dart';
import '../builtin_styles.dart' show DocxBuiltInStyle;
import '../save_ids.dart' show parseOfficeId;
import '../story_reader.dart' show readerOfCaptured;
import '../toc_instruction.dart';
import 'blocks.dart';
import 'container_blocks.dart';
import 'formatting.dart';
import 'inlines.dart';
import 'run_content.dart';
import 'section_formatting.dart' show DocxColumns;
import 'sections.dart';
import 'styles.dart';
import 'table_formatting.dart';
import 'table_of_contents.dart';
import 'table_of_contents_edits.dart';

/// How far before the edge of the text Word sets the tab of the page numbers,
/// in points.
const double _tabInsetPt = 0.5;

/// The space on each side of a cell whose table says none, in points.
const double _cellMarginPt = 5.4;

/// A paragraph that holds a whole field of [instruction] without a result, and
/// the field's `begin` mark.
(DocxParagraph, DocxFieldMark) newContentsParagraph(String instruction) {
  final DocxFieldMark begin = newFieldMark(DocxFieldMarkType.begin);
  final DocxParagraph paragraph = DocxParagraph();
  for (final DocxRunContent content in <DocxRunContent>[
    begin,
    newFieldInstruction(instruction),
    newFieldMark(DocxFieldMarkType.separate),
    newFieldMark(DocxFieldMarkType.end),
  ]) {
    paragraph.insertInline(
      paragraph.inlines.length,
      copyRunWithContent(DocxRun(''), <DocxRunContent>[content]),
    );
  }
  return (paragraph, begin);
}

/// Whether the paragraphs of [field], of a document read with the depth limit
/// [maxDepth], are such that its entries can be replaced.
bool canRebuildContents(
  ContentsField field,
  int maxDepth,
  ContentsPieces pieces,
) => _Layout.of(field, maxDepth, pieces) != null;

/// What each paragraph a field begins or ends in shows, read once for all the
/// fields in it. It holds until something in the document changes.
final class ContentsPieces {
  final Map<DocxParagraph, List<_Piece>> _read =
      Map<DocxParagraph, List<_Piece>>.identity();

  List<_Piece> _of(DocxParagraph paragraph) =>
      _read[paragraph] ??= _piecesOf(paragraph);
}

/// Makes the entries of [field], a table of the document of [source] that shows
/// [entries] now, anew from the headings, as one change. Returns whether that
/// changed anything: entries that are right already stay as they are.
///
/// [canRebuildContents] must be true of the field.
bool updateContents(
  ContentsSource source,
  ContentsField field,
  List<DocxContentsEntry> entries,
) {
  final TocInstruction toc = parseTocInstruction(field.instruction)!;
  final List<ContentsHeading> headings = contentsHeadingsIn(
    source,
    toc,
    source.styles(),
  );
  final ContentsBookmarks bookmarks = ContentsBookmarks(
    source,
    used: <String>{for (final DocxContentsEntry e in entries) ?e.anchor},
  );
  if (areRightEntries(entries, headings, bookmarks, links: toc.links)) {
    return false;
  }
  writeContents(source, <ContentsJob>[
    (field: field, headings: headings),
  ], bookmarks);
  return true;
}

/// A table whose entries are to be made anew: its field, and the headings it
/// lists.
typedef ContentsJob = ({ContentsField field, List<ContentsHeading> headings});

/// Makes the entries of the tables of [jobs] anew, as one change, each entry
/// with a link to its heading's bookmark in [bookmarks], which was read since
/// the last edit, as the fields and the headings were.
///
/// [canRebuildContents] must be true of each field, and no two may share a
/// paragraph.
void writeContents(
  ContentsSource source,
  List<ContentsJob> jobs,
  ContentsBookmarks bookmarks,
) {
  final DocxStyles styles = source.styles();
  final _SectionBreaks breaks = _SectionBreaks(source);
  final _Places places = _Places();
  source.transaction(() {
    // The bookmarks of all first, as a new one may go in a paragraph a table
    // shares with a heading, and writing the table moves what is there.
    final Map<List<ContentsHeading>, List<String>> names =
        Map<List<ContentsHeading>, List<String>>.identity();
    for (final ContentsJob job in jobs) {
      names[job.headings] ??= <String>[
        for (final ContentsHeading heading in job.headings)
          bookmarks.nameFor(heading),
      ];
    }
    for (final (:ContentsField field, :List<ContentsHeading> headings)
        in jobs) {
      final List<String> anchors = names[headings]!;
      final _EntryBuilder builder = _EntryBuilder(
        breaks,
        field,
        parseTocInstruction(field.instruction)!,
        styles,
      );
      _rebuild(
        field,
        _Layout.of(field, source.maxDepth, ContentsPieces())!,
        <(DocxParagraph, List<DocxInline>)>[
          for (int i = 0; i < headings.length; i++)
            builder.entry(headings[i], anchors[i]),
        ],
        places,
      );
    }
  });
}

/// Whether [entries] show [headings], each with a link that leads there when
/// [links] asks for one.
bool areRightEntries(
  List<DocxContentsEntry> entries,
  List<ContentsHeading> headings,
  ContentsBookmarks bookmarks, {
  required bool links,
}) {
  if (entries.length != headings.length) return false;
  for (int i = 0; i < entries.length; i++) {
    final String? anchor = entries[i].anchor;
    if (!headings[i].isShownBy(entries[i])) return false;
    if (anchor == null ? links : !bookmarks.leadsTo(headings[i], anchor)) {
      return false;
    }
  }
  return true;
}

/// Makes the paragraphs of new entries.
final class _EntryBuilder {
  _EntryBuilder(
    _SectionBreaks breaks,
    ContentsField field,
    this._toc,
    this._styles,
  ) : _tab = _tabPositionOf(breaks, field.blocks.first) {
    for (final DocxBlock top in field.blocks) {
      visitBlocks(top, (DocxBlock block) {
        if (block is! DocxParagraph) return;
        final int? level = contentsEntryLevel(_styles, block.style);
        if (level != null) _like.putIfAbsent(level, () => block);
      });
    }
  }

  final TocInstruction _toc;
  final DocxStyles _styles;

  /// Where the page numbers end, in points, or `null` when nothing says.
  final double? _tab;

  /// The first old entry of each level.
  final Map<int, DocxParagraph> _like = <int, DocxParagraph>{};

  /// The paragraph of the entry of [heading], still empty, and what goes in it;
  /// [bookmark] is around the heading.
  (DocxParagraph, List<DocxInline>) entry(
    ContentsHeading heading,
    String bookmark,
  ) {
    final DocxParagraph? like = _like[heading.level];
    final DocxParagraph paragraph = like == null
        ? (DocxParagraph()
            ..style = _styles.ensure(
              DocxBuiltInStyle.values.byName('toc${heading.level}'),
            ))
        : newParagraphLike(like);
    final double? tab =
        _tab ?? _rightTabOf(like) ?? _rightTabOf(_like.values.firstOrNull);
    if (tab != null) {
      paragraph.properties.tabs = <DocxTabStop>[
        DocxTabStop(
          tab,
          alignment: DocxTabAlignment.right,
          leader: DocxTabLeader.dot,
        ),
      ];
    }
    final List<DocxInline> shown = <DocxInline>[
      DocxRun(heading.text),
      DocxRun('\t'),
      DocxField(' PAGEREF $bookmark \\h '),
    ];
    return (
      paragraph,
      _toc.links ? <DocxInline>[newContentsLink(shown, bookmark)] : shown,
    );
  }

  static double? _rightTabOf(DocxParagraph? paragraph) => paragraph
      ?.properties
      .tabs
      ?.where((DocxTabStop t) => t.alignment == DocxTabAlignment.right)
      .lastOrNull
      ?.positionPt;
}

/// The sections the blocks of the body stood in when this was made, read once
/// for all tables, of which there may be thousands.
final class _SectionBreaks {
  _SectionBreaks(this._source) {
    DocxParagraph? end;
    for (final DocxBlock block in _source.blocks.reversed) {
      if (block is DocxParagraph && paragraphHasBreak(block)) end = block;
      if (end != null) _ends[block] = end;
    }
  }

  final ContentsSource _source;

  /// The paragraph that ends the section of each block; those of the last
  /// section have none.
  final Map<DocxBlock, DocxParagraph> _ends =
      Map<DocxBlock, DocxParagraph>.identity();

  DocxSection sectionOf(DocxBlock block) =>
      _ends[block]?.section ?? _source.finalSection();
}

/// Finds blocks in their containers. It looks from the place of the last one
/// found, outwards, as tables are written in order and a search from the start
/// each time would take time with the square of their number.
final class _Places {
  final Map<Object, int> _last = Map<Object, int>.identity();

  /// The index of [block] in [container], which holds it.
  int indexOf(Object container, DocxBlock block) {
    final List<DocxBlock> blocks = containerBlocks(container);
    final int from = _last[container] ?? 0;
    for (int d = 0; ; d++) {
      for (final int i in <int>[from + d, if (d > 0) from - d]) {
        if (i >= 0 && i < blocks.length && identical(blocks[i], block)) {
          return _last[container] = i;
        }
      }
      if (from + d >= blocks.length && from - d < 0) {
        throw StateError('the block is not in its container');
      }
    }
  }
}

/// Where the tab of the page numbers goes in a table that begins in [block], in
/// points: just inside the edge of the text, which is that of the cell, of the
/// column (the first, when they differ) or of the page. `null` when the file
/// does not say how wide that is.
double? _tabPositionOf(_SectionBreaks breaks, DocxBlock block) {
  DocxBlock top = block;
  double? width;
  for (
    Object? at = parentOf(block);
    at is DocxBlockContentControl || at is DocxTableCell;
    at = parentOf(top)
  ) {
    if (at is DocxTableCell) {
      width = _textWidthOfCell(at);
      return width == null || width <= _tabInsetPt ? null : width - _tabInsetPt;
    }
    top = at! as DocxBlock;
  }
  width = _columnWidthOf(breaks.sectionOf(top));
  return width == null || width <= _tabInsetPt ? null : width - _tabInsetPt;
}

double? _columnWidthOf(DocxSection section) {
  final double? text = section.textWidthPt;
  final DocxColumns? columns = section.columns;
  if (text == null || columns == null) return text;
  final double? first = columns.widths?.firstOrNull?.widthPt;
  if (first != null) return first;
  final int count = columns.count;
  return count < 2 ? text : (text - columns.spacingPt * (count - 1)) / count;
}

double? _textWidthOfCell(DocxTableCell cell) {
  final double? width = cell.properties.width?.widthPt;
  if (width == null) return null;
  final DocxTableRow? row = parentOf(cell) as DocxTableRow?;
  final DocxTable? table = row == null ? null : parentOf(row) as DocxTable?;
  final DocxTableMargins? margins = table?.properties.cellMargins;
  return width -
      (margins?.leftPt ?? _cellMarginPt) -
      (margins?.rightPt ?? _cellMarginPt);
}

/// One thing a paragraph shows, in order: a content of a run, the paragraph's
/// or a field's, or an inline that is neither. Its `at` is the index of the
/// paragraph's inline it is in.
typedef _Piece = ({
  int at,
  DocxRun? run,
  DocxRunContent? content,
  DocxInline? other,
});

List<_Piece> _piecesOf(DocxParagraph paragraph) {
  final List<_Piece> pieces = <_Piece>[];
  final List<DocxInline> inlines = paragraph.inlines;
  for (int i = 0; i < inlines.length; i++) {
    final DocxInline inline = inlines[i];
    for (final DocxInline part
        in inline is DocxField
            ? heldInlinesOf(inline)!
            : <DocxInline>[inline]) {
      if (part is DocxRun) {
        for (final DocxRunContent content in part.content) {
          pieces.add((at: i, run: part, content: content, other: null));
        }
      } else {
        pieces.add((at: i, run: null, content: null, other: part));
      }
    }
  }
  return pieces;
}

bool _showText(Iterable<_Piece> pieces) => pieces.any((_Piece p) {
  final DocxRunContent? content = p.content;
  final String text = content == null
      ? p.other!.text
      : textOfRunContent(content);
  return text.trim().isNotEmpty;
});

/// The contents of [pieces] in copies of the runs they are in.
List<DocxRun> _runsOf(Iterable<_Piece> pieces) {
  final List<DocxRun> sources = <DocxRun>[];
  final List<List<DocxRunContent>> contents = <List<DocxRunContent>>[];
  for (final _Piece piece in pieces) {
    final DocxRun? run = piece.run;
    if (run == null) continue;
    if (sources.isEmpty || !identical(sources.last, run)) {
      sources.add(run);
      contents.add(<DocxRunContent>[]);
    }
    contents.last.add(piece.content!);
  }
  return <DocxRun>[
    for (int i = 0; i < sources.length; i++)
      copyRunWithContent(sources[i], contents[i]),
  ];
}

/// Where the parts of a field stand in its first and last paragraph. It holds
/// until an inline of the field's paragraphs changes.
final class _Layout {
  _Layout._(
    this.first,
    this.last,
    this._firstPieces,
    this._lastPieces,
    this._begin,
    this._separate,
    this._end,
    this.halves,
    this.keptBlocks,
  );

  /// The layout of [field], or `null` when its entries cannot be replaced.
  static _Layout? of(ContentsField field, int maxDepth, ContentsPieces pieces) {
    final DocxParagraph first = field.blocks.first as DocxParagraph;
    final DocxParagraph last = field.blocks.last as DocxParagraph;
    final List<_Piece> firstPieces = pieces._of(first);
    final List<_Piece> lastPieces = pieces._of(last);
    final int begin = firstPieces.indexWhere(
      (_Piece p) => identical(p.content, field.begin),
    );
    final int end = lastPieces.indexWhere(
      (_Piece p) => identical(p.content, field.end),
    );
    if (begin < 0 || end < 0) return null;
    // The instruction ends at the `separate`, or at the `end` of a field that
    // has no result.
    final int separate = firstPieces.indexWhere((_Piece p) {
      final DocxRunContent? content = p.content;
      return content is DocxFieldMark &&
          (content.type == DocxFieldMarkType.separate ||
              identical(content, field.end));
    }, begin + 1);
    if (separate < 0) return null;
    final _Halves? halves = _Halves.of(
      field,
      firstPieces,
      lastPieces,
      begin,
      end,
      maxDepth,
    );
    if (halves == null) return null;
    final _Layout layout = _Layout._(
      first,
      last,
      firstPieces,
      lastPieces,
      begin,
      separate,
      end,
      halves.inlines,
      halves.blocks,
    );
    if (layout.isOne && layout.keepsFirst && _showText(layout._after)) {
      return null;
    }
    // A section may end where the table does, and nowhere in it.
    bool breaks = layout.isOne && layout.keepsFirst && paragraphHasBreak(last);
    for (final DocxBlock top in field.blocks) {
      if (identical(top, last)) continue;
      visitBlocks(top, (DocxBlock block) {
        breaks = breaks || (block is DocxParagraph && paragraphHasBreak(block));
      });
    }
    return breaks ? null : layout;
  }

  /// The paragraphs of the `begin` and of the `end`, which may be one.
  final DocxParagraph first;
  final DocxParagraph last;

  final List<_Piece> _firstPieces;
  final List<_Piece> _lastPieces;
  final int _begin;
  final int _separate;
  final int _end;

  /// The bookmark marks of the result whose other half is outside it.
  final List<(DocxParagraph, DocxInline)> halves;

  /// The same, of those that are blocks, in order. A start goes before the new
  /// entries and an end after the table, so neither passes its other half.
  final List<DocxOpaqueBlock> keptBlocks;

  bool get isOne => identical(first, last);

  Iterable<_Piece> get _before => _firstPieces.take(_begin);

  Iterable<_Piece> get _after => _lastPieces.skip(_end + 1);

  /// Whether [first] stays, for the text before the field.
  late final bool keepsFirst = _showText(_before);

  /// Whether [last] stays, for the `end`, when the table gets entries.
  late final bool keepsLast =
      !(isOne && keepsFirst) &&
      (paragraphHasBreak(last) ||
          _showText(_after) ||
          !_showText(_lastPieces.take(_end).skip(isOne ? _separate + 1 : 0)));

  /// The indexes of the inlines the marks are in.
  int get beginAt => _firstPieces[_begin].at;
  int get endAt => _lastPieces[_end].at;

  /// Copies of what shares an inline with a mark, outside the field.
  List<DocxRun> runsBefore() =>
      _runsOf(_before.where((_Piece p) => p.at == beginAt));

  List<DocxRun> runsAfter() =>
      _runsOf(_after.where((_Piece p) => p.at == endAt));

  /// New runs of the `begin`, the instruction and the `separate`, which a field
  /// without a result lacks.
  List<DocxRun> instructionRuns() {
    final DocxFieldMark stop =
        _firstPieces[_separate].content! as DocxFieldMark;
    return <DocxRun>[
      ..._runsOf(
        _firstPieces
            .take(_separate + (stop.type == DocxFieldMarkType.separate ? 1 : 0))
            .skip(_begin),
      ),
      if (stop.type != DocxFieldMarkType.separate)
        copyRunWithContent(_firstPieces[_begin].run!, <DocxRunContent>[
          newFieldMark(DocxFieldMarkType.separate),
        ]),
    ];
  }

  List<DocxRun> endRuns() => _runsOf(<_Piece>[_lastPieces[_end]]);
}

/// The bookmark marks in a field whose other half is outside it.
final class _Halves {
  _Halves._(this.inlines, this.blocks);

  /// The marks of [field], whose `begin` is at [begin] of [firstPieces] and
  /// whose `end` is at [end] of [lastPieces]; `null` when one is where it
  /// cannot be taken from: in a hyperlink, a content control or a cell.
  static _Halves? of(
    ContentsField field,
    List<_Piece> firstPieces,
    List<_Piece> lastPieces,
    int begin,
    int end,
    int maxDepth,
  ) {
    final List<_Mark> marks = <_Mark>[];
    void inline(DocxInline mark, DocxParagraph? home) {
      switch (mark) {
        case DocxBookmarkStart():
          marks.add((item: mark, home: home, id: mark.id, start: mark));
        case DocxBookmarkEnd():
          marks.add((item: mark, home: home, id: mark.id, start: mark.start));
        default:
          break;
      }
    }

    void pieces(DocxParagraph paragraph, Iterable<_Piece> some) {
      for (final _Piece piece in some) {
        final DocxInline? other = piece.other;
        if (other == null) continue;
        final bool own = identical(paragraph.inlines[piece.at], other);
        visitInlines(
          other,
          (DocxInline i) =>
              inline(i, own && identical(i, other) ? paragraph : null),
        );
      }
    }

    for (int i = 0; i < field.blocks.length; i++) {
      final DocxBlock block = field.blocks[i];
      final bool isFirst = i == 0;
      final bool isLast = i == field.blocks.length - 1;
      if (block is DocxParagraph) {
        final List<_Piece> all = isFirst
            ? firstPieces
            : isLast
            ? lastPieces
            : _piecesOf(block);
        pieces(
          block,
          all.take(isLast ? end : all.length).skip(isFirst ? begin : 0),
        );
      } else if (block is DocxOpaqueBlock) {
        if (block.namespaceUri != Ns.w ||
            !const <String>{
              'bookmarkStart',
              'bookmarkEnd',
            }.contains(block.localName)) {
          continue;
        }
        final XmlPullReader r = readerOfCaptured(
          opaqueBlockXml(block),
          maxDepth,
        );
        marks.add((
          item: block,
          home: null,
          id: parseOfficeId(r.getAttribute('id', namespaceUri: Ns.w)),
          start: block.localName == 'bookmarkStart' ? block : null,
        ));
      } else {
        visitBlocks(block, (DocxBlock inner) {
          if (inner is DocxParagraph) {
            for (final DocxInline held in inner.inlines) {
              visitInlines(held, (DocxInline i) => inline(i, null));
            }
          }
        });
      }
    }

    final List<(DocxParagraph, DocxInline)> inlines =
        <(DocxParagraph, DocxInline)>[];
    final List<DocxOpaqueBlock> blocks = <DocxOpaqueBlock>[];
    final Map<Object, int> byStart = Map<Object, int>.identity();
    final Map<int, int> starts = <int, int>{};
    final Map<int, int> ends = <int, int>{};
    for (final _Mark mark in marks) {
      final Object? start = mark.start;
      final int? id = mark.id;
      if (start != null) byStart[start] = (byStart[start] ?? 0) + 1;
      if (id != null) {
        final Map<int, int> side = identical(start, mark.item) ? starts : ends;
        side[id] = (side[id] ?? 0) + 1;
      }
    }
    for (final _Mark mark in marks) {
      final Object? start = mark.start;
      final int? id = mark.id;
      final bool paired =
          (start != null && byStart[start]! > 1) ||
          (id != null && starts.containsKey(id) && ends.containsKey(id));
      if (paired) continue;
      final Object item = mark.item;
      final DocxParagraph? home = mark.home;
      if (item is DocxOpaqueBlock) {
        blocks.add(item);
      } else if (home == null) {
        return null;
      } else {
        inlines.add((home, item as DocxInline));
      }
    }
    return _Halves._(inlines, blocks);
  }

  final List<(DocxParagraph, DocxInline)> inlines;
  final List<DocxOpaqueBlock> blocks;
}

/// A bookmark mark: an inline or a block, the paragraph it stands in when that
/// holds it itself, its id, and the start it belongs to when known, itself for
/// a start.
typedef _Mark = ({Object item, DocxParagraph? home, int? id, Object? start});

/// Puts [entries], each a paragraph and what goes in it, in place of the result
/// of [field].
void _rebuild(
  ContentsField field,
  _Layout at,
  List<(DocxParagraph, List<DocxInline>)> entries,
  _Places places,
) {
  final DocxParagraph first = at.first;
  final DocxParagraph last = at.last;
  final bool keepsFirst = at.keepsFirst;
  // An empty table needs a paragraph too: that of the text before it, when the
  // whole field is there, else that of its end.
  final bool keepsLast =
      at.keepsLast || (entries.isEmpty && !(at.isOne && keepsFirst));
  final int beginAt = at.beginAt;
  final int endAt = at.endAt;
  final List<DocxInline> runsBefore = at.runsBefore();
  final List<DocxInline> start = <DocxInline>[...at.instructionRuns()];
  final List<DocxInline> end = <DocxInline>[...at.endRuns(), ...at.runsAfter()];

  // A mark is only in a list of its own once it is out of its paragraph, so the
  // halves go first, and the indexes follow.
  int taken = 0;
  for (final (DocxParagraph home, DocxInline mark) in at.halves) {
    home.removeInlineAt(
      home.inlines.indexWhere((DocxInline i) => identical(i, mark)),
    );
    if (identical(home, last)) taken++;
    if (mark is DocxBookmarkStart) {
      start.add(mark);
    } else {
      end.insert(0, mark);
    }
  }
  final int lastEnd = endAt - taken;

  List<DocxInline> cut(DocxParagraph paragraph, int from, int to) {
    final List<DocxInline> out = paragraph.inlines.sublist(from, to);
    for (int i = to - 1; i >= from; i--) {
      paragraph.removeInlineAt(i);
    }
    return out;
  }

  if (!keepsLast) {
    end.addAll(cut(last, lastEnd + 1, last.inlines.length));
  }
  if (at.isOne) {
    cut(last, beginAt, lastEnd + 1);
  } else {
    cut(last, 0, lastEnd + 1);
    if (keepsFirst) cut(first, beginAt, first.inlines.length);
  }
  if (keepsFirst) {
    _insertAll(first, first.inlines.length, runsBefore);
  } else {
    start.insertAll(0, <DocxInline>[...cut(first, 0, beginAt), ...runsBefore]);
  }

  final Object container = parentOf(first)!;
  int index = places.indexOf(container, first);
  if (keepsFirst) index++;
  // In the document first, so that an undo takes the inlines out again.
  insertContainerBlocks(container, index, <DocxBlock>[
    for (final (DocxParagraph paragraph, _) in entries) paragraph,
  ]);
  for (final (DocxParagraph paragraph, List<DocxInline> inlines) in entries) {
    _insertAll(paragraph, 0, inlines);
  }
  if (entries.isNotEmpty) {
    _insertAll(entries.first.$1, 0, start);
  } else if (keepsFirst) {
    _insertAll(first, first.inlines.length, start);
  } else {
    end.insertAll(0, start);
  }
  if (keepsLast) {
    _insertAll(last, 0, end);
  } else {
    final DocxParagraph host = entries.isEmpty ? first : entries.last.$1;
    _insertAll(host, host.inlines.length, end);
  }

  for (final DocxBlock block in field.blocks.reversed) {
    if ((keepsFirst && identical(block, first)) ||
        (keepsLast && identical(block, last))) {
      continue;
    }
    removeContainerBlockAt(container, places.indexOf(container, block));
  }
  if (at.keptBlocks.isEmpty) return;
  // Out of the document now: the starts go where the entries begin, the ends
  // after the last paragraph of the table.
  final DocxBlock tail = keepsLast
      ? last
      : entries.isEmpty
      ? first
      : entries.last.$1;
  int after = places.indexOf(container, tail) + 1;
  for (final DocxOpaqueBlock mark in at.keptBlocks) {
    if (mark.localName == 'bookmarkStart') {
      insertContainerBlock(container, index++, mark);
      after++;
    } else {
      insertContainerBlock(container, after++, mark);
    }
  }
}

void _insertAll(DocxParagraph paragraph, int index, List<DocxInline> inlines) {
  for (int i = 0; i < inlines.length; i++) {
    paragraph.insertInline(index + i, inlines[i]);
  }
}
