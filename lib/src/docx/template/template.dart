/// The public face of the DOCX template fill (decisions 0024 to 0026): open
/// a template once, list its tags, and fill it with data as often as needed.
///
/// New in jet_office; quds_office_engine has no template fill, so this is not
/// ported from Quds. It wraps `fill.dart`, which does the work in one
/// transaction of the document's change log.
///
/// @docImport '../read_exception.dart';
library;

import 'dart:typed_data';

import 'package:jet_core/jet_core.dart';

import '../../common/image.dart';
import '../docx_document.dart';
import '../model/run_content.dart' show checkPictureSide;
import '../model/table_of_contents.dart' show DocxTableOfContents;
import '../read_limits.dart';
import '../warnings.dart';
import 'contents.dart';
import 'fill.dart';
import 'tag_scanner.dart';

/// A DOCX template: a document with `{{}}` tags and Word merge fields that is
/// filled with data into new documents.
///
/// The template keeps a copy of its bytes and never changes: each [fill]
/// opens that copy, fills it and saves a new file. A tag is `{{path}}`,
/// `{{path:format}}` or a section; a `MERGEFIELD` is filled from the same
/// data. A picture whose alternative text (or, without a tag there, its
/// name) is one `{{path}}` tag is a placeholder: it keeps its place and box
/// and shows the image the data gives, inline or floating. A `{{path}}` tag
/// in the text whose value is a picture becomes an inline picture. A content
/// control whose `w:tag` is one `{{path}}` or `{{path:format}}` tag is a
/// placeholder too, filled by its kind: text, an item of its list, a date, a
/// check box's state or a picture; it keeps the bare path as its tag. What
/// cannot be filled stays as written and is reported in the result's
/// warnings.
///
/// A value is a `String`, a `num`, a `FormatDecimal`, a `bool`, a
/// `DateTime`, a `Duration`, an `OfficeImage`, a [DocxTemplatePicture] or
/// `null`, or a `List` or a `Map` with `String` keys of such values. A
/// `double` shows as Excel shows that double; exact amounts, such as money,
/// go in as `FormatDecimal`.
///
/// ```dart
/// final DocxTemplate template = DocxTemplate(bytes);
/// final DocxResult result = template.fill(
///   <String, Object?>{
///     'musteri': <String, Object?>{'unvan': 'Acme A.Ş.'},
///     'tutar': FormatDecimal('1234.56'),
///   },
///   options: const DocxTemplateOptions(locale: FormatLocale.trTR),
/// );
/// ```
final class DocxTemplate {
  /// Opens [bytes] once to check them, lists their tags and keeps a copy.
  ///
  /// Throws a [DocxReadException] as [DocxDocument.open] does, or when the
  /// body, a header or a footer part cannot be read, and an [ArgumentError]
  /// when a limit is below 1.
  DocxTemplate(
    Uint8List bytes, {
    DocxReadLimits limits = const DocxReadLimits(),
  }) : _bytes = Uint8List.fromList(bytes),
       _limits = limits {
    _tags = List<DocxTemplateTag>.unmodifiable(
      listTemplateTags(DocxDocument.open(_bytes, limits: limits)).map(_tagOf),
    );
  }

  final Uint8List _bytes;
  final DocxReadLimits _limits;
  late final List<DocxTemplateTag> _tags;

  /// The template's tags in reading order: the body, then each header and
  /// footer. The list is the same for every call and cannot be modified.
  List<DocxTemplateTag> get tags => _tags;

  /// A new document: the template filled with [data], saved.
  ///
  /// The result's warnings are the fill's, then the save's. Throws an
  /// [ArgumentError] when [data] holds a value that is not one of the kinds
  /// [DocxTemplate] lists, or a `List` or `Map` that contains itself, or
  /// when a limit of [options] is below 1; nothing is filled then. Throws a
  /// [DocxReadException] when a part of the copy cannot be read, as
  /// [DocxDocument.open] and [DocxDocument.save] do; the template read its
  /// body, headers and footers when it was made.
  DocxResult fill(
    Map<String, Object?> data, {
    DocxTemplateOptions options = const DocxTemplateOptions(),
  }) {
    final DocxDocument document = DocxDocument.open(_bytes, limits: _limits);
    final List<DocxWarning> fillWarnings = fillDocument(
      document,
      data,
      options: options,
    );
    final DocxResult saved = document.save();
    return newDocxResult(saved.bytes, <DocxWarning>[
      ...fillWarnings,
      ...saved.warnings,
    ]);
  }

  /// Fills [document] in place with [data] as one edit and returns the fill's
  /// warnings.
  ///
  /// Throws an [ArgumentError] for a value that is not one of the kinds
  /// [DocxTemplate] lists, a `List` or `Map` that contains itself or a
  /// limit of [options] below 1, and a [DocxReadException] when the body, a
  /// header or a footer part of [document] cannot be read; either way
  /// [document] is left unchanged.
  static List<DocxWarning> fillDocument(
    DocxDocument document,
    Map<String, Object?> data, {
    DocxTemplateOptions options = const DocxTemplateOptions(),
  }) => fillTemplate(
    document,
    data,
    FillSettings(
      locale: options.locale,
      removeMissing: options.removeMissing,
      maxCopies: options.maxCopies,
      maxSectionDepth: options.maxSectionDepth,
      maxTags: options.maxTags,
      contentsUpdate: options.contentsUpdate,
    ),
  );

  /// The tags of [document] in reading order, without changing it. The list
  /// cannot be modified.
  ///
  /// Throws a [DocxReadException] when the body, a header or a footer part
  /// of [document] cannot be read.
  static List<DocxTemplateTag> tagsOf(DocxDocument document) =>
      List<DocxTemplateTag>.unmodifiable(
        listTemplateTags(document).map(_tagOf),
      );

  static DocxTemplateTag _tagOf(FoundTag t) {
    final DocxTemplateTagKind kind;
    if (t.mergeField) {
      kind = DocxTemplateTagKind.mergeField;
    } else if (t.kind == null) {
      kind = DocxTemplateTagKind.malformed;
    } else if (t.picture) {
      kind = DocxTemplateTagKind.picture;
    } else {
      kind = switch (t.kind!) {
        TagKind.value => DocxTemplateTagKind.value,
        TagKind.section => DocxTemplateTagKind.section,
        TagKind.invertedSection => DocxTemplateTagKind.invertedSection,
        TagKind.sectionEnd => DocxTemplateTagKind.sectionEnd,
        TagKind.current => DocxTemplateTagKind.current,
      };
    }
    final bool named =
        kind != DocxTemplateTagKind.malformed &&
        kind != DocxTemplateTagKind.current &&
        t.path.isNotEmpty;
    return DocxTemplateTag._(
      kind: kind,
      name: named ? t.path.join('.') : null,
      format: t.format,
      text: t.text,
      part: t.part,
      location: t.location,
      problem: t.problem,
      depth: t.depth,
    );
  }
}

/// How a template is filled.
final class DocxTemplateOptions {
  /// Creates options: [locale] for numbers, dates and casing, whether a tag
  /// or merge field the data lacks is removed ([removeMissing]) rather than
  /// left as written, and the limits of one fill ([maxCopies],
  /// [maxSectionDepth], [maxTags]), and what is done with the tables of
  /// contents ([contentsUpdate]).
  ///
  /// A limit below 1 is a programmer error: the fill throws an
  /// [ArgumentError] before anything changes.
  const DocxTemplateOptions({
    this.locale = FormatLocale.enUS,
    this.removeMissing = false,
    this.maxCopies = 100000,
    this.maxSectionDepth = 32,
    this.maxTags = 1000000,
    this.contentsUpdate = DocxContentsUpdate.entriesAndAskWord,
  });

  /// The locale values are shown in, as Excel for Mac shows them.
  final FormatLocale locale;

  /// Whether a tag or merge field whose value is missing is removed. It is
  /// warned about either way. A picture placeholder is never removed: the
  /// picture stays as the template has it. A content control that is a
  /// placeholder is emptied, not removed, and a check box or picture control
  /// stays as it is.
  final bool removeMissing;

  /// How many units the copies of one fill may add, all sections and levels
  /// together, copies of copies included: a unit is a block for a section
  /// over blocks, a table row for one over rows, an inline for one inside a
  /// paragraph, so a list of n items adds (n - 1) times the section's units.
  /// It is checked before a section is copied: a section that would pass it
  /// is not repeated: its tags stay as written, its content shows once, and
  /// the fill warns [DocxWarningCode.templateLimitExceeded].
  ///
  /// The entries the fill writes in tables of contents ([contentsUpdate]) count
  /// as well, after every section: a table whose entries would pass it keeps
  /// those it has, with the same warning.
  final int maxCopies;

  /// How deep sections may nest; a section deeper than this is not expanded,
  /// as [maxCopies] says.
  final int maxSectionDepth;

  /// How many tags, merge fields and placeholders one fill may fill, copies
  /// counted; a content control that is filled counts once, whatever stood in
  /// it. A section whose copies would pass it is not repeated, as [maxCopies]
  /// says, and a tag or merge field past it stays as written, with the same
  /// warning.
  final int maxTags;

  /// What the fill does with the document's tables of contents
  /// ([DocxTableOfContents]).
  ///
  /// A table is touched only when the fill changed the headings it lists: it
  /// added one, removed one, or changed the text of one. Otherwise its entries
  /// and their page numbers stay as the template has them, also when they were
  /// wrong before; [DocxTableOfContents.updateEntries] corrects those. A tag
  /// in an entry is never filled, as the entry is made anew from its heading.
  ///
  /// A table whose entries cannot be made anew stays as it was, and the fill
  /// warns [DocxWarningCode.templateContentsNotUpdated].
  final DocxContentsUpdate contentsUpdate;
}

/// What a tag of a template is.
enum DocxTemplateTagKind {
  /// `{{path}}` or `{{path:format}}`: a value, in the text or as the `w:tag`
  /// of a content control.
  value,

  /// `{{#path}}`: the start of a section.
  section,

  /// `{{^path}}`: the start of an inverted section.
  invertedSection,

  /// `{{/path}}`: the end of a section.
  sectionEnd,

  /// `{{.}}`: the current item of a section.
  current,

  /// A Word `MERGEFIELD`.
  mergeField,

  /// Braces that do not form a tag.
  malformed,

  /// A picture placeholder: a picture whose alternative text (or name) is
  /// one `{{path}}` tag, or a picture content control whose `w:tag` is one,
  /// filled with an image.
  picture,
}

/// How an image fills the box of a picture placeholder.
enum DocxTemplatePictureFit {
  /// The image keeps its proportions and is as large as the box allows; the
  /// box's other side is left short.
  keepRatio,

  /// The image takes the box's width and height exactly, whatever its
  /// proportions.
  stretch,
}

/// A picture to put into a template, with how to size and describe it.
///
/// A bare `OfficeImage` in the data means `DocxTemplatePicture(image)`. For
/// a picture placed by a text tag, [widthPt] and [heightPt] give its size as
/// they do for `addPicture` (one side alone keeps the image's proportions;
/// none takes the image's own size at 96 pixels to the inch, scaled down to
/// fit 1584 points). For a placeholder picture the template's box decides
/// the size, and [widthPt] and [heightPt] are not used; [fit] says how the
/// image fills the box.
///
/// The sizes are checked as `addPicture` checks them, but the image is not
/// read here: an image that is not a PNG or a JPEG, or whose size does not
/// read, is found when the template is filled, which leaves the placeholder
/// or the tag as written and warns
/// [DocxWarningCode.templateValueNotPicture].
final class DocxTemplatePicture {
  /// Creates a picture of [image].
  ///
  /// Throws [RangeError] when [widthPt] or [heightPt] is not finite, not
  /// above 0, or above 1584 points.
  DocxTemplatePicture(
    this.image, {
    double? widthPt,
    double? heightPt,
    this.fit = DocxTemplatePictureFit.keepRatio,
    this.description,
  }) : widthPt = widthPt == null ? null : checkPictureSide(widthPt, 'widthPt'),
       heightPt = heightPt == null
           ? null
           : checkPictureSide(heightPt, 'heightPt');

  /// The image, a PNG or a JPEG.
  final OfficeImage image;

  /// The width in points of a picture placed by a text tag; `null` takes it
  /// from the height or the image.
  final double? widthPt;

  /// The height in points of a picture placed by a text tag; `null` takes it
  /// from the width or the image.
  final double? heightPt;

  /// How the image fills a placeholder's box; not used for a picture placed
  /// by a text tag.
  final DocxTemplatePictureFit fit;

  /// The alternative text of the filled picture; `null` gives it none.
  /// Characters XML forbids are removed from it, and the fill warns
  /// [DocxWarningCode.invalidCharactersRemoved].
  final String? description;
}

/// A tag or merge field of a template, as [DocxTemplate.tags] lists it.
final class DocxTemplateTag {
  const DocxTemplateTag._({
    required this.kind,
    required this.name,
    required this.format,
    required this.text,
    required this.part,
    required this.location,
    required this.problem,
    required this.depth,
  });

  /// What the tag is.
  final DocxTemplateTagKind kind;

  /// The tag's path joined by `.`, or the merge field's name as written;
  /// `null` for a malformed tag and for the current item (a picture
  /// placeholder of `{{.}}` too).
  final String? name;

  /// The tag's format code, or the merge field's number or date picture as a
  /// format code; `null` when it has none, and always for a picture
  /// placeholder.
  final String? format;

  /// The tag or the field instruction as written; for a picture placeholder,
  /// its alternative text (or name), and for a content control its `w:tag`,
  /// without the spaces and line breaks around it.
  final String text;

  /// The absolute name of the part it is in, such as `/word/document.xml`.
  final String part;

  /// The path of its paragraph, such as `body/tbl[0]/tr[1]/tc[0]/p[0]`, or of
  /// the content control among the blocks that it is the tag of, `body/sdt[0]`;
  /// `null` in a footnotes, endnotes or comments part.
  final String? location;

  /// The warning a fill raises for the tag's form, or `null` for a tag a
  /// fill can fill (it may still warn for the data it gets): a section tag
  /// that does not pair into a well-formed section has
  /// [DocxWarningCode.templateSectionMalformed].
  final DocxWarningCode? problem;

  /// How many well-formed sections are around it in its story; a section's
  /// own tags count the sections outside it.
  final int depth;
}
