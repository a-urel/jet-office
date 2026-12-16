/// Fills every document of a directory with `DocxTemplate`, so that CI can
/// validate what the template fill saves (decision 0024, T1 and T2).
///
/// ```bash
/// dart run tool/fill_docx.dart build/fixtures build/filled-docx-fixtures
/// ```
///
/// For every `*.docx` in the first directory (a Word lock file, `~$name`, is
/// skipped) it opens the bytes with `DocxTemplate`, lists its tags
/// (`DocxTemplate.tags`) and fills it with [fillDocxData], the fixed Turkish
/// data (`firma.unvan`, `firma.adres`, `tarih`, `musteri.ad`, `tutar`,
/// `miktar`, the merge field keys `Ad`, `Müşteri Adı` and `Tarih`, and for
/// sections `kalemler`, `odendi`, `notlar`, `iskonto` and `gruplar`, and for
/// content controls `durum`, `onay` and `gorevler`), in the locale `FormatLocale.trTR`. It writes the result to `<outDir>/<name>.docx`
/// and reads it back with `DocxDocument`:
///
/// * no fillable tag (a value tag the fill can fill, `problem` `null`, in the
///   body, a header or a footer, outside every section) whose name the data
///   has is left: none is listed by `DocxTemplate.tagsOf` in the saved file,
///   and its text is in no paragraph of its part, unless a tag the fill
///   cannot fill there has the same text;
/// * every fillable value tag and merge field outside every section whose
///   name the data lacks is still there, its text in its part (a merge field
///   listed again), and the fill warned `templateValueMissing` with the
///   tag's text, or, in a part with more missing names than the warning
///   collector keeps details for (ten per part and code), with no detail:
///   the collector folds the rest into that warning;
/// * a section tag outside every section follows the same rule by its name:
///   named, it is gone from its part; missing, it stays and its opening tag
///   was warned;
/// * a tag inside a section (`depth` above 0: a value tag, a section tag or a
///   merge field the fill can fill) is checked by the fill's warnings, as its
///   scope is the section's item: warned `templateValueMissing`, it stays in
///   its part; warned anything else, it is not checked; otherwise it is gone,
///   unless a tag the fill cannot fill there has the same text, or its part's
///   missing names were folded into a warning without detail (it may be one
///   of them);
/// * no `MERGEFIELD` is left whose name the data has;
/// * a content control whose `w:tag` is a value tag (decision 0030, point 7)
///   is a tag by the rules above, looked for in the list of the saved file's
///   tags, as no paragraph shows it: named by the data and not warned, it is
///   gone from the list; warned `templateValueNotInList`,
///   `templateValueNotText` or `templateLimitExceeded`, it may stay. A tag
///   that also stands in the content of such a control is not checked, as it
///   goes with the old content when the control is filled;
/// * a picture placeholder (an inline or anchored picture whose alt text is
///   a value tag, `DocxTemplateTagKind.picture`) is checked by the fill's
///   warnings, as a section tag is: one the fill warned (`templateValueMissing`,
///   `templateValueNotPicture`, `templateLimitExceeded` or
///   `templateTagMalformed` with its alt text) is still there, its alt text
///   unchanged; so is one whose value is `null`, unwarned; one whose name the
///   data lacks was warned `templateValueMissing`; every other one outside
///   every section is gone (no placeholder of its alt text is left beyond
///   those kept) and its part shows the data's image (`DocxPicture.image`,
///   or for an anchored placeholder the media its `wp:anchor` names);
///   inside a section, one warned missing stays and one never warned is
///   gone;
/// * a value tag whose value is a picture is gone from the text, as any
///   filled tag, and its part shows the value's image;
/// * `comparePackages` (`tool/src/part_compare.dart`) finds differences only
///   in the main part and in the header and footer parts that held a tag
///   the fill fills (a fillable one whose name the data has, or one inside a
///   section; a tag it cannot fill, such as one in a tracked insertion,
///   allows nothing), and, for the pictures the fill places (decision 0026,
///   point 5): new parts under `word/media/`; the relationships part of such
///   a changed story, which may only gain relationships of the image type
///   to `media/`; and `[Content_Types].xml`, which may only gain a `Default`
///   for `png` or `jpeg` (`image/png`, `image/jpeg`) when a media part of
///   that extension was added; and, for the charts a section copies (C3,
///   decision 0028, ruling 10), each copy's new `word/charts/chart{n}.xml`
///   that a changed story's new chart relationship names, its relationships
///   part and the new parts those relationships name (the copy's embedded
///   workbook, chart style and colour parts), their `Override`s and the
///   `Default` for `xlsx`. Nothing else may change: no media or chart part
///   that was there, no comments part (copies share them), no other part.
///   When the fill changed a heading of a table of contents (D8) the
///   settings part may also gain or lose `w:updateFields`, and the styles part
///   may gain styles, both keeping everything else as it was;
/// * the entries of every table of contents the library can update are the
///   headings of the filled document, so making them anew changes nothing. A
///   table the fill warned about (`templateContentsNotUpdated`, or
///   `templateLimitExceeded` with its instruction) may be behind, and so may
///   one whose headings the fill did not change;
/// * the saved story parts write no drawing, revision or content control id
///   more often than the input did (`duplicateIds`, `tool/src/docx_ids.dart`);
/// * and `fill({})`, data that names nothing, gives the input back:
///   `comparePackages` finds no difference at all.
///
/// Each problem is printed as `<file>: <problem>`. The exit code is 1 on any
/// problem (a file that cannot be read is one), 2 when the arguments are
/// unusable or the input directory holds no `.docx`, and 0 otherwise, as
/// `tool/edit_docx.dart` does. The fill's warnings are not problems.
///
/// CI runs it on the DOCX fixtures and on the owner's Word files, and
/// validates both output directories with `tool/ooxml_validate`.
///
/// Not ported from Quds; written for jet_office.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show docxPackageOf, storyPartNameOf;

import '../test/support/read_xlsx.dart';
import 'src/anchored_images.dart';
import 'src/docx_ids.dart';
import 'src/fill_data.dart';
import 'src/part_compare.dart';

export 'src/fill_data.dart' show dataHasPath, fillDocxData;

void main(List<String> args) {
  exitCode = runFillDocx(args, out: stdout, err: stderr);
}

/// The options of every fill: Turkish values, missing tags left as written.
const DocxTemplateOptions fillDocxOptions = DocxTemplateOptions(
  locale: FormatLocale.trTR,
);

/// Runs the tool on [args] (`<inDir> <outDir>`), writing problems to [out]
/// and usage problems to [err], and returns the exit code.
///
/// [corruptForTest], when given, changes the filled bytes of the file it is
/// called with before they are written and checked; the tests use it to
/// prove that the checks fail. [dataForTest], when given, is the data of
/// every fill in place of [fillDocxData], for values the fixed data has not
/// (a `null` picture, say); the checks read it as they read the fixed data.
int runFillDocx(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  Uint8List Function(String name, Uint8List saved)? corruptForTest,
  Map<String, Object?> Function()? dataForTest,
}) {
  if (args.length != 2) {
    err.writeln('Usage: dart run tool/fill_docx.dart <inDir> <outDir>');
    return 2;
  }
  final Directory input = Directory(args[0]);
  if (!input.existsSync()) {
    err.writeln('No such directory: ${input.path}');
    return 2;
  }
  final List<File> files = input.listSync().whereType<File>().where((File f) {
    final String name = f.uri.pathSegments.last;
    return name.endsWith('.docx') && !name.startsWith(r'~$');
  }).toList()..sort((File a, File b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    err.writeln('Nothing to fill: no .docx in ${input.path}.');
    return 2;
  }
  final Directory output = Directory(args[1])..createSync(recursive: true);
  int failed = 0;
  for (final File file in files) {
    final String name = file.uri.pathSegments.last;
    final List<String> problems = _fill(
      file,
      output,
      name,
      corruptForTest,
      dataForTest ?? fillDocxData,
    );
    for (final String line in problems) {
      out.writeln('$name: $line');
    }
    if (problems.isNotEmpty) failed++;
  }
  out.writeln(
    failed == 0
        ? 'All ${files.length} documents filled.'
        : '$failed of ${files.length} documents failed.',
  );
  return failed == 0 ? 0 : 1;
}

/// Fills [file], writes the result to [output], and returns the problems.
List<String> _fill(
  File file,
  Directory output,
  String name,
  Uint8List Function(String name, Uint8List saved)? corruptForTest,
  Map<String, Object?> Function() dataOf,
) {
  final Uint8List input = file.readAsBytesSync();
  final Map<String, Object?> data = dataOf();
  final DocxTemplate template;
  final DocxResult result;
  final DocxResult empty;
  try {
    template = DocxTemplate(input);
    result = template.fill(data, options: fillDocxOptions);
    empty = template.fill(<String, Object?>{}, options: fillDocxOptions);
  } on Object catch (e) {
    return <String>['filling failed: $e'];
  }
  final Uint8List saved = corruptForTest == null
      ? result.bytes
      : corruptForTest(name, result.bytes);
  File('${output.path}/$name').writeAsBytesSync(saved);
  final List<String> problems = <String>[
    for (final String d in comparePackages(input, empty.bytes))
      'fill({}) changed the document: $d',
  ];
  final DocxDocument doc;
  final Map<String, List<String>> texts;
  final List<DocxTemplateTag> left;
  final String mainPart;
  try {
    doc = DocxDocument.open(saved);
    mainPart = docxPackageOf(doc).mainPart;
    texts = _partTexts(doc, mainPart);
    left = DocxTemplate.tagsOf(doc);
  } on Object catch (e) {
    return <String>[...problems, 'reading the filled file failed: $e'];
  }
  final Map<String, List<String>> inControls;
  try {
    inControls = _controlTexts(DocxDocument.open(input));
  } on Object catch (e) {
    return <String>[...problems, 'reading the template failed: $e'];
  }
  // The tags to check: not those that may go with a filled control's content.
  final List<DocxTemplateTag> checked = <DocxTemplateTag>[
    for (final DocxTemplateTag t in template.tags)
      if (!(inControls[t.part] ?? const <String>[]).any(
        (String text) => text.contains(t.text),
      ))
        t,
  ];
  problems.addAll(_tagProblems(checked, left, texts, result, data));
  problems.addAll(
    _pictureProblems(
      checked,
      left,
      _partImages(doc, mainPart, saved),
      result,
      data,
    ),
  );
  final List<DocxTableOfContents> tables = doc.body.tablesOfContents;
  final bool contentsChanged;
  try {
    final DocxDocument before = DocxDocument.open(input);
    contentsChanged =
        _contentsWarned(result).isNotEmpty ||
        '${_entriesOf(before.body.tablesOfContents)}' !=
            '${_entriesOf(tables)}';
    problems.addAll(
      _contentsProblems(before, DocxDocument.open(saved), result),
    );
  } on Object catch (e) {
    return <String>[...problems, 'reading the contents tables failed: $e'];
  }
  problems.addAll(
    _partProblems(
      input,
      saved,
      template.tags,
      mainPart,
      data,
      contentsChanged: contentsChanged,
    ),
  );
  problems.addAll(duplicateIds(saved, template: input));
  return problems;
}

/// What each entry of each of [tables] holds.
List<List<(int?, String, String?, String?)>> _entriesOf(
  List<DocxTableOfContents> tables,
) => <List<(int?, String, String?, String?)>>[
  for (final DocxTableOfContents t in tables)
    <(int?, String, String?, String?)>[
      for (final DocxContentsEntry e in t.entries)
        (e.level, e.text, e.anchor, e.pageText),
    ],
];

/// The instructions of the contents tables the fill of [result] left as they
/// were though their headings changed. It asks Word to update these too.
Set<String> _contentsWarned(DocxResult result) => <String>{
  for (final DocxWarning w in result.warnings)
    if (w.code == DocxWarningCode.templateContentsNotUpdated ||
        (w.code == DocxWarningCode.templateLimitExceeded &&
            (w.detail?.startsWith('TOC') ?? false)))
      ?w.detail,
};

/// The problems of the contents tables of [after], the filled document, whose
/// template is [before]: one whose entries are not its headings, unless
/// [result] warned about it or the fill changed none of them. Both documents
/// are for this alone: it makes their entries anew.
List<String> _contentsProblems(
  DocxDocument before,
  DocxDocument after,
  DocxResult result,
) {
  final Set<String> warned = _contentsWarned(result);
  final List<DocxTableOfContents> old = before.body.tablesOfContents;
  final List<DocxTableOfContents> tables = after.body.tablesOfContents;
  // The entries a table gets, as (level, text): what its headings are.
  List<(int?, String)> headings(DocxTableOfContents t) => <(int?, String)>[
    for (final DocxContentsEntry e in t.entries) (e.level, e.text),
  ];
  final List<String> problems = <String>[];
  for (final (int i, DocxTableOfContents t) in tables.indexed) {
    if (!t.canUpdate || warned.contains(t.instruction)) continue;
    final String had = '${headings(t)}';
    if (!t.updateEntries() || '${headings(t)}' == had) continue;
    if (old.length == tables.length && old[i].canUpdate) {
      old[i].updateEntries();
      if ('${headings(old[i])}' == '${headings(t)}') continue;
    }
    problems.add(
      'the entries of the contents table ${t.instruction} are not its '
      'headings: $had for ${headings(t)}',
    );
  }
  return problems;
}

/// Whether [data] has the value [tag] names: a value tag's or a section
/// tag's path, or a merge field's whole name.
bool _named(DocxTemplateTag tag, Map<String, Object?> data) {
  final String? name = tag.name;
  if (name == null) return false;
  return switch (tag.kind) {
    DocxTemplateTagKind.mergeField => data.containsKey(name),
    DocxTemplateTagKind.value ||
    DocxTemplateTagKind.section ||
    DocxTemplateTagKind.invertedSection ||
    DocxTemplateTagKind.sectionEnd => dataHasPath(data, name),
    _ => false,
  };
}

/// Whether [tag] is a section tag: `{{#a}}`, `{{^a}}` or `{{/a}}`.
bool _section(DocxTemplateTag tag) =>
    tag.kind == DocxTemplateTagKind.section ||
    tag.kind == DocxTemplateTagKind.invertedSection ||
    tag.kind == DocxTemplateTagKind.sectionEnd;

/// Whether the fill can fill [tag]: a value tag or merge field of the body,
/// a header or a footer whose form raises no warning, outside every section.
bool _fillable(DocxTemplateTag tag) =>
    tag.problem == null &&
    tag.location != null &&
    tag.depth == 0 &&
    (tag.kind == DocxTemplateTagKind.value ||
        tag.kind == DocxTemplateTagKind.mergeField);

/// Whether the fill fills [tag] in a scope the data alone does not decide: a
/// well-formed tag of a story inside a section (a value tag, `{{.}}`, a
/// section tag or a merge field), or a well-formed section tag.
bool _scoped(DocxTemplateTag tag) =>
    tag.problem == null &&
    tag.location != null &&
    tag.kind != DocxTemplateTagKind.malformed &&
    tag.kind != DocxTemplateTagKind.picture &&
    (tag.depth > 0 || _section(tag));

/// Whether [tag] is a picture placeholder the fill may fill: well formed,
/// in the body, a header or a footer.
bool _placeholder(DocxTemplateTag tag) =>
    tag.kind == DocxTemplateTagKind.picture &&
    tag.problem == null &&
    tag.location != null;

/// The value at [name], a tag's path joined by `.`, in [data]; call it only
/// when [dataHasPath] is true.
Object? _valueAt(Map<String, Object?> data, String name) {
  Object? current = data;
  for (final String segment in name.split('.')) {
    current = (current! as Map<Object?, Object?>)[segment];
  }
  return current;
}

/// The image bytes [value] shows as a picture value, or `null` when it is
/// none.
List<int>? _imageOf(Object? value) => switch (value) {
  DocxTemplatePicture() => value.image.bytes,
  OfficeImage() => value.bytes,
  _ => null,
};

/// Whether the bytes [a] and [b] are equal.
bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The warning codes that keep a placeholder as the template has it.
const Set<DocxWarningCode> _keepingCodes = <DocxWarningCode>{
  DocxWarningCode.templateValueMissing,
  DocxWarningCode.templateValueNotPicture,
  DocxWarningCode.templateLimitExceeded,
  DocxWarningCode.templateTagMalformed,
};

/// The warning codes that keep a tag the data names as the template has it.
const Set<DocxWarningCode> _unfilledCodes = <DocxWarningCode>{
  DocxWarningCode.templateValueNotInList,
  DocxWarningCode.templateValueNotText,
  DocxWarningCode.templateLimitExceeded,
};

/// The problems of the tags: [before] the template's, [left] the filled
/// file's, [texts] its paragraphs' text per part.
List<String> _tagProblems(
  List<DocxTemplateTag> before,
  List<DocxTemplateTag> left,
  Map<String, List<String>> texts,
  DocxResult result,
  Map<String, Object?> data,
) {
  final List<String> problems = <String>[];
  // The parts whose missing names passed the ten distinct details a warning
  // keeps: the rest are in one warning whose detail is null.
  final Set<String> folded = <String>{
    for (final DocxWarning w in result.warnings)
      if (w.code == DocxWarningCode.templateValueMissing && w.detail == null)
        w.part,
  };
  // In the text of its part, or listed there: a control placeholder's tag and
  // a merge field are in no paragraph's text.
  bool present(DocxTemplateTag tag) =>
      left.any(
        (DocxTemplateTag t) => t.part == tag.part && t.text == tag.text,
      ) ||
      (tag.kind != DocxTemplateTagKind.mergeField &&
          (texts[tag.part] ?? const <String>[]).any(
            (String text) => text.contains(tag.text),
          ));
  final Set<String> unfilled = <String>{
    for (final DocxWarning w in result.warnings)
      if (_unfilledCodes.contains(w.code)) ?w.detail,
  };
  // A tag the fill cannot fill keeps its text, which may be a filled one's.
  // Outside every section, a tag the data does not name keeps it too.
  final Set<(String, String)> kept = <(String, String)>{
    for (final DocxTemplateTag t in before)
      // A placeholder's alt text is in no paragraph's text: it keeps none.
      if (t.kind != DocxTemplateTagKind.picture &&
          (t.problem != null ||
              t.location == null ||
              t.kind == DocxTemplateTagKind.malformed ||
              (t.depth == 0 &&
                  (t.kind == DocxTemplateTagKind.current || !_named(t, data)))))
        (t.part, t.text),
  };
  for (final DocxTemplateTag tag in before) {
    if (!_fillable(tag)) continue;
    if (_named(tag, data)) {
      if (tag.kind == DocxTemplateTagKind.value &&
          !kept.contains((tag.part, tag.text)) &&
          !unfilled.contains(tag.text) &&
          present(tag)) {
        problems.add('${tag.text} in ${tag.part} was not filled');
      }
    } else {
      final bool warned =
          folded.contains(tag.part) ||
          result.warnings.any(
            (DocxWarning w) =>
                w.code == DocxWarningCode.templateValueMissing &&
                w.detail == tag.text,
          );
      if (!warned) problems.add('${tag.text} is missing but was not warned');
      if (!present(tag)) {
        problems.add('${tag.text} is missing but is gone from ${tag.part}');
      }
    }
  }
  // Sections and the tags inside them: by the fill's warnings and names.
  final Set<String> missing = <String>{
    for (final DocxWarning w in result.warnings)
      if (w.code == DocxWarningCode.templateValueMissing) ?w.detail,
  };
  final Set<String> warned = <String>{
    for (final DocxWarning w in result.warnings) ?w.detail,
  };
  for (final DocxTemplateTag tag in before) {
    if (!_scoped(tag) || kept.contains((tag.part, tag.text))) continue;
    final bool isLeft = present(tag);
    if (tag.depth == 0) {
      // A section tag outside every section: by its name, as T1 checks.
      if (_named(tag, data)) {
        if (isLeft && !warned.contains(tag.text)) {
          problems.add('${tag.text} in ${tag.part} was not filled');
        }
      } else {
        if (tag.kind != DocxTemplateTagKind.sectionEnd &&
            !missing.contains(tag.text) &&
            !folded.contains(tag.part)) {
          problems.add('${tag.text} is missing but was not warned');
        }
        if (!isLeft) {
          problems.add('${tag.text} is missing but is gone from ${tag.part}');
        }
      }
    } else if (missing.contains(tag.text)) {
      if (!isLeft) {
        problems.add('${tag.text} was warned missing but is gone');
      }
    } else if (!warned.contains(tag.text) &&
        isLeft &&
        // In a part whose missing names were folded into a warning without
        // detail, a tag left may be one of them: not checked.
        !folded.contains(tag.part)) {
      problems.add('${tag.text} in a section in ${tag.part} was not filled');
    }
  }
  for (final DocxTemplateTag tag in left) {
    if (!_named(tag, data) || tag.problem != null || tag.depth > 0) continue;
    if (tag.kind == DocxTemplateTagKind.mergeField) {
      problems.add('a MERGEFIELD the data has is left: ${tag.text.trim()}');
    } else if (tag.kind == DocxTemplateTagKind.value &&
        !unfilled.contains(tag.text) &&
        !kept.contains((tag.part, tag.text))) {
      problems.add('a tag the data has is left: ${tag.text} in ${tag.part}');
    }
  }
  return problems;
}

/// The problems of the placeholders and of the text tags whose value is a
/// picture: [before] the template's tags, [left] the filled file's, [images]
/// the image bytes each part's pictures show.
List<String> _pictureProblems(
  List<DocxTemplateTag> before,
  List<DocxTemplateTag> left,
  Map<String, List<List<int>>> images,
  DocxResult result,
  Map<String, Object?> data,
) {
  final List<String> problems = <String>[];
  final Set<String> folded = <String>{
    for (final DocxWarning w in result.warnings)
      if (w.code == DocxWarningCode.templateValueMissing && w.detail == null)
        w.part,
  };
  bool warned(Set<DocxWarningCode> codes, String text) => result.warnings.any(
    (DocxWarning w) => codes.contains(w.code) && w.detail == text,
  );
  bool shows(String part, List<int> bytes) =>
      (images[part] ?? const <List<int>>[]).any(
        (List<int> b) => _sameBytes(b, bytes),
      );
  int leftOf((String, String) key) => left
      .where(
        (DocxTemplateTag t) =>
            t.kind == DocxTemplateTagKind.picture && (t.part, t.text) == key,
      )
      .length;
  // An alt text a placeholder inside a section (or a `{{.}}` outside one)
  // has: copies make how many are left unknowable, so it is not counted.
  final Set<(String, String)> uncounted = <(String, String)>{};
  // How many placeholders of each alt text must be left.
  final Map<(String, String), int> kept = <(String, String), int>{};
  void keep((String, String) key) => kept[key] = (kept[key] ?? 0) + 1;
  for (final DocxTemplateTag tag in before) {
    if (tag.kind != DocxTemplateTagKind.picture) continue;
    final (String, String) key = (tag.part, tag.text);
    final String? name = tag.name;
    if (!_placeholder(tag)) {
      // One the fill cannot fill (in a tracked insertion, say) stays.
      keep(key);
    } else if (tag.depth > 0 || name == null) {
      uncounted.add(key);
      final bool present = leftOf(key) > 0;
      if (warned(const <DocxWarningCode>{
        DocxWarningCode.templateValueMissing,
      }, tag.text)) {
        if (!present) {
          problems.add(
            'the placeholder ${tag.text} was warned missing but is gone '
            'from ${tag.part}',
          );
        }
      } else if (present &&
          !folded.contains(tag.part) &&
          !result.warnings.any((DocxWarning w) => w.detail == tag.text)) {
        problems.add(
          'the placeholder ${tag.text} in a section in ${tag.part} was not '
          'filled',
        );
      }
    } else if (!dataHasPath(data, name)) {
      keep(key);
      if (!folded.contains(tag.part) &&
          !warned(const <DocxWarningCode>{
            DocxWarningCode.templateValueMissing,
          }, tag.text)) {
        problems.add(
          'the placeholder ${tag.text} is missing but was not warned',
        );
      }
    } else {
      final Object? value = _valueAt(data, name);
      if (value == null || warned(_keepingCodes, tag.text)) {
        keep(key);
        continue;
      }
      kept[key] ??= 0;
      final List<int>? bytes = _imageOf(value);
      if (bytes == null) {
        problems.add(
          'the placeholder ${tag.text} has no picture value but was not '
          'warned',
        );
      } else if (!shows(tag.part, bytes)) {
        problems.add(
          'the placeholder ${tag.text} in ${tag.part} does not show the '
          "data's image",
        );
      }
    }
  }
  for (final MapEntry<(String, String), int> entry in kept.entries) {
    if (uncounted.contains(entry.key)) continue;
    final int count = leftOf(entry.key);
    final (String part, String text) = entry.key;
    if (count > entry.value) {
      problems.add('the placeholder $text in $part was not filled');
    } else if (count < entry.value) {
      problems.add('the placeholder $text in $part was kept but is gone');
    }
  }
  // A value tag whose value is a picture: gone from the text (checked with
  // the other tags) and its picture in its part.
  for (final DocxTemplateTag tag in before) {
    final String? name = tag.name;
    if (!_fillable(tag) ||
        tag.kind != DocxTemplateTagKind.value ||
        name == null ||
        !dataHasPath(data, name)) {
      continue;
    }
    final List<int>? bytes = _imageOf(_valueAt(data, name));
    if (bytes == null ||
        warned(const <DocxWarningCode>{
          DocxWarningCode.templateValueNotPicture,
          // A control that is no picture control shows no picture.
          DocxWarningCode.templateValueNotText,
        }, tag.text)) {
      continue;
    }
    if (!shows(tag.part, bytes)) {
      problems.add('${tag.text} in ${tag.part} shows no picture of its value');
    }
  }
  return problems;
}

/// The problems of the parts: `comparePackages` of [input] and [saved] may
/// find differences only in [mainPart] and in the parts of [tags] the fill
/// fills: fillable ones whose name the data has, the tags inside sections
/// and the placeholders it may fill. For the pictures it places, new media
/// parts, the relationships of those story parts gaining image
/// relationships only, and `[Content_Types].xml` gaining only a `Default`
/// for an added media part's `png` or `jpeg`.
List<String> _partProblems(
  Uint8List input,
  Uint8List saved,
  List<DocxTemplateTag> tags,
  String mainPart,
  Map<String, Object?> data, {
  required bool contentsChanged,
}) {
  String entry(String part) => part.startsWith('/') ? part.substring(1) : part;
  final Set<String> allowed = <String>{
    entry(mainPart),
    for (final DocxTemplateTag t in tags)
      if ((_fillable(t) || _scoped(t)) && (_named(t, data) || t.depth > 0))
        entry(t.part),
    for (final DocxTemplateTag t in tags)
      if (_placeholder(t) &&
          (t.depth > 0 || t.name == null || dataHasPath(data, t.name!)))
        entry(t.part),
  };
  final List<String> differences = comparePackages(input, saved);
  // The extensions of the media parts the fill added.
  final Set<String> addedMedia = <String>{
    for (final String d in differences)
      if (_partOf(d).startsWith('word/media/') &&
          d.endsWith(': added to the actual package'))
        _partOf(d).split('.').last.toLowerCase(),
  };
  final List<String> problems = <String>[];
  Map<String, Uint8List>? inParts;
  Map<String, Uint8List>? outParts;
  // The chart parts the fill added for copied charts (C3, decision 0028),
  // and the parts their relationships name: each copy's own chart part, its
  // relationships part and the copies of its embedded workbook and its
  // style and colour parts.
  final Set<String> addedCharts = <String>{
    for (final String d in differences)
      if (_chartPart.hasMatch(_partOf(d)) &&
          d.endsWith(': added to the actual package'))
        _partOf(d),
  };
  final Set<String> addedChartTargets = <String>{};
  if (addedCharts.isNotEmpty) {
    outParts ??= readXlsxBytes(saved);
    // Only a chart part a story of the filled document names is a copy's.
    final Set<String> named = <String>{
      for (final MapEntry<String, Uint8List> e in outParts.entries)
        if (_storyOfRels(e.key) case final String story?)
          if (story.startsWith('word/') && !story.startsWith('word/charts/'))
            for (final Map<String, String> r in _elements(
              utf8.decode(e.value),
              'Relationship',
            ))
              if (r['Type'] == _chartRelType && r['TargetMode'] != 'External')
                _resolve(story, r['Target'] ?? ''),
    };
    addedCharts.retainWhere(named.contains);
    for (final String chart in addedCharts) {
      final String rels = _relsOf(chart);
      addedChartTargets.add(rels);
      final Uint8List? bytes = outParts[rels];
      if (bytes == null) continue;
      for (final Map<String, String> r in _elements(
        utf8.decode(bytes),
        'Relationship',
      )) {
        if (r['TargetMode'] == 'External') continue;
        addedChartTargets.add(_resolve(chart, r['Target'] ?? ''));
      }
    }
  }
  for (final String d in differences) {
    final String part = _partOf(d);
    if (allowed.contains(part)) continue;
    if (part.startsWith('word/media/') &&
        d.endsWith(': added to the actual package')) {
      continue;
    }
    if ((addedCharts.contains(part) || addedChartTargets.contains(part)) &&
        d.endsWith(': added to the actual package')) {
      continue;
    }
    if (contentsChanged &&
        (part == 'word/settings.xml' || part == 'word/styles.xml')) {
      inParts ??= readXlsxBytes(input);
      outParts ??= readXlsxBytes(saved);
      if (_contentsPartKept(inParts[part], outParts[part])) continue;
    }
    final String? story = _storyOfRels(part);
    if (story != null && allowed.contains(story)) {
      inParts ??= readXlsxBytes(input);
      outParts ??= readXlsxBytes(saved);
      final List<String> gained = _relsProblems(
        inParts[part],
        outParts[part],
        story: story,
        addedCharts: addedCharts,
      );
      problems.addAll(<String>[for (final String g in gained) '$part: $g']);
      continue;
    }
    if (part == '[Content_Types].xml') {
      inParts ??= readXlsxBytes(input);
      outParts ??= readXlsxBytes(saved);
      problems.addAll(<String>[
        for (final String g in _contentTypeProblems(
          inParts[part],
          outParts[part],
          addedMedia,
          addedParts: <String>{...addedCharts, ...addedChartTargets},
        ))
          '$part: $g',
      ]);
      continue;
    }
    problems.add('a part outside the allowed set: $d');
  }
  return problems;
}

/// Whether the settings or styles part [after] is [before] but for what a table
/// of contents needs: `w:updateFields`, and styles [before] lacks.
bool _contentsPartKept(Uint8List? before, Uint8List? after) {
  if (before == null || after == null) return false;
  final RegExp id = RegExp(r'\bw:styleId="([^"]*)"');
  final String old = utf8.decode(before);
  final Set<String?> ids = <String?>{
    for (final RegExpMatch m in id.allMatches(old)) m[1],
  };
  String rest(String xml) => xml
      .replaceAll(RegExp(r'<w:updateFields\b[^>]*/>'), '')
      .replaceAllMapped(
        RegExp(r'<w:style [^>]*>.*?</w:style>', dotAll: true),
        (Match m) => ids.contains(id.firstMatch(m[0]!)?.group(1)) ? m[0]! : '',
      );
  return rest(old) == rest(utf8.decode(after));
}

/// A chart part of a document: `word/charts/chart{n}.xml`.
final RegExp _chartPart = RegExp(r'^word/charts/chart\d+\.xml$');

/// The relationships part of [part].
String _relsOf(String part) {
  final int slash = part.lastIndexOf('/');
  return '${part.substring(0, slash + 1)}_rels/${part.substring(slash + 1)}'
      '.rels';
}

/// The part name [target] names from the part [source], without a leading
/// `/`.
String _resolve(String source, String target) {
  final String dir = source.substring(0, source.lastIndexOf('/') + 1);
  final String path = target.startsWith('/') ? target : '$dir$target';
  final List<String> out = <String>[];
  for (final String segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (out.isNotEmpty) out.removeLast();
      continue;
    }
    out.add(segment);
  }
  return out.join('/');
}

/// The story part whose relationships part is [part]
/// (`word/_rels/header1.xml.rels` for `word/header1.xml`), or `null`.
String? _storyOfRels(String part) {
  final RegExpMatch? m = RegExp(r'^(.*)_rels/([^/]+)\.rels$').firstMatch(part);
  return m == null ? null : '${m[1]}${m[2]}';
}

/// The attributes of every element [element] (`Relationship`, `Default`,
/// `Override`) of [xml], each as a map.
List<Map<String, String>> _elements(
  String xml,
  String element,
) => <Map<String, String>>[
  for (final RegExpMatch m in RegExp('<$element\\b([^>]*?)/?>').allMatches(xml))
    <String, String>{
      for (final RegExpMatch a in RegExp(
        r'([\w:]+)="([^"]*)"',
      ).allMatches(m[1]!))
        a[1]!: a[2]!,
    },
];

/// Whether the attribute maps [a] and [b] are equal.
bool _sameAttributes(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length &&
    a.entries.every((MapEntry<String, String> e) => b[e.key] == e.value);

/// What is wrong with a story's relationships part [after] the fill, given
/// it was [before] (`null` when absent): every relationship must stay as it
/// was, and the ones gained must be image relationships to `media/`, or
/// chart relationships of [story] to one of [addedCharts].
List<String> _relsProblems(
  Uint8List? before,
  Uint8List? after, {
  required String story,
  required Set<String> addedCharts,
}) {
  if (after == null) return <String>['the relationships part is gone'];
  final List<Map<String, String>> was = before == null
      ? const <Map<String, String>>[]
      : _elements(utf8.decode(before), 'Relationship');
  final List<Map<String, String>> now = _elements(
    utf8.decode(after),
    'Relationship',
  );
  return <String>[
    for (final Map<String, String> r in was)
      if (!now.any((Map<String, String> n) => _sameAttributes(r, n)))
        'relationship ${r['Id']} changed or gone',
    for (final Map<String, String> n in now)
      if (!was.any((Map<String, String> r) => _sameAttributes(r, n)) &&
          (n['Type'] != _imageRelType ||
              n.containsKey('TargetMode') ||
              !(n['Target'] ?? '').startsWith('media/')) &&
          (n['Type'] != _chartRelType ||
              n.containsKey('TargetMode') ||
              !addedCharts.contains(_resolve(story, n['Target'] ?? ''))))
        'relationship ${n['Id']} gained is not an image in media/ or a '
            'copied chart',
  ];
}

/// The chart relationship type.
const String _chartRelType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart';

/// The image relationship type.
const String _imageRelType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/image';

/// The content type of an embedded workbook.
const String _workbookType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// The content types a fill may add, by extension.
const Map<String, String> _pictureTypes = <String, String>{
  'png': 'image/png',
  'jpeg': 'image/jpeg',
};

/// What is wrong with `[Content_Types].xml` [after] the fill, given it was
/// [before]: every entry must stay, and the ones gained must be a `Default`
/// for `png` or `jpeg` of an extension in [addedMedia], an `Override` of a
/// part in [addedParts] (a copied chart's), or the `Default` for `xlsx`
/// when [addedParts] holds an embedded workbook.
List<String> _contentTypeProblems(
  Uint8List? before,
  Uint8List? after,
  Set<String> addedMedia, {
  Set<String> addedParts = const <String>{},
}) {
  if (before == null || after == null) {
    return <String>['the content types part is gone or new'];
  }
  final String was = utf8.decode(before);
  final String now = utf8.decode(after);
  final List<String> problems = <String>[];
  for (final String element in <String>['Default', 'Override']) {
    final List<Map<String, String>> a = _elements(was, element);
    final List<Map<String, String>> b = _elements(now, element);
    for (final Map<String, String> e in a) {
      if (!b.any((Map<String, String> n) => _sameAttributes(e, n))) {
        problems.add(
          '$element ${e['Extension'] ?? e['PartName']} changed or gone',
        );
      }
    }
    for (final Map<String, String> n in b) {
      if (a.any((Map<String, String> e) => _sameAttributes(e, n))) continue;
      final String? extension = n['Extension'];
      final bool picture =
          element == 'Default' &&
          n.length == 2 &&
          extension != null &&
          _pictureTypes[extension] == n['ContentType'] &&
          addedMedia.contains(extension);
      final String? partName = n['PartName'];
      final bool chart =
          (element == 'Override' &&
              partName != null &&
              addedParts.contains(
                partName.startsWith('/') ? partName.substring(1) : partName,
              )) ||
          (element == 'Default' &&
              n.length == 2 &&
              extension == 'xlsx' &&
              n['ContentType'] == _workbookType &&
              addedParts.any((String p) => p.endsWith('.xlsx')));
      if (!picture && !chart) {
        problems.add(
          '$element ${extension ?? n['PartName']} added that is not a png or '
          'jpeg of an added media part, or a copied chart\'s',
        );
      }
    }
  }
  return problems;
}

/// The part a `comparePackages` line names.
String _partOf(String difference) {
  final int colon = difference.indexOf(': ');
  return colon < 0 ? difference : difference.substring(0, colon);
}

/// The text of every paragraph of the body (under [mainPart]) and of every
/// header and footer part of [doc], by absolute part name; a table's cells'
/// paragraphs are paragraphs too.
Map<String, List<String>> _partTexts(DocxDocument doc, String mainPart) =>
    _perPart(doc, mainPart, _paragraphTexts);

/// What [read] finds in the blocks of the body (under [mainPart]) and of every
/// header and footer part of [doc], by absolute part name.
Map<String, List<T>> _perPart<T>(
  DocxDocument doc,
  String mainPart,
  List<T> Function(Iterable<DocxBlock> blocks) read,
) {
  final Map<String, List<T>> found = <String, List<T>>{
    mainPart: read(doc.body.blocks),
  };
  for (final DocxSection section in doc.sections) {
    for (final DocxHeaderFooter story in <DocxHeaderFooter>[
      section.header,
      section.firstHeader,
      section.evenHeader,
      section.footer,
      section.firstFooter,
      section.evenFooter,
    ]) {
      final String? part = storyPartNameOf(story);
      if (part == null || found.containsKey(part)) continue;
      found[part] = read(story.blocks);
    }
  }
  return found;
}

/// What stands in the content controls of [doc] whose `w:tag` holds `{{`, by
/// absolute part name: the text of every paragraph and the alt texts and
/// `w:tag`s in them.
Map<String, List<String>> _controlTexts(DocxDocument doc) =>
    _perPart(doc, docxPackageOf(doc).mainPart, (Iterable<DocxBlock> blocks) {
      final List<String> out = <String>[];
      late final void Function(Iterable<DocxBlock>, bool) walk;
      void inlines(Iterable<DocxInline> list, bool inside) {
        for (final DocxInline inline in list) {
          switch (inline) {
            case DocxRun():
              if (!inside) continue;
              for (final DocxPicture p
                  in inline.content.whereType<DocxPicture>()) {
                out.addAll(<String>[?p.description, p.name]);
              }
            case DocxHyperlink():
              inlines(inline.inlines, inside);
            case DocxInlineContentControl():
              final String tag = inline.tag ?? '';
              if (inside) out.add(tag);
              final bool placeholder = tag.contains('{{');
              if (placeholder) {
                out.add(inline.inlines.map((DocxInline i) => i.text).join());
              }
              inlines(inline.inlines, inside || placeholder);
            default:
              break;
          }
        }
      }

      walk = (Iterable<DocxBlock> list, bool inside) {
        for (final DocxBlock block in list) {
          switch (block) {
            case DocxParagraph():
              if (inside) out.add(block.text);
              inlines(block.inlines, inside);
            case DocxTable():
              for (final DocxTableRow row in block.rows) {
                for (final DocxTableCell cell in row.cells) {
                  walk(cell.blocks, inside);
                }
              }
            case DocxBlockContentControl():
              final String tag = block.tag ?? '';
              if (inside) out.add(tag);
              walk(block.blocks, inside || tag.contains('{{'));
            case DocxOpaqueBlock():
              break;
          }
        }
      };
      walk(blocks, false);
      return out;
    });

/// The text of every paragraph of [blocks], those of tables' cells and of
/// content controls included.
List<String> _paragraphTexts(Iterable<DocxBlock> blocks) => <String>[
  for (final DocxBlock block in blocks)
    ...switch (block) {
      DocxParagraph() => <String>[block.text],
      DocxTable() => <String>[
        for (final DocxTableRow row in block.rows)
          for (final DocxTableCell cell in row.cells)
            ..._paragraphTexts(cell.blocks),
      ],
      DocxBlockContentControl() => _paragraphTexts(block.blocks),
      _ => const <String>[],
    },
];

/// The image bytes every picture of the body (under [mainPart]) and of every
/// header and footer part of [doc] shows, by absolute part name: its inline
/// pictures' (`DocxPicture.image`) and its anchored pictures', which the
/// model keeps opaque, read from [saved] (`anchoredImages`).
Map<String, List<List<int>>> _partImages(
  DocxDocument doc,
  String mainPart,
  Uint8List saved,
) {
  final Map<String, List<List<int>>> images = _inlineImages(doc, mainPart);
  final Map<String, Uint8List> parts = readXlsxBytes(saved);
  for (final MapEntry<String, List<List<int>>> e in images.entries) {
    e.value.addAll(anchoredImages(parts, e.key));
  }
  return images;
}

/// The image bytes every inline picture of the body (under [mainPart]) and
/// of every header and footer part of [doc] shows, by absolute part name.
Map<String, List<List<int>>> _inlineImages(DocxDocument doc, String mainPart) =>
    _perPart(doc, mainPart, _blockImages);

/// The image bytes of every picture of [blocks]: in runs, hyperlinks, content
/// controls and tables' cells.
List<List<int>> _blockImages(Iterable<DocxBlock> blocks) {
  final List<List<int>> out = <List<int>>[];
  void inlines(Iterable<DocxInline> list) {
    for (final DocxInline inline in list) {
      if (inline is DocxRun) {
        for (final DocxPicture p in inline.content.whereType<DocxPicture>()) {
          final OfficeImage? image = p.image;
          if (image != null) out.add(image.bytes);
        }
      } else if (inline is DocxHyperlink) {
        inlines(inline.inlines);
      } else if (inline is DocxInlineContentControl) {
        inlines(inline.inlines);
      }
    }
  }

  void walk(Iterable<DocxBlock> list) {
    for (final DocxBlock block in list) {
      if (block is DocxParagraph) {
        inlines(block.inlines);
      } else if (block is DocxTable) {
        for (final DocxTableRow row in block.rows) {
          for (final DocxTableCell cell in row.cells) {
            walk(cell.blocks);
          }
        }
      } else if (block is DocxBlockContentControl) {
        walk(block.blocks);
      }
    }
  }

  walk(blocks);
  return out;
}
