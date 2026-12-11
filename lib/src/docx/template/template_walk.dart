/// The walk of a template the fill and the listing share: its stories, their
/// paragraphs with the path a warning names, and every tag and `MERGEFIELD`
/// of a paragraph in reading order, with the problem its form has, and the
/// picture placeholders beside them (decision 0026).
///
/// New in jet_office (decision 0024, spec sections 3.2, 5 and 8, Rulings 8,
/// 12, 13 and 14; T3 plan Rulings 2, 6, 15 and 17); quds_office_engine has
/// no template fill, so this is not ported from Quds. Reading a template
/// edits nothing: the fill applies the entries this walk gives, and the
/// listing reports them.
library;

import 'package:jet_core/jet_core.dart' show FormatLocale;

import '../../opc/ooxml.dart' show Ns, RelType;
import '../../opc/opaque_xml.dart' show OpaqueXml;
import '../../opc/package.dart' show OpcRelationship;
import '../docx_document.dart';
import '../docx_package.dart';
import '../drawing.dart' show InlineDrawing;
import '../model/blocks.dart';
import '../model/inlines.dart';
import '../model/run_content.dart';
import '../model/sections.dart';
import '../story_reader.dart' show readerOfCaptured;
import '../warnings.dart';
import 'merge_field.dart';
import 'opaque_scan.dart';
import 'paragraph_text.dart';
import 'pictures.dart';
import 'tag_scanner.dart';

/// A story the fill walks: the story, its blocks, the absolute name of its
/// part and the first segment of its paragraphs' paths (`body`,
/// `header1.xml`).
typedef TemplateStory = ({
  DocxStory story,
  List<DocxBlock> blocks,
  String part,
  String prefix,
});

/// The stories of [document] in reading order: the body, then for each
/// section its header, first header, even header, footer, first footer and
/// even footer, each part once and only when it has a part. Reading them
/// creates nothing in the file.
List<TemplateStory> templateStories(DocxDocument document) {
  final List<TemplateStory> out = <TemplateStory>[
    (
      story: document.body,
      blocks: document.body.blocks,
      part: docxPackageOf(document).mainPart,
      prefix: 'body',
    ),
  ];
  final Set<DocxHeaderFooter> seen = Set<DocxHeaderFooter>.identity();
  final Set<String> parts = <String>{};
  for (final DocxSection section in document.sections) {
    for (final DocxHeaderFooter story in <DocxHeaderFooter>[
      section.header,
      section.firstHeader,
      section.evenHeader,
      section.footer,
      section.firstFooter,
      section.evenFooter,
    ]) {
      if (!seen.add(story)) continue;
      final String? part = storyPartNameOf(story);
      if (part == null || !parts.add(part)) continue;
      out.add((
        story: story,
        blocks: story.blocks,
        part: part,
        prefix: part.substring(part.lastIndexOf('/') + 1),
      ));
    }
  }
  return out;
}

/// The footnotes, endnotes and comments parts of [package]'s main part, in
/// the order of its relationships, each once.
List<String> templateNoteParts(DocxPackage package) {
  final List<String> out = <String>[];
  final List<OpcRelationship> rels;
  try {
    rels = package.package.peekRelationships(package.mainPart);
  } on Exception {
    return out;
  }
  for (final OpcRelationship rel in rels) {
    if (rel.external) continue;
    if (rel.type != RelType.footnotes &&
        rel.type != RelType.endnotes &&
        rel.type != RelType.comments) {
      continue;
    }
    final String target = package.package.resolve(package.mainPart, rel.target);
    final String part = package.package.canonicalPartName(target) ?? target;
    if (!out.contains(part)) out.add(part);
  }
  return out;
}

/// One tag, `MERGEFIELD` or picture placeholder of a template, as the walk
/// found it.
final class TemplateEntry {
  TemplateEntry._({
    required this.offset,
    required this.text,
    required this.kind,
    required this.mergeField,
    required this.path,
    required this.format,
    required this.problem,
    this.placeholder = false,
    this.map,
    this.match,
    this.field,
    this.merge,
    this.picture,
    this.pictureRun,
    this.anchored,
  });

  /// Where the entry starts in its paragraph's text, for reading order.
  final int offset;

  /// The tag or the field instruction as written: a warning's detail.
  final String text;

  /// The tag's kind; `null` for a malformed tag or a merge field. A
  /// placeholder's is [TagKind.value] or [TagKind.current].
  final TagKind? kind;

  /// Whether the entry is a picture placeholder's alt text: [text] is the
  /// attribute's trimmed value, and [kind] `null` when it is malformed.
  final bool placeholder;

  /// Whether the entry is a `MERGEFIELD`.
  final bool mergeField;

  /// The tag's path, or the merge field's name as one segment; empty when
  /// malformed.
  final List<String> path;

  /// The tag's format code, or the merge field's number or date picture.
  final String? format;

  /// What stops the entry being filled for its form, or `null`.
  final DocxWarningCode? problem;

  /// The paragraph's text and the tag's match, for a text tag.
  final ParagraphText? map;

  /// The tag's match in [map], for a text tag.
  final TagMatch? match;

  /// The typed `DocxField` or the opaque `w:fldSimple` of a merge field that
  /// can be filled.
  final DocxInline? field;

  /// The parsed instruction of [field].
  final MergeField? merge;

  /// The typed picture of a placeholder that can be filled.
  final DocxPicture? picture;

  /// The run holding [picture], or [anchored].
  final DocxRun? pictureRun;

  /// The anchored picture of a placeholder that can be filled (T3 plan
  /// Ruling 16): its opaque content and what it states.
  final AnchoredPlaceholder? anchored;
}

/// Walks [story]: [onParagraph] gets each paragraph's entries in reading
/// order, with the paragraph's path, right before the next paragraph is
/// read, so it may edit the paragraph; an opaque block's entries come with
/// its path too. Paragraphs in table cells and nested tables are walked.
/// A merge field's `\#` picture is read with [locale]'s separators
/// (`parseMergeField`).
void walkTemplateStory(
  TemplateStory story,
  int maxDepth,
  void Function(String location, List<TemplateEntry> entries) onParagraph, {
  FormatLocale locale = FormatLocale.enUS,
}) {
  _walkBlocks(story.blocks, story.prefix, maxDepth, onParagraph, locale);
}

void _walkBlocks(
  List<DocxBlock> blocks,
  String path,
  int maxDepth,
  void Function(String location, List<TemplateEntry> entries) onParagraph,
  FormatLocale locale,
) {
  int paragraphs = 0;
  int tables = 0;
  final Map<String, int> opaque = <String, int>{};
  for (final DocxBlock block in List<DocxBlock>.of(blocks)) {
    switch (block) {
      case DocxParagraph():
        final String at = '$path/p[${paragraphs++}]';
        onParagraph(at, paragraphEntries(block, maxDepth, locale: locale));
      case DocxTable():
        final String at = '$path/tbl[${tables++}]';
        final List<DocxTableRow> rows = block.rows;
        for (int r = 0; r < rows.length; r++) {
          final List<DocxTableCell> cells = rows[r].cells;
          for (int c = 0; c < cells.length; c++) {
            _walkBlocks(
              cells[c].blocks,
              '$at/tr[$r]/tc[$c]',
              maxDepth,
              onParagraph,
              locale,
            );
          }
        }
      case DocxOpaqueBlock():
        final String name = block.localName;
        final int index = opaque[name] ?? 0;
        opaque[name] = index + 1;
        final List<TemplateEntry> entries = opaqueBlockEntries(block, maxDepth);
        if (entries.isNotEmpty) onParagraph('$path/$name[$index]', entries);
    }
  }
}

/// The entries of the opaque block [block]: every tag and `MERGEFIELD` its
/// XML holds, none of which can be filled.
List<TemplateEntry> opaqueBlockEntries(DocxOpaqueBlock block, int maxDepth) {
  final DocxWarningCode code =
      block.namespaceUri == Ns.w && block.localName == 'sdt'
      ? DocxWarningCode.templateTagInContentControl
      : DocxWarningCode.templateTagNotTyped;
  return <TemplateEntry>[
    for (final OpaqueFind f in placeholdersIn(
      opaqueBlockXml(block),
      maxDepth: maxDepth,
    ))
      opaqueEntry(f, code),
  ];
}

/// The entry for [find], found in opaque content, which cannot be filled:
/// [problem], or [textProblem] when given for a tag of the content's text.
TemplateEntry opaqueEntry(
  OpaqueFind find,
  DocxWarningCode problem, {
  DocxWarningCode? textProblem,
  int offset = 0,
}) {
  final PlaceholderAltText? picture = find.picture;
  if (picture != null) return pictureEntry(picture, problem, offset: offset);
  final bool merge = parseMergeField(find.text) != null;
  return placeholderEntry(
    find.text,
    merge ? problem : textProblem ?? problem,
    offset: offset,
  );
}

/// The entry for the placeholder alt text [alt]: its tag's kind and path,
/// no format, and [problem], or `templateTagMalformed` when [problem] is
/// `null` and [alt] is malformed. [picture] in [pictureRun] is the typed
/// picture of one that can be filled, [anchored] in [pictureRun] the
/// anchored one.
TemplateEntry pictureEntry(
  PlaceholderAltText alt,
  DocxWarningCode? problem, {
  int offset = 0,
  DocxPicture? picture,
  DocxRun? pictureRun,
  AnchoredPlaceholder? anchored,
}) {
  final ParsedTag? tag = alt.tag;
  final DocxWarningCode? shown =
      problem ?? (tag == null ? DocxWarningCode.templateTagMalformed : null);
  return TemplateEntry._(
    offset: offset,
    text: alt.text,
    kind: tag?.kind,
    mergeField: false,
    path: tag?.path ?? const <String>[],
    format: null,
    problem: shown,
    placeholder: true,
    picture: shown == null ? picture : null,
    pictureRun: shown == null ? pictureRun : null,
    anchored: shown == null ? anchored : null,
  );
}

/// The entry for [written], a tag or a `MERGEFIELD` instruction found in
/// opaque content, which cannot be filled: [problem]. Its text is [written]
/// without U+FFFC.
TemplateEntry placeholderEntry(
  String written,
  DocxWarningCode problem, {
  int offset = 0,
}) {
  // A warning's detail and a listed tag never hold U+FFFC.
  final String text = written.replaceAll(nonText, '');
  final MergeField? merge = parseMergeField(text);
  if (merge != null) {
    return TemplateEntry._(
      offset: offset,
      text: text,
      kind: null,
      mergeField: true,
      path: <String>[merge.name],
      format: merge.numberFormat ?? merge.dateFormat,
      problem: problem,
    );
  }
  final List<TagMatch> matches = scanTags(text);
  final ParsedTag? tag = matches.length == 1 ? matches.single.tag : null;
  return TemplateEntry._(
    offset: offset,
    text: text,
    kind: tag?.kind,
    mergeField: false,
    path: tag?.path ?? const <String>[],
    format: tag?.format,
    problem: problem,
  );
}

/// The entries of [paragraph] in reading order: its text tags, its merge
/// fields, its picture placeholders, and what its opaque content holds; a
/// merge field's `\#` picture read with [locale]'s separators.
///
/// A typed picture is a placeholder by its alt text (`placeholderAltText`);
/// one in a field's result is `templateTagMalformed`, as a tag there is. An
/// anchored picture (`anchoredPictureOf`) whose alt text asks to be one is
/// a placeholder by the same rules; any other drawing is opaque content,
/// whose alt texts are `templateTagNotTyped`.
///
/// A section tag that could be filled where it stands is
/// `templateSectionMalformed` (T1's Ruling 12) unless [sections] is true;
/// with [sections] it has no problem and keeps its map and match, for the
/// section fill (T2) to pair.
List<TemplateEntry> paragraphEntries(
  DocxParagraph paragraph,
  int maxDepth, {
  FormatLocale locale = FormatLocale.enUS,
  bool sections = false,
}) => _entries(
  paragraphTextOf(paragraph),
  paragraph.inlines,
  maxDepth,
  locale,
  sections,
);

/// The entries of the inlines `[start, end)` of [inlines] (a paragraph's or
/// a hyperlink's own list), as [paragraphEntries] gives a paragraph's; [map]
/// is `inlineRangeTextOf(inlines, start, end)`, and each entry's offset is in
/// it.
///
/// Throws [RangeError] when the range is not inside [inlines].
List<TemplateEntry> rangeEntries(
  ParagraphText map,
  List<DocxInline> inlines,
  int start,
  int end,
  int maxDepth, {
  FormatLocale locale = FormatLocale.enUS,
  bool sections = false,
}) {
  RangeError.checkValidRange(start, end, inlines.length, 'start', 'end');
  return _entries(map, inlines.sublist(start, end), maxDepth, locale, sections);
}

List<TemplateEntry> _entries(
  ParagraphText map,
  List<DocxInline> inlines,
  int maxDepth,
  FormatLocale locale,
  bool sections,
) {
  final List<TemplateEntry> entries = <TemplateEntry>[
    for (final TagMatch m in scanTags(map.text))
      _tagEntry(map, m, sections: sections),
  ];
  _InlineWalk(
    entries,
    maxDepth,
    locale,
    map,
  ).walk(inlines, direct: true, counting: true);
  // A stable sort by offset; at one offset a field comes before the tag
  // that starts in its result, which cannot be filled anyway.
  final List<int> order = List<int>.generate(entries.length, (int i) => i)
    ..sort((int a, int b) {
      final int byOffset = entries[a].offset.compareTo(entries[b].offset);
      return byOffset != 0 ? byOffset : a.compareTo(b);
    });
  return <TemplateEntry>[for (final int i in order) entries[i]];
}

TemplateEntry _tagEntry(
  ParagraphText map,
  TagMatch m, {
  required bool sections,
}) {
  final ParsedTag? tag = m.tag;
  DocxWarningCode? problem;
  if (tag == null) {
    problem = DocxWarningCode.templateTagMalformed;
  } else {
    final ({Region region, bool crossesBoundary}) span = map.spanOf(
      m.start,
      m.end,
    );
    if (span.crossesBoundary) {
      problem = DocxWarningCode.templateTagMalformed;
    } else {
      final bool section =
          tag.kind == TagKind.section ||
          tag.kind == TagKind.invertedSection ||
          tag.kind == TagKind.sectionEnd;
      problem = switch (span.region) {
        Region.fillable => null,
        // A section tag in a field's result is no section (Ruling 22 of T2).
        Region.fieldResult when sections && section =>
          DocxWarningCode.templateSectionMalformed,
        Region.fieldResult => DocxWarningCode.templateTagMalformed,
        Region.revision => DocxWarningCode.templateTagInRevision,
        Region.contentControl => DocxWarningCode.templateTagInContentControl,
        Region.opaque => DocxWarningCode.templateTagNotTyped,
      };
    }
    if (problem == null &&
        !sections &&
        (tag.kind == TagKind.section ||
            tag.kind == TagKind.invertedSection ||
            tag.kind == TagKind.sectionEnd)) {
      // Ruling 12: T1's callers leave sections as written.
      problem = DocxWarningCode.templateSectionMalformed;
    }
  }
  return TemplateEntry._(
    offset: m.start,
    text: map.shownText(m.start, m.end),
    kind: tag?.kind,
    mergeField: false,
    path: tag?.path ?? const <String>[],
    format: tag?.format,
    problem: problem,
    map: problem == null ? map : null,
    match: problem == null ? m : null,
  );
}

/// The walk of a paragraph's inlines for its merge fields and opaque
/// content, counting the offset of each as `paragraphTextOf` counts text.
final class _InlineWalk {
  _InlineWalk(this.entries, this.maxDepth, this.locale, this.map);

  final List<TemplateEntry> entries;
  final int maxDepth;
  final FormatLocale locale;

  /// The text the offsets count in, for the region of a picture.
  final ParagraphText map;
  int offset = 0;

  /// Walks [inlines]: [direct] when they are the paragraph's or a
  /// hyperlink's own (not inside a field), [counting] when their text is
  /// the paragraph's visible text (not a field's instruction).
  void walk(
    List<DocxInline> inlines, {
    required bool direct,
    required bool counting,
  }) {
    for (final DocxInline inline in inlines) {
      switch (inline) {
        case DocxRun():
          _run(inline, direct: direct, counting: counting);
        case DocxHyperlink():
          walk(inline.inlines, direct: direct, counting: counting);
        case DocxField():
          _field(inline, direct: direct, counting: counting);
        case DocxBookmarkStart() || DocxBookmarkEnd():
          break;
        case DocxOpaqueInline():
          _opaque(inline, direct: direct, counting: counting);
      }
    }
  }

  void _notTyped(String instruction) {
    entries.add(
      placeholderEntry(
        instruction,
        DocxWarningCode.templateFieldNotTyped,
        offset: offset,
      ),
    );
  }

  void _run(DocxRun run, {required bool direct, required bool counting}) {
    for (final DocxRunContent c in run.content) {
      switch (c) {
        case DocxText():
          if (counting) offset += c.text.length;
        case DocxFieldInstruction():
          // Loose instruction runs: a field the model could not pair.
          if (direct && parseMergeField(c.text) != null) _notTyped(c.text);
        case DocxOpaqueRunContent()
            when c.namespaceUri == Ns.w &&
                c.localName == 'lastRenderedPageBreak':
          // No position in the paragraph's text (`paragraphTextOf`).
          break;
        case DocxPicture():
          _picture(c, run, counting: counting);
          if (counting) offset++;
        case DocxChartDrawing():
          // The fill leaves a chart alone (decision 0028, point 9): a tag in
          // its alternative text is reported, as in opaque content. An added
          // chart has no element to look in.
          final OpaqueXml? xml = chartDrawingXml(c);
          for (final OpaqueFind f
              in xml == null
                  ? const <OpaqueFind>[]
                  : placeholdersIn(xml, maxDepth: maxDepth)) {
            entries.add(
              opaqueEntry(
                f,
                DocxWarningCode.templateTagNotTyped,
                offset: offset,
              ),
            );
          }
          if (counting) offset++;
        case DocxOpaqueRunContent():
          final InlineDrawing? anchored = anchoredPictureOf(c, maxDepth);
          if (anchored != null) {
            _anchored((content: c, drawing: anchored), run, counting: counting);
          } else {
            for (final OpaqueFind f in placeholdersIn(
              opaqueRunContentXml(c),
              maxDepth: maxDepth,
            )) {
              entries.add(
                opaqueEntry(
                  f,
                  DocxWarningCode.templateTagNotTyped,
                  offset: offset,
                ),
              );
            }
          }
          if (counting) offset++;
        default:
          if (counting) offset++;
      }
    }
  }

  /// Adds the entry of the typed [picture] of [run] when its alt text asks
  /// to be a placeholder: one that can be filled where its position in the
  /// paragraph's text is fillable; in a field's result (or instruction) it
  /// is malformed, as a tag there is.
  void _picture(DocxPicture picture, DocxRun run, {required bool counting}) {
    final PlaceholderAltText? alt = pictureAltText(picture);
    if (alt == null) return;
    entries.add(
      pictureEntry(
        alt,
        _pictureProblem(counting: counting),
        offset: offset,
        picture: picture,
        pictureRun: run,
      ),
    );
  }

  /// Adds the entry of the anchored picture [site] of [run] when its alt
  /// text asks to be a placeholder, as [_picture] adds a typed one's (T3
  /// plan Ruling 16).
  void _anchored(
    AnchoredPlaceholder site,
    DocxRun run, {
    required bool counting,
  }) {
    final PlaceholderAltText? alt = placeholderAltText(
      descr: site.drawing.description,
      name: site.drawing.name,
    );
    if (alt == null) return;
    entries.add(
      pictureEntry(
        alt,
        _pictureProblem(counting: counting),
        offset: offset,
        pictureRun: run,
        anchored: site,
      ),
    );
  }

  /// What stops a picture at the current offset being filled: nothing where
  /// its position in the paragraph's text is fillable; in a field's result
  /// (or instruction) it is malformed, as a tag there is.
  DocxWarningCode? _pictureProblem({required bool counting}) {
    final Region region = counting && offset < map.positions.length
        ? map.positions[offset].region
        : Region.fieldResult;
    return switch (region) {
      Region.fillable => null,
      Region.fieldResult => DocxWarningCode.templateTagMalformed,
      Region.revision => DocxWarningCode.templateTagInRevision,
      Region.contentControl => DocxWarningCode.templateTagInContentControl,
      Region.opaque => DocxWarningCode.templateTagNotTyped,
    };
  }

  void _field(DocxField field, {required bool direct, required bool counting}) {
    final List<DocxInline> result = field.result;
    if (field.name == 'MERGEFIELD') {
      final String instruction = field.instruction;
      if (!direct) {
        // Ruling 8: a MERGEFIELD inside another field is not filled.
        _notTyped(instruction);
      } else {
        final MergeField? merge = parseMergeField(instruction, locale: locale);
        entries.add(_mergeEntry(instruction, merge, field));
      }
      walk(result, direct: false, counting: counting);
      return;
    }
    final List<DocxInline> held = heldInlinesOf(field)!;
    walk(
      held.sublist(0, held.length - 1 - result.length),
      direct: false,
      counting: false,
    );
    walk(result, direct: false, counting: counting);
  }

  TemplateEntry _mergeEntry(
    String instruction,
    MergeField? merge,
    DocxInline field,
  ) => TemplateEntry._(
    offset: offset,
    text: instruction.replaceAll(nonText, ''),
    kind: null,
    mergeField: true,
    path: merge == null ? const <String>[] : <String>[merge.name],
    format: merge?.numberFormat ?? merge?.dateFormat,
    // A MERGEFIELD without a name cannot be filled.
    problem: merge == null ? DocxWarningCode.templateTagMalformed : null,
    field: merge == null ? null : field,
    merge: merge,
  );

  void _opaque(
    DocxOpaqueInline inline, {
    required bool direct,
    required bool counting,
  }) {
    final bool w = inline.namespaceUri == Ns.w;
    final String name = inline.localName;
    if (w && (name == 'del' || name == 'moveFrom')) return;
    if (w && name == 'fldSimple') {
      final String? instruction = _simpleInstruction(inline);
      final MergeField? merge = instruction == null
          ? null
          : parseMergeField(instruction, locale: locale);
      if (merge != null) {
        if (direct) {
          entries.add(_mergeEntry(instruction!, merge, inline));
        } else {
          _notTyped(instruction!);
        }
        if (counting) offset += inline.text.length;
        return;
      }
    }
    final DocxWarningCode code = !w
        ? DocxWarningCode.templateTagNotTyped
        : switch (name) {
            'ins' || 'moveTo' => DocxWarningCode.templateTagInRevision,
            'sdt' => DocxWarningCode.templateTagInContentControl,
            _ => DocxWarningCode.templateTagNotTyped,
          };
    // The tags of visible text are the paragraph text's; the text outside
    // any w:p of an element with text is that visible text, so only its
    // paragraphs (a text box's) are scanned for tags. A tag found here is
    // out of the paragraph's text, so not typed whatever holds it; a merge
    // field takes the holder's code.
    // A drawing's placeholder takes the holder's code too.
    final bool visible = inline.text.isNotEmpty;
    for (final OpaqueFind f in placeholdersIn(
      opaqueInlineXml(inline),
      maxDepth: maxDepth,
      outsideParagraphs: !visible,
    )) {
      entries.add(
        opaqueEntry(
          f,
          code,
          textProblem: DocxWarningCode.templateTagNotTyped,
          offset: offset,
        ),
      );
    }
    if (counting) offset += inline.text.length;
  }

  String? _simpleInstruction(DocxOpaqueInline inline) {
    try {
      return readerOfCaptured(
        opaqueInlineXml(inline),
        maxDepth,
      ).getAttribute('instr', namespaceUri: Ns.w);
    } on Exception {
      return null;
    }
  }
}
