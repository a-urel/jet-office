/// The regions a section fill works on (a range of blocks, of table rows, or
/// of inlines) and the walk of a region into its paragraphs, their entries
/// and their section tag sites.
///
/// New in jet_office (decision 0024, spec sections 4.1 and 8, T2 plan Rulings
/// 8, 13, 14 and 15); quds_office_engine has no template fill, so this is not
/// ported from Quds. The walk reads the model and edits nothing. A region
/// carries the template paths of what it holds, so a warning in a copy names
/// the template paragraph the copy was made from.
library;

import 'package:jet_core/jet_core.dart' show FormatLocale;

import '../../opc/ooxml.dart' show Ns;
import '../../opc/opaque_xml.dart' show OpaqueXml;
import '../model/blocks.dart';
import '../model/inlines.dart';
import '../model/run_content.dart' show DocxFieldMark;
import '../model/table_formatting.dart' show DocxVerticalMerge;
import 'paragraph_text.dart';
import 'sections.dart';
import 'tag_scanner.dart';
import 'template_walk.dart';

/// A part of a story a section fill works on.
sealed class TemplateRegion {
  /// Creates a region.
  const TemplateRegion();
}

/// Blocks `[start, end)` of [container]'s [blocks]; [paths]`[k]` is the
/// template path of `blocks[start + k]` (Ruling 15).
final class BlockRegion extends TemplateRegion {
  /// Creates a block region.
  const BlockRegion(
    this.container,
    this.blocks,
    this.start,
    this.end,
    this.paths,
  );

  /// The owner of [blocks] (a story, a cell or a content control), the
  /// container of the region's sites' first [BlockStep].
  final Object container;

  /// The block list.
  final List<DocxBlock> blocks;

  /// The first block of the region.
  final int start;

  /// The end of the region, exclusive.
  final int end;

  /// The template path of each block of the region.
  final List<String> paths;
}

/// Rows `[start, end)` of [table]; [templateRows]`[k]` is the template index
/// of `rows[start + k]`; [tablePath] the table's template path.
final class RowRegion extends TemplateRegion {
  /// Creates a row region.
  const RowRegion(
    this.table,
    this.start,
    this.end,
    this.templateRows,
    this.tablePath,
  );

  /// The table.
  final DocxTable table;

  /// The first row of the region.
  final int start;

  /// The end of the region, exclusive.
  final int end;

  /// The template index of each row of the region.
  final List<int> templateRows;

  /// The table's template path.
  final String tablePath;
}

/// Inlines `[start, end)` of [inlines], the list of [paragraph] or of a
/// hyperlink or content control in it; [path] the paragraph's template path.
final class InlineRegion extends TemplateRegion {
  /// Creates an inline region.
  const InlineRegion(
    this.paragraph,
    this.inlines,
    this.start,
    this.end,
    this.path,
  );

  /// The paragraph.
  final DocxParagraph paragraph;

  /// The inline list: the paragraph's own, or that of a hyperlink or content
  /// control in it.
  final List<DocxInline> inlines;

  /// The first inline of the region.
  final int start;

  /// The end of the region, exclusive.
  final int end;

  /// The paragraph's template path.
  final String path;
}

/// One paragraph of a region as the fill meets it: its template path, the
/// steps from the region to it (an opaque block's own [BlockStep] last), the
/// paragraph and its text (both `null` for an opaque block, whose entries
/// can none be filled), its entries in reading order and its section tag
/// sites.
///
/// A block content control whose `w:tag` asks to be a placeholder is listed
/// before its blocks, with its own [BlockStep] last, no paragraph and that one
/// entry.
///
/// An element the model keeps around rows or cells, such as a content
/// control, is listed as an opaque block is. One among the cells of a row has
/// that row's [CellStep] last. One among the rows of a table has the table's
/// [BlockStep] last and names the table in `rowsOf` (`null` for anything
/// else): it belongs to the table, not to a rows section around it, as a
/// repeat of the rows does not copy it and their removal leaves it.
///
/// A section tag that can be filled where it stands is an entry with no
/// problem, keeping its map and match, and a site whose payload is that
/// entry; any other section tag is an entry with its problem and no site.
typedef RegionParagraph = ({
  String location,
  List<SiteStep> steps,
  DocxParagraph? paragraph,
  ParagraphText? map,
  List<TemplateEntry> entries,
  List<SectionTagSite> sites,
  DocxTable? rowsOf,
  List<DocxFieldMark> fields,
});

/// The paragraphs of [region] in reading order, every one, with the opaque
/// blocks, and the elements kept around rows or cells, that hold a tag or a
/// merge field (those around rows only where the region holds the table),
/// their entries and their section tag sites, whose steps start at the
/// region: at its container for a [BlockRegion], at
/// its table's [CellStep] for a [RowRegion], and empty for an
/// [InlineRegion]. A merge field's `\#` picture is read with [locale]'s
/// separators.
///
/// Throws [RangeError] when the region's range is not inside its list, and
/// [ArgumentError] when its template paths or rows do not cover the range.
List<RegionParagraph> scanRegion(
  TemplateRegion region,
  int maxDepth, {
  FormatLocale locale = FormatLocale.enUS,
}) {
  // The fields a story keeps as runs, from the region's start: a region the
  // fill expands starts outside any (Ruling 22).
  final _RegionWalk walk = _RegionWalk(maxDepth, locale, LooseFields());
  switch (region) {
    case BlockRegion():
      RangeError.checkValidRange(
        region.start,
        region.end,
        region.blocks.length,
        'start',
        'end',
      );
      if (region.paths.length != region.end - region.start) {
        throw ArgumentError.value(
          region.paths.length,
          'paths',
          'A block region of ${region.end - region.start} blocks needs as '
              'many paths.',
        );
      }
      for (int i = region.start; i < region.end; i++) {
        walk.block(
          region.container,
          region.blocks[i],
          i,
          region.paths[i - region.start],
          const <SiteStep>[],
        );
      }
    case RowRegion():
      final DocxTable table = region.table;
      RangeError.checkValidRange(
        region.start,
        region.end,
        table.rows.length,
        'start',
        'end',
      );
      if (region.templateRows.length != region.end - region.start) {
        throw ArgumentError.value(
          region.templateRows.length,
          'templateRows',
          'A row region of ${region.end - region.start} rows needs as many '
              'template rows.',
        );
      }
      for (int r = region.start; r < region.end; r++) {
        final int template = region.templateRows[r - region.start];
        walk.row(
          table,
          r,
          '${region.tablePath}/tr[$template]',
          const <SiteStep>[],
        );
      }
    case InlineRegion():
      RangeError.checkValidRange(
        region.start,
        region.end,
        region.inlines.length,
        'start',
        'end',
      );
      walk.inlineRange(region);
  }
  return walk.out;
}

/// The template paths of the blocks of one container, given in order: each
/// counted among those of its element's name, a content control whether or not
/// it is typed.
final class BlockPaths {
  /// Creates the paths under that of the container, [container].
  BlockPaths(this.container);

  /// The template path of the container.
  final String container;

  final Map<String, int> _seen = <String, int>{};

  /// The path of [block], the next one.
  String next(DocxBlock block) {
    final String name = switch (block) {
      DocxParagraph() => 'p',
      DocxTable() => 'tbl',
      DocxBlockContentControl() => 'sdt',
      DocxOpaqueBlock() => block.localName,
    };
    final int n = _seen[name] ?? 0;
    _seen[name] = n + 1;
    return '$container/$name[$n]';
  }
}

final class _RegionWalk {
  _RegionWalk(this.maxDepth, this.locale, this.fields);

  final int maxDepth;
  final FormatLocale locale;
  final LooseFields fields;
  final List<RegionParagraph> out = <RegionParagraph>[];

  /// The innermost control placeholder around the block being walked.
  TemplateEntry? inside;

  /// Walks [block], the [index]-th of [container], whose template path is
  /// [path]; [prefix] leads from the region to [container].
  void block(
    Object container,
    DocxBlock block,
    int index,
    String path,
    List<SiteStep> prefix,
  ) {
    switch (block) {
      case DocxParagraph():
        final List<SiteStep> steps = List<SiteStep>.unmodifiable(<SiteStep>[
          ...prefix,
          BlockStep(container, index),
        ]);
        _paragraph(
          block,
          block.inlines,
          0,
          block.inlines.length,
          path,
          steps,
          block,
        );
      case DocxTable():
        final List<SiteStep> at = <SiteStep>[
          ...prefix,
          BlockStep(container, index),
        ];
        int r = 0;
        final Map<String, int> kept = <String, int>{};
        for (final Object child in tableChildrenOf(block)) {
          if (child is DocxTableRow) {
            row(block, r, '$path/tr[$r]', at);
            r++;
          } else if (child is OpaqueXml) {
            _opaque(child, _keptPath(path, child, kept), at, rowsOf: block);
          }
        }
      case DocxBlockContentControl():
        final List<SiteStep> steps = <SiteStep>[
          ...prefix,
          BlockStep(container, index),
        ];
        final TemplateEntry? outer = inside;
        final TemplateEntry? entry = controlEntry(
          block,
          maxDepth,
          inside: outer,
        );
        if (entry != null) {
          _ofBlock(<TemplateEntry>[entry], path, steps);
          inside = entry;
        }
        _blocks(block, block.blocks, path, steps);
        inside = outer;
      case DocxOpaqueBlock():
        _opaque(opaqueBlockXml(block), path, <SiteStep>[
          ...prefix,
          BlockStep(container, index),
        ]);
    }
  }

  /// Walks row [r] of [table], whose template path is [path]; [prefix] leads
  /// from the region to the table.
  void row(DocxTable table, int r, String path, List<SiteStep> prefix) {
    int c = 0;
    final Map<String, int> kept = <String, int>{};
    for (final Object child in rowChildrenOf(table.rows[r])) {
      if (child is DocxTableCell) {
        cell(table, r, c, '$path/tc[$c]', prefix);
        c++;
      } else if (child is OpaqueXml) {
        _opaque(child, _keptPath(path, child, kept), <SiteStep>[
          ...prefix,
          CellStep(table, r, c),
        ]);
      }
    }
  }

  /// The path of [xml], kept in the table or row at [path]: its local name
  /// and its index among those of that name, counted in [seen].
  static String _keptPath(String path, OpaqueXml xml, Map<String, int> seen) {
    final int n = seen[xml.localName] ?? 0;
    seen[xml.localName] = n + 1;
    return '$path/${xml.localName}[$n]';
  }

  /// Adds the entries of the kept element [xml] at [path], when it has any.
  void _opaque(
    OpaqueXml xml,
    String path,
    List<SiteStep> steps, {
    DocxTable? rowsOf,
  }) => _ofBlock(
    opaqueBlockEntries(xml, maxDepth, inside: inside),
    path,
    steps,
    rowsOf: rowsOf,
  );

  /// Adds [entries], those of a block at [path] that is no paragraph, when
  /// there are any: the tags of an opaque one, none of which can be filled, or
  /// a control that is a placeholder.
  void _ofBlock(
    List<TemplateEntry> entries,
    String path,
    List<SiteStep> steps, {
    DocxTable? rowsOf,
  }) {
    if (entries.isEmpty) return;
    out.add((
      location: path,
      steps: List<SiteStep>.unmodifiable(steps),
      paragraph: null,
      map: null,
      entries: entries,
      sites: const <SectionTagSite>[],
      rowsOf: rowsOf,
      fields: fields.begins,
    ));
  }

  /// Walks cell [c] of row [r] of [table], whose template path is [path];
  /// [prefix] leads from the region to the table.
  void cell(DocxTable table, int r, int c, String path, List<SiteStep> prefix) {
    final DocxTableCell cell = table.rows[r].cells[c];
    final List<SiteStep> inCell = <SiteStep>[...prefix, CellStep(table, r, c)];
    _blocks(cell, cell.blocks, path, inCell);
  }

  /// Walks [blocks], all those of [container], a cell or a content control
  /// whose template path is [path]; [steps] leads from the region to them.
  void _blocks(
    Object container,
    List<DocxBlock> blocks,
    String path,
    List<SiteStep> steps,
  ) {
    final BlockPaths paths = BlockPaths(path);
    for (int i = 0; i < blocks.length; i++) {
      final DocxBlock b = blocks[i];
      block(container, b, i, paths.next(b), steps);
    }
  }

  /// How many control placeholders of its own paragraph stand around [e]. A
  /// section tag with another beside it is not alone, as the control would go
  /// with the tag's paragraph, however blank it is.
  int _controlsAround(TemplateEntry e) {
    int n = 0;
    for (
      TemplateEntry? c = e.inside;
      c != null && !identical(c, inside);
      c = c.inside
    ) {
      n++;
    }
    return n;
  }

  void inlineRange(InlineRegion region) {
    final DocxParagraph paragraph = region.paragraph;
    _paragraph(
      paragraph,
      region.inlines,
      region.start,
      region.end,
      region.path,
      const <SiteStep>[],
      _ownerOf(paragraph, region.inlines),
    );
  }

  /// Adds the inlines `[start, end)` of [inlines] of [paragraph] at [path]:
  /// the whole paragraph, or an inline region's range; [steps] lead from the
  /// region to the paragraph, [owner] holds [inlines].
  void _paragraph(
    DocxParagraph paragraph,
    List<DocxInline> inlines,
    int start,
    int end,
    String path,
    List<SiteStep> steps,
    Object owner,
  ) {
    final bool whole = start == 0 && end == inlines.length;
    final ParagraphText map = whole && identical(inlines, paragraph.inlines)
        ? paragraphTextOf(paragraph, fields: fields)
        : inlineRangeTextOf(inlines, start, end, fields: fields);
    final List<TemplateEntry> entries = rangeEntries(
      map,
      inlines,
      start,
      end,
      maxDepth,
      locale: locale,
      sections: true,
      inside: inside,
    );
    final List<SectionTagSite> sites = <SectionTagSite>[];
    Map<DocxRun, Object>? levels;
    bool? field;
    int? controls;
    for (final TemplateEntry e in entries) {
      final TagKind? kind = e.kind;
      final TagMatch? match = e.match;
      if (e.problem != null ||
          match == null ||
          (kind != TagKind.section &&
              kind != TagKind.invertedSection &&
              kind != TagKind.sectionEnd)) {
        continue;
      }
      levels ??= _levels(inlines.sublist(start, end), owner);
      field ??= _holdsField(inlines.sublist(start, end));
      controls ??= entries.where((TemplateEntry e) => e.control != null).length;
      final DocxRun? run = map.positions[match.start].run;
      sites.add(
        SectionTagSite(
          kind: kind!,
          path: e.path,
          text: e.text,
          steps: steps,
          level: (run == null ? null : levels[run]) ?? owner,
          offset: e.offset,
          alone:
              !field &&
              _controlsAround(e) == controls &&
              _blankOutside(map, match.start, match.end),
          breaksSection: paragraphHasBreak(paragraph),
          crossesMerge: _crossesMerge(steps, kind),
          payload: e,
        ),
      );
    }
    out.add((
      location: path,
      steps: steps,
      paragraph: paragraph,
      map: map,
      entries: entries,
      sites: List<SectionTagSite>.unmodifiable(sites),
      rowsOf: null,
      fields: fields.begins,
    ));
  }
}

/// The paragraph, or the hyperlink or content control in it, whose own list is
/// [inlines].
Object _ownerOf(DocxParagraph paragraph, List<DocxInline> inlines) {
  if (identical(inlines, paragraph.inlines)) return paragraph;
  DocxInline? find(List<DocxInline> list) {
    for (final DocxInline inline in list) {
      final List<DocxInline>? own = levelInlinesOf(inline);
      if (own == null) continue;
      if (identical(own, inlines)) return inline;
      final DocxInline? inner = find(own);
      if (inner != null) return inner;
    }
    return null;
  }

  return find(paragraph.inlines) ?? paragraph;
}

/// The own list of [level], the owner of an inline list a section tag can
/// stand in: a paragraph, a hyperlink or a content control; `null` for
/// anything else.
List<DocxInline>? levelInlinesOf(Object level) => switch (level) {
  DocxParagraph() => level.inlines,
  DocxHyperlink() => level.inlines,
  DocxInlineContentControl() => level.inlines,
  _ => null,
};

/// Each run of [inlines] and of the hyperlinks and content controls in them,
/// by the level whose own list holds it: [owner] for [inlines]' own.
Map<DocxRun, Object> _levels(List<DocxInline> inlines, Object owner) {
  final Map<DocxRun, Object> out = Map<DocxRun, Object>.identity();
  void walk(List<DocxInline> list, Object level) {
    for (final DocxInline inline in list) {
      switch (inline) {
        case DocxRun():
          out[inline] = level;
        case DocxHyperlink():
          walk(inline.inlines, inline);
        case DocxInlineContentControl():
          walk(inline.inlines, inline);
        case DocxField() ||
            DocxBookmarkStart() ||
            DocxBookmarkEnd() ||
            DocxOpaqueInline():
          // No tag in one can be filled, so none has a site.
          break;
      }
    }
  }

  walk(inlines, owner);
  return out;
}

/// Whether [inlines], or a hyperlink or content control in them, hold a field,
/// typed or a `w:fldSimple`: a tag beside one is not alone (Ruling 8).
bool _holdsField(List<DocxInline> inlines) {
  for (final DocxInline inline in inlines) {
    switch (inline) {
      case DocxField():
        return true;
      case DocxHyperlink() || DocxInlineContentControl():
        if (_holdsField(levelInlinesOf(inline)!)) return true;
      case DocxOpaqueInline()
          when inline.namespaceUri == Ns.w && inline.localName == 'fldSimple':
        return true;
      default:
        break;
    }
  }
  return false;
}

/// Whether [map]'s text outside `[start, end)` is only U+0020, U+00A0 and
/// comment references (Ruling 8); a tab, a break, a picture, a note
/// reference or other opaque content is a [nonText] there, which is not.
bool _blankOutside(ParagraphText map, int start, int end) {
  final String text = map.text;
  bool blank(int from, int to) {
    for (int i = from; i < to; i++) {
      final int unit = text.codeUnitAt(i);
      if (unit != 0x20 && unit != 0xA0 && !map.isCommentReference(i)) {
        return false;
      }
    }
    return true;
  }

  return blank(0, start) && blank(end, text.length);
}

/// Whether a rows section from a tag of [kind] at [steps] would cut a
/// vertical merge (Ruling 13): the tag's paragraph is directly in a cell, and
/// for an opener its row, for a closer the row after it, holds a cell that
/// continues a merge from above.
bool _crossesMerge(List<SiteStep> steps, TagKind kind) {
  if (steps.length < 2) return false;
  final SiteStep step = steps[steps.length - 2];
  if (step is! CellStep) return false;
  final DocxTable table = step.table as DocxTable;
  final int row = kind == TagKind.sectionEnd ? step.row + 1 : step.row;
  if (row >= table.rows.length) return false;
  for (final DocxTableCell cell in table.rows[row].cells) {
    if (cell.properties.verticalMerge == DocxVerticalMerge.continuation) {
      return true;
    }
  }
  return false;
}
