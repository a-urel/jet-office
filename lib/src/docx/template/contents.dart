/// What a template fill does with the document's tables of contents: whether
/// the fill changed a heading one of them lists, and their entries made anew.
///
/// New in jet_office (decision 0032, plan D8 Rulings 15 to 22);
/// quds_office_engine has neither a template fill nor a table of contents, so
/// this is not ported from Quds.
library;

import '../docx_document.dart';
import '../model/run_content.dart' show DocxFieldMark;
import '../model/styles.dart' show DocxStyles;
import '../model/table_of_contents.dart';
import '../model/table_of_contents_edits.dart';
import '../model/table_of_contents_rebuild.dart';
import '../read_exception.dart';
import '../toc_instruction.dart';
import '../warnings.dart';

/// What a template fill does with the tables of contents of the document when
/// it changes a heading one of them lists: adds one, removes one, or changes
/// its text.
enum DocxContentsUpdate {
  /// Their entries stay as the template has them, and their page numbers too.
  none,

  /// The entries are made anew from the headings, without page numbers, as
  /// `DocxTableOfContents.updateEntries` makes them.
  entries,

  /// As [entries], and Word is asked to update the document's fields when it
  /// opens the file (`DocxDocument.updateFieldsOnOpen`), which gives the
  /// entries their page numbers.
  entriesAndAskWord,
}

/// The contents tables of one fill: made before the fill changes anything, and
/// asked to [finish] after its last change, in the same transaction.
final class ContentsStep {
  ContentsStep._(this._document, this._source, this._askWord)
    : _before = contentsParagraphsIn(_source);

  /// The step for [document] with the option [update], or `null` when there is
  /// nothing to do: the option is [DocxContentsUpdate.none], or the document
  /// has no contents table.
  static ContentsStep? of(DocxDocument document, DocxContentsUpdate update) {
    if (update == DocxContentsUpdate.none) return null;
    final ContentsSource source = contentsSourceOf(document);
    if (contentsFieldsIn(source.blocks, source.maxDepth).isEmpty) return null;
    return ContentsStep._(
      document,
      source,
      update == DocxContentsUpdate.entriesAndAskWord,
    );
  }

  final DocxDocument _document;
  final ContentsSource _source;
  final bool _askWord;

  /// The paragraphs a heading could be among, as they were before the fill.
  /// Which of them are headings is asked of the styles only when the fill
  /// changed one.
  final List<ContentsParagraph> _before;

  /// The `begin` marks of the tables whose entries were made anew.
  final Set<DocxFieldMark> updated = Set<DocxFieldMark>.identity();

  /// Makes the entries of every table anew whose headings the fill changed, at
  /// most [room] entries in all, and calls [warn] for each such table that is
  /// left as it was, with its instruction.
  ///
  /// It throws nothing for a part that cannot be read: the tables then stay.
  void finish({
    required int room,
    required void Function(DocxWarningCode code, String part, String detail)
    warn,
  }) {
    final List<ContentsParagraph> after = contentsParagraphsIn(_source);
    if (_same(_before, after)) return;
    final ContentsIndex index = ContentsIndex(_source);
    final String part = docxPackageOf(_document).mainPart;
    void leave(DocxWarningCode code, Iterable<ContentsField> fields) {
      for (final ContentsField field in fields) {
        warn(code, part, field.instruction.trim());
      }
    }

    final List<ContentsField> all = index.fields();
    if (all.isEmpty) return;
    final DocxStyles styles;
    try {
      styles = _source.styles();
    } on DocxReadException {
      leave(DocxWarningCode.templateContentsNotUpdated, all);
      return;
    }
    final Map<(bool, bool, int, int), bool> changes =
        <(bool, bool, int, int), bool>{};
    bool isChanged(ContentsField field) {
      final TocInstruction toc = parseTocInstruction(field.instruction)!;
      return changes[(
        toc.headingStyles,
        toc.outlineLevels,
        toc.firstLevel,
        toc.lastLevel,
      )] ??= !_same(
        headingsAmong(_before, toc, styles),
        headingsAmong(after, toc, styles),
      );
    }

    final List<ContentsField> changed = all.where(isChanged).toList();
    if (changed.isEmpty) return;
    if (_askWord) {
      // Before any table is written: a part that cannot take the setting
      // leaves them all as they were.
      try {
        _document.updateFieldsOnOpen = true;
      } on DocxReadException {
        leave(DocxWarningCode.templateContentsNotUpdated, changed);
        return;
      }
    }

    // Everything is read before the first table is written, once for all.
    final ContentsHeadings headings = ContentsHeadings(_source, styles);
    final ContentsBookmarks bookmarks;
    try {
      bookmarks = ContentsBookmarks(
        _source,
        used: <String>{
          for (final ContentsField field in all)
            for (final DocxContentsEntry e in index.entriesOf(field.begin))
              ?e.anchor,
        },
      );
    } on DocxReadException {
      leave(DocxWarningCode.templateContentsNotUpdated, changed);
      return;
    }
    final List<ContentsJob> jobs = <ContentsJob>[];
    int left = room;
    for (final ContentsField field in changed) {
      // One that shares a paragraph with the table before it moves when that
      // one is written.
      final bool shares =
          jobs.isNotEmpty &&
          identical(jobs.last.field.blocks.last, field.blocks.first);
      if (shares || !index.canUpdate(field)) {
        leave(DocxWarningCode.templateContentsNotUpdated, <ContentsField>[
          field,
        ]);
        continue;
      }
      final List<ContentsHeading> listed = headings.of(
        parseTocInstruction(field.instruction)!,
      );
      if (listed.length > left) {
        leave(DocxWarningCode.templateLimitExceeded, <ContentsField>[field]);
        continue;
      }
      left -= listed.length;
      jobs.add((field: field, headings: listed));
    }
    if (jobs.isEmpty) return;
    writeContents(_source, jobs, bookmarks);
    updated.addAll(jobs.map((ContentsJob job) => job.field.begin));
  }
}

/// Whether [a] and [b] are the same paragraphs with the same text, in the same
/// order. A paragraph's level is its style's, which a fill does not change.
bool _same(List<ContentsParagraph> a, List<ContentsParagraph> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (!identical(a[i].paragraph, b[i].paragraph) || a[i].text != b[i].text) {
      return false;
    }
  }
  return true;
}
