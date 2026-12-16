/// The searchable text of a paragraph, mapped back to its runs.
///
/// New in jet_office (decision 0024, spec sections 5.1 and 5.2, Ruling 6);
/// quds_office_engine has no template fill, so this is not ported from Quds.
/// Word splits one tag over several runs, so the template fill scans the
/// paragraph's text as a whole and needs every character's run to edit it.
/// The text is divided into segments; a tag may not cross from one segment to
/// another, because the two sides are not one stretch of editable text (a
/// hyperlink's edge, a tab, a field result, a tracked insertion).
library;

import '../../opc/ooxml.dart' show Ns;
import '../model/blocks.dart';
import '../model/inlines.dart';
import '../model/run_content.dart';

/// The character standing for a position that holds no text of its own: a tab,
/// a break, a picture, a field mark or opaque run content. No tag body may
/// hold it, so a tag that meets it is malformed.
const String nonText = '\u{FFFC}';

/// What a stretch of the paragraph's text is.
enum Region {
  /// Text of a run that is the paragraph's own, or a typed hyperlink's or
  /// content control's: a tag in it can be filled in place.
  fillable,

  /// The cached result of a field (instruction text never counts).
  fieldResult,

  /// Text inside a tracked insertion or a move (`w:ins`, `w:moveTo`).
  revision,

  /// Text inside a content control (`w:sdt`) the model does not type.
  contentControl,

  /// Visible text inside any other inline the model keeps opaque.
  opaque,
}

/// One position of a [ParagraphText]: a character of a `DocxText`, or
/// [nonText].
final class TextPosition {
  /// Creates a position.
  const TextPosition({
    required this.run,
    required this.contentIndex,
    required this.offset,
    required this.segment,
    required this.region,
    this.control,
    this.fields = const <DocxFieldMark>[],
  });

  /// The run holding the character, only for a [Region.fillable] position
  /// that comes from a `DocxText`; `null` for every other position.
  final DocxRun? run;

  /// The index of the `DocxText` in the run's content, only for a
  /// [Region.fillable] position that comes from a `DocxText`; -1 otherwise.
  final int contentIndex;

  /// The index of the character in that `DocxText`'s text, only for a
  /// [Region.fillable] position that comes from a `DocxText`; -1 otherwise.
  final int offset;

  /// The number of the segment the position is in. Two positions can be one
  /// tag's only when their segments are equal.
  final int segment;

  /// What the position's text is.
  final Region region;

  /// The innermost typed content control among the inlines around the
  /// position, or `null` for none.
  final DocxInlineContentControl? control;

  /// The `begin` marks of the fields around the position, the outermost first:
  /// those still open among the story's runs, and the typed ones it is in.
  final List<DocxFieldMark> fields;
}

/// The text of a paragraph a tag scan reads, and where each character is.
final class ParagraphText {
  ParagraphText._(
    this.text,
    this.positions,
    this._standIns,
    this._commentReferences,
  );

  /// The scanned text: every visible character of the paragraph's inlines in
  /// order, [nonText] for a position without text of its own.
  final String text;

  /// One entry for each UTF-16 unit of [text], so
  /// `positions.length == text.length`.
  final List<TextPosition> positions;

  /// What each [nonText] position stands for when shown, by its index: a
  /// space for a tab, a break or a carriage return; nothing for anything
  /// else.
  final Map<int, String> _standIns;

  /// The [nonText] positions that stand for a `w:commentReference`.
  final Set<int> _commentReferences;

  /// Whether the position [index] is a [nonText] standing for a
  /// `w:commentReference`, a mark with no text that a section tag's
  /// paragraph may hold and still count as alone (T2, Ruling 8). Footnote
  /// and endnote references are not: they show a number.
  bool isCommentReference(int index) => _commentReferences.contains(index);

  /// The span `[start, end)` of [text] as written, for a warning's detail or
  /// a listed tag: each [nonText] position shown as what it stands for (a
  /// tab, a break or a carriage return as a space, which a warning's detail
  /// keeps where it would replace a control character) or dropped, so the
  /// result never holds U+FFFC.
  ///
  /// Throws [RangeError] when the span is not inside [text].
  String shownText(int start, int end) {
    RangeError.checkValidRange(start, end, text.length, 'start', 'end');
    final StringBuffer out = StringBuffer();
    for (int i = start; i < end; i++) {
      final String char = text[i];
      if (char != nonText) {
        out.write(char);
      } else {
        out.write(_standIns[i] ?? '');
      }
    }
    return out.toString();
  }

  /// What stops the span `[start, end)` of [text] from being filled in place.
  ///
  /// When every position of the span is in one segment, that segment's region
  /// and `crossesBoundary: false`. Otherwise `crossesBoundary: true` and the
  /// first region other than [Region.fillable] met in the span, or
  /// [Region.fillable] when there is none. A span is fillable exactly when
  /// `region == Region.fillable && !crossesBoundary`.
  ///
  /// An empty span is fillable. Throws [RangeError] when the span is not
  /// inside [text].
  ({Region region, bool crossesBoundary}) spanOf(int start, int end) {
    RangeError.checkValidRange(start, end, text.length, 'start', 'end');
    if (start == end) return (region: Region.fillable, crossesBoundary: false);
    final int segment = positions[start].segment;
    Region? other;
    bool crosses = false;
    for (int i = start; i < end; i++) {
      final TextPosition p = positions[i];
      if (p.segment != segment) crosses = true;
      if (p.region != Region.fillable) other ??= p.region;
    }
    if (!crosses) {
      return (region: positions[start].region, crossesBoundary: false);
    }
    return (region: other ?? Region.fillable, crossesBoundary: true);
  }

  /// Whether the span `[start, end)` of [text] is not in one typed inline
  /// content control, or outside every one, as a whole: a tag there crosses
  /// the edge of a control (plan D7, Ruling 18).
  ///
  /// Throws [RangeError] when the span is not inside [text].
  bool crossesControl(int start, int end) {
    RangeError.checkValidRange(start, end, text.length, 'start', 'end');
    for (int i = start + 1; i < end; i++) {
      if (!identical(positions[i].control, positions[start].control)) {
        return true;
      }
    }
    return false;
  }
}

/// The inlines that add no text and do not end a segment: bookmark marks and
/// the `w:` elements Word scatters through a split tag (Ruling 6).
const Set<String> _transparent = <String>{
  'proofErr',
  'commentRangeStart',
  'commentRangeEnd',
  'del',
  'moveFrom',
  'moveFromRangeStart',
  'moveFromRangeEnd',
  'moveToRangeStart',
  'moveToRangeEnd',
  'permStart',
  'permEnd',
};

/// The state of the fields a story keeps as runs (`DocxFieldMark`s in its
/// runs, such as a field across paragraphs), carried from one paragraph to
/// the next in reading order (T2, Ruling 22): `begin` opens a field,
/// `separate` starts its result and `end` closes it, nested fields counted.
/// Text in the result of such a field is [Region.fieldResult], as a typed
/// field's result is, so a tag there is not filled.
final class LooseFields {
  /// Whether each open field, the innermost last, is past its `separate`.
  final List<bool> _open = <bool>[];

  /// The `begin` mark of each open field, the innermost last. The list is
  /// replaced, never changed.
  List<DocxFieldMark> get begins => _begins;
  List<DocxFieldMark> _begins = const <DocxFieldMark>[];

  /// Whether text met now is in the result of an open field.
  bool get inResult => _open.contains(true);

  void _mark(DocxFieldMark mark) {
    switch (mark.type) {
      case DocxFieldMarkType.begin:
        _open.add(false);
        _begins = <DocxFieldMark>[..._begins, mark];
      case DocxFieldMarkType.separate:
        if (_open.isNotEmpty) _open[_open.length - 1] = true;
      case DocxFieldMarkType.end:
        if (_open.isEmpty) return;
        _open.removeLast();
        _begins = _begins.sublist(0, _begins.length - 1);
    }
  }
}

/// The searchable text of [paragraph] and the position of each character.
/// [fields], when given, carries the loose fields of the paragraphs before
/// it and is updated with this one's marks (Ruling 22).
///
/// Never throws; a paragraph without inlines gives an empty text.
ParagraphText paragraphTextOf(DocxParagraph paragraph, {LooseFields? fields}) {
  final _Builder b = _Builder(fields ?? LooseFields());
  b.walk(paragraph.inlines, Region.fillable);
  return ParagraphText._(
    b.buffer.toString(),
    b.positions,
    b.standIns,
    b.commentReferences,
  );
}

/// The searchable text of the inlines `[start, end)` of [inlines] (a
/// paragraph's, a hyperlink's or a content control's own list), mapped as
/// [paragraphTextOf] maps a paragraph, so a section's copy of inline content is
/// scanned alone (T2). Its first position is the range's first character; its
/// runs are those of the range, so a tag found in it is filled in place.
///
/// [fields] is as for [paragraphTextOf].
///
/// Throws [RangeError] when the range is not inside [inlines].
ParagraphText inlineRangeTextOf(
  List<DocxInline> inlines,
  int start,
  int end, {
  LooseFields? fields,
}) {
  RangeError.checkValidRange(start, end, inlines.length, 'start', 'end');
  final _Builder b = _Builder(fields ?? LooseFields());
  b.walk(inlines.sublist(start, end), Region.fillable);
  return ParagraphText._(
    b.buffer.toString(),
    b.positions,
    b.standIns,
    b.commentReferences,
  );
}

/// The `begin` mark of [field].
DocxFieldMark? _beginOf(DocxField field) {
  for (final DocxInline inline in heldInlinesOf(field)!) {
    if (inline is! DocxRun) continue;
    for (final DocxRunContent content in inline.content) {
      if (content is DocxFieldMark) return content;
    }
  }
  return null;
}

final class _Builder {
  _Builder(this.fields);

  final LooseFields fields;
  final StringBuffer buffer = StringBuffer();
  final List<TextPosition> positions = <TextPosition>[];
  final Map<int, String> standIns = <int, String>{};
  final Set<int> commentReferences = <int>{};
  int _segment = 0;

  /// The innermost content control the walk is in.
  DocxInlineContentControl? _control;

  /// The `begin` marks around the result of the typed field the walk is in, or
  /// `null` outside one.
  List<DocxFieldMark>? _typed;

  void _cut() => _segment++;

  void _add(String char, DocxRun? run, int index, int offset, Region region) {
    buffer.write(char);
    positions.add(
      TextPosition(
        run: run,
        contentIndex: index,
        offset: offset,
        segment: _segment,
        region: region,
        control: _control,
        fields: _typed ?? fields.begins,
      ),
    );
  }

  void _addText(String text, Region region, {DocxRun? run, int index = -1}) {
    for (int i = 0; i < text.length; i++) {
      final bool typed = run != null && region == Region.fillable;
      _add(
        text[i],
        typed ? run : null,
        typed ? index : -1,
        typed ? i : -1,
        region,
      );
    }
  }

  void walk(List<DocxInline> inlines, Region region) {
    for (final DocxInline inline in inlines) {
      switch (inline) {
        case DocxRun():
          _run(inline, region);
        case DocxHyperlink():
          _cut();
          walk(inline.inlines, region);
          _cut();
        case DocxField():
          final List<DocxFieldMark>? around = _typed;
          _cut();
          _typed = <DocxFieldMark>[
            ...around ?? fields.begins,
            ?_beginOf(inline),
          ];
          walk(inline.result, Region.fieldResult);
          _typed = around;
          _cut();
        case DocxBookmarkStart() || DocxBookmarkEnd():
          break;
        case DocxInlineContentControl():
          final DocxInlineContentControl? around = _control;
          _cut();
          _control = inline;
          walk(inline.inlines, region);
          _control = around;
          _cut();
        case DocxOpaqueInline():
          _opaque(inline);
      }
    }
  }

  void _run(DocxRun run, Region region) {
    final List<DocxRunContent> content = run.content;
    for (int i = 0; i < content.length; i++) {
      final DocxRunContent c = content[i];
      switch (c) {
        case DocxText():
          _addText(
            c.text,
            region == Region.fillable && fields.inResult
                ? Region.fieldResult
                : region,
            run: run,
            index: i,
          );
        case DocxFieldInstruction():
          // Instruction text is never visible, but a tag may not span it:
          // replacing the span would remove the run that holds it.
          _cut();
        case DocxOpaqueRunContent()
            when c.namespaceUri == Ns.w &&
                c.localName == 'lastRenderedPageBreak':
          // Word writes one where a page started when it last laid the
          // document out: no text, no cut, so a tag over a page boundary
          // fills. A replacement may drop it; Word computes it again.
          break;
        default:
          // A tab, break, picture, field mark or opaque content: one
          // position of its own, which ends the segment on both sides.
          if (c is DocxFieldMark) fields._mark(c);
          _cut();
          switch (c) {
            case DocxTab() || DocxBreak() || DocxCarriageReturn():
              standIns[positions.length] = ' ';
            case DocxOpaqueRunContent()
                when c.namespaceUri == Ns.w &&
                    c.localName == 'commentReference':
              commentReferences.add(positions.length);
            default:
              break;
          }
          // Any such position in a loose field's result (a tab, a break, a
          // picture, opaque content) is in that result, as text there is;
          // a tag cannot cross it, so only a placeholder picture there is
          // affected: it is not filled.
          _add(
            nonText,
            null,
            -1,
            -1,
            region == Region.fillable && fields.inResult
                ? Region.fieldResult
                : region,
          );
          _cut();
      }
    }
  }

  void _opaque(DocxOpaqueInline inline) {
    if (inline.namespaceUri == Ns.w &&
        _transparent.contains(inline.localName)) {
      return;
    }
    final Region region = inline.namespaceUri != Ns.w
        ? Region.opaque
        : switch (inline.localName) {
            'ins' || 'moveTo' => Region.revision,
            'sdt' => Region.contentControl,
            _ => Region.opaque,
          };
    _whole(inline.text, region);
  }

  /// Adds [text], which a tag neither crosses nor is filled in.
  void _whole(String text, Region region) {
    _cut();
    _addText(text, region);
    _cut();
  }
}
