/// Structured warnings about data the DOCX reader or writer had to repair.
///
/// New in jet_office; not ported from Quds. A warning describes a data
/// problem that was repaired instead of failing (decision 0003): characters
/// XML does not allow were removed, or a package declared a part with a
/// content type that was not usable. Warnings aggregate per part and code, so
/// a document with 100,000 dirty runs yields one warning with a count and the
/// first ten locations, not 100,000 objects. A location is a path of steps
/// joined with `/`, each step `name[index]` with a zero-based index among the
/// siblings of that kind: `body/p[12]/r[3]`. A header or footer part starts
/// with its file name: `header1.xml/p[0]`.
library;

import 'dart:collection';

import '../common/locale.dart';
import '../common/warning_aggregator.dart';
import 'read_exception.dart' show displayPart, displayText;
import 'warning_messages.dart';

/// What kind of data problem a [DocxWarning] reports.
enum DocxWarningCode {
  /// Characters XML does not allow (control characters, lone surrogates) were
  /// removed from text.
  invalidCharactersRemoved,

  /// A part had no content type in the package. It was read as the type in
  /// [DocxWarning.detail].
  contentTypeMissing,

  /// The main document part has a content type that is not a Word document
  /// type, given in [DocxWarning.detail]. It was read as a Word document.
  mainPartContentTypeUnexpected,

  /// A paragraph was put in a list through the API (its numbering set) that
  /// the document does not define; [DocxWarning.detail] is the list's id
  /// (`w:numId`). The reference is written as set, and Word shows the
  /// paragraph without a number. A reference read from the file is kept
  /// and never reported.
  numberingNotFound,

  /// A paragraph or a run was given a style through the API (`w:pStyle`,
  /// `w:rStyle`) that the document does not define as a style of that type;
  /// [DocxWarning.detail] is the style's id. The reference is written as
  /// set, and Word shows the text in the default style. A reference read
  /// from the file is kept and never reported.
  styleNotFound,

  /// A document property (core, extended or custom) has a value that cannot
  /// be read as its type, such as a `cp:revision` that is not a number;
  /// [DocxWarning.detail] is the element's name. It reads `null`, and the
  /// element is kept as it is in the file.
  propertyValueInvalid,

  /// A bookmark was given a name through the API that does not follow Word's
  /// rules (40 characters at most, a letter first, then letters, digits and
  /// `_`); it was repaired, and [DocxWarning.detail] is the name as given.
  /// Every save of a document that holds the repaired start reports it. A
  /// name read from a file is kept and never reported.
  bookmarkNameRepaired,

  /// A template tag or merge field names a value the data lacks (a value,
  /// section or picture tag); it stays as written, or is removed when the
  /// fill removes missing values (a picture placeholder always stays), and
  /// [DocxWarning.detail] is the tag as written, such as
  /// `{{musteri.unvan}}`.
  templateValueMissing,

  /// A `{{` in a template is not a tag, or a tag runs across non-text
  /// content; it stays as text and [DocxWarning.detail] is the tag as
  /// written.
  templateTagMalformed,

  /// A section tag of a template does not pair or nest, or its pair stands
  /// where no section can (two inline lists, two containers, a tag paragraph
  /// that is not alone or carries a section break, rows across a vertical
  /// merge or selecting the rows of the section around it), or the content
  /// it would copy or remove holds a section break; the tag was left as
  /// written, its content filled once in the scope around it, and
  /// [DocxWarning.detail] is the tag as written.
  templateSectionMalformed,

  /// A list or a map was given for a value tag, or a picture for a merge
  /// field; the tag or the field stays as written and [DocxWarning.detail]
  /// is the tag or the field instruction as written.
  templateValueNotText,

  /// Something that is not a picture was given for a picture placeholder,
  /// or an image that is not a PNG or a JPEG (or whose size does not read)
  /// for a placeholder or a value tag, or for a value tag a picture whose
  /// side computed from the one given passes 1584 points; the placeholder
  /// picture or the tag stays and [DocxWarning.detail] is the tag as
  /// written.
  templateValueNotPicture,

  /// The number format engine warned about a format code on a tag;
  /// [DocxWarning.detail] is the tag as written, with its code.
  templateFormatWarning,

  /// A `MERGEFIELD` switch is not honoured and was not applied; the field is
  /// filled without it and [DocxWarning.detail] is the field instruction as
  /// written.
  templateSwitchUnsupported,

  /// A `MERGEFIELD` cannot be filled where it stands: the model keeps it as
  /// loose runs, not as a typed field, or it is nested in another field. It
  /// stays as it is; [DocxWarning.detail] is the field instruction as
  /// written.
  templateFieldNotTyped,

  /// A tag, or a picture placeholder's tag, lies inside a tracked change and
  /// was left as written; [DocxWarning.detail] is the tag as written.
  templateTagInRevision,

  /// A tag, or a picture placeholder's tag, lies inside a content control the
  /// model does not type, such as one around a table row or cell, or a tag
  /// crosses the edge of an inline one, and was left as written;
  /// [DocxWarning.detail] is the tag as written.
  templateTagInContentControl,

  /// A tag lies where the model keeps content opaque (footnotes, endnotes,
  /// comments, text boxes, `mc:AlternateContent`, the alt text of a drawing
  /// that is not one picture, such as a chart or an anchor of two graphics),
  /// or is the `w:tag` of a content control of a kind no value fills, such as
  /// a group, or of a picture control that does not show one picture,
  /// and was left as written; [DocxWarning.detail] is the tag as written.
  templateTagNotTyped,

  /// A comment, note reference or bookmark was kept in the first copy of a
  /// repeated section only; [DocxWarning.detail] is the section tag as
  /// written.
  templateRepeatDroppedAnnotation,

  /// Half of an annotation was removed with a section; [DocxWarning.detail]
  /// is the section tag as written.
  templateRemovalDroppedAnnotation,

  /// A limit of the fill (the copies it may make, how deep sections may
  /// nest, the tags it may fill) was reached at a tag or a section: a value
  /// tag, merge field or picture placeholder past the tags it may fill was
  /// left as written; a section was left as written and its content shown
  /// once in the scope around it. [DocxWarning.detail] is the tag or
  /// section tag as written.
  templateLimitExceeded,

  /// A chart drawing cannot be read: its `c:chart` has no `r:id`, or the
  /// relationship it names is missing, external, not of the chart type or
  /// names no part (the drawing is kept as written, as opaque run content);
  /// or its chart part is not a chart, is larger than
  /// `DocxReadLimits.maxChartPartBytes` or holds a number that cannot be read
  /// (the drawing is listed, without a view when the part does not read, and
  /// saved byte for byte). Reported once per drawing; [DocxWarning.detail] is
  /// the drawing's name (`wp:docPr/@name`), or null when it has none.
  chartInvalid,

  /// A chart added or replaced through the API holds a value that is not a
  /// finite number (`NaN`, an infinity); it was left out of the chart part
  /// and of its embedded workbook, and the chart shows a gap there. Every
  /// save of a document that holds the chart reports it, once per chart;
  /// [DocxWarning.detail] is the chart drawing's name.
  chartValueOmitted,

  /// A replaced chart's embedded workbook could not be rewritten in place:
  /// it is missing, linked (outside the file) or cannot be read, or no
  /// series of the chart named a block of one of its sheets. A new embedded
  /// workbook holding the chart's data was written instead, and the old one
  /// stays in the file. Every save of a document that holds the replaced
  /// chart reports it; [DocxWarning.detail] is the chart drawing's name.
  chartDataReplaced,

  /// A content control bound to the document's custom XML was given content;
  /// the binding was removed, or Word would show the bound value again. The
  /// custom XML is not changed. Every save of a document that holds the
  /// control reports it; [DocxWarning.detail] is the control's tag, its title
  /// when it has no tag, or null when it has neither.
  contentControlBindingRemoved,

  /// The value given for a content control that is a list is not one of its
  /// items; the control stays as it is and [DocxWarning.detail] is its tag as
  /// written.
  templateValueNotInList,

  /// A template fill changed a heading a table of contents lists, and the
  /// table's entries could not be made anew
  /// (`DocxTableOfContents.canUpdate`, or a styles or settings part that
  /// cannot be read): they stay as they were. [DocxWarning.detail] is the
  /// instruction of the table's field.
  templateContentsNotUpdated,
}

/// One data problem found while reading or writing a DOCX file, possibly
/// aggregated over many occurrences in one part.
final class DocxWarning {
  DocxWarning._(this._entry);

  /// The aggregated entry that holds the code, part, detail, count and
  /// locations.
  final AggregatedWarning<DocxWarningCode> _entry;

  /// The kind of problem.
  DocxWarningCode get code => _entry.code;

  /// The absolute name of the part the problem is in, such as
  /// `/word/document.xml`.
  String get part => _entry.scope as String;

  /// The parameter of the warning, or null when the code has none.
  ///
  /// [DocxWarningCode.contentTypeMissing] carries the content type the part
  /// was read as; [DocxWarningCode.mainPartContentTypeUnexpected] carries the
  /// content type the package declared; [DocxWarningCode.numberingNotFound]
  /// carries the id of the list; [DocxWarningCode.styleNotFound] carries the
  /// id of the style; [DocxWarningCode.propertyValueInvalid] carries the
  /// name of the property's element; [DocxWarningCode.bookmarkNameRepaired]
  /// carries the name as given; [DocxWarningCode.chartInvalid],
  /// [DocxWarningCode.chartValueOmitted] and
  /// [DocxWarningCode.chartDataReplaced] carry the chart drawing's name;
  /// [DocxWarningCode.contentControlBindingRemoved] carries the control's tag
  /// or title. Every `template` code carries the tag or
  /// field instruction as written in the document, such as
  /// `{{musteri.unvan}}`. A part and code keep at most ten distinct details;
  /// the occurrences past them are counted in a warning whose detail is
  /// null.
  String? get detail => _entry.detail;

  /// How many times the problem occurred in [part].
  int get count => _entry.count;

  /// Paths of the first ten occurrences, in reading order, such as
  /// `body/p[12]/r[3]`.
  ///
  /// Empty for a warning that names no location. An unmodifiable view, the
  /// same object on every call, that shows locations added later.
  List<String> get locations => _entry.locations;

  /// A human-readable description in [locale].
  String message([OfficeLocale locale = OfficeLocale.en]) =>
      formatDocxWarning(this, locale);

  /// The English [message].
  @override
  String toString() => message();
}

/// Whether [w] was given more locations than it keeps, so that its message
/// ends its location list with `…`.
///
/// Not [DocxWarning.count]: one run can lose several characters at one
/// location.
bool locationsTruncated(DocxWarning w) =>
    w._entry.locationsOffered > w._entry.locations.length;

/// Collects warnings while a DOCX file is read or written.
///
/// Warnings aggregate by `(part, code, detail)`. Memory stays bounded: a
/// warning keeps at most ten locations however often it recurs, and a part
/// and code keep at most ten distinct non-null details; later new details
/// aggregate into the warning whose detail is null.
final class DocxWarningCollector {
  final WarningAggregator<DocxWarningCode> _aggregator =
      WarningAggregator<DocxWarningCode>();
  final List<DocxWarning> _warnings = <DocxWarning>[];
  late final List<DocxWarning> _warningsView =
      UnmodifiableListView<DocxWarning>(_warnings);

  /// Records [count] occurrences of [code] in [part], the absolute part name.
  ///
  /// [location] is the path of the occurrence, for codes that have one.
  /// [detail] is the parameter of the code, if it has one. Both [part] and
  /// [detail] may come from the file, so they are cut and cleaned for
  /// display as `DocxReadException.part` is.
  void add(
    DocxWarningCode code, {
    required String part,
    String? location,
    String? detail,
    int count = 1,
  }) {
    final int before = _aggregator.all.length;
    final AggregatedWarning<DocxWarningCode> entry = _aggregator.add(
      code,
      scope: displayPart(part),
      location: location,
      detail: detail == null ? null : displayText(detail),
      count: count,
    );
    // A new entry is appended; an aggregated one is already wrapped.
    if (_aggregator.all.length > before) {
      _warnings.add(DocxWarning._(entry));
    }
  }

  /// The warnings so far, in first-occurrence order. An unmodifiable view,
  /// the same object on every call, that shows warnings added later.
  List<DocxWarning> get warnings => _warningsView;
}
