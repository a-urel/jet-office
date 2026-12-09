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
/// sections `kalemler`, `odendi`, `notlar`, `iskonto` and `gruplar`), in the
/// locale `FormatLocale.trTR`. It writes the result to `<outDir>/<name>.docx`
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
///   that extension was added. Nothing else may change: no media part that
///   was there, no comments part (copies share them), no other part;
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

import 'package:archive/archive.dart' show ZipDecoder;

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show docxPackageOf, storyPartNameOf;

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
  problems.addAll(_tagProblems(template.tags, left, texts, result, data));
  problems.addAll(
    _pictureProblems(
      template.tags,
      left,
      _partImages(doc, mainPart, saved),
      result,
      data,
    ),
  );
  problems.addAll(_partProblems(input, saved, template.tags, mainPart, data));
  problems.addAll(duplicateIds(saved, template: input));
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
  bool inText(DocxTemplateTag tag) => (texts[tag.part] ?? const <String>[]).any(
    (String text) => text.contains(tag.text),
  );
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
          inText(tag)) {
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
      final bool present = tag.kind == DocxTemplateTagKind.mergeField
          ? left.any(
              (DocxTemplateTag t) => t.part == tag.part && t.text == tag.text,
            )
          : inText(tag);
      if (!present) {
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
    final bool present = tag.kind == DocxTemplateTagKind.mergeField
        ? left.any(
            (DocxTemplateTag t) => t.part == tag.part && t.text == tag.text,
          )
        : inText(tag);
    if (tag.depth == 0) {
      // A section tag outside every section: by its name, as T1 checks.
      if (_named(tag, data)) {
        if (present && !warned.contains(tag.text)) {
          problems.add('${tag.text} in ${tag.part} was not filled');
        }
      } else {
        if (tag.kind != DocxTemplateTagKind.sectionEnd &&
            !missing.contains(tag.text) &&
            !folded.contains(tag.part)) {
          problems.add('${tag.text} is missing but was not warned');
        }
        if (!present) {
          problems.add('${tag.text} is missing but is gone from ${tag.part}');
        }
      }
    } else if (missing.contains(tag.text)) {
      if (!present) {
        problems.add('${tag.text} was warned missing but is gone');
      }
    } else if (!warned.contains(tag.text) &&
        present &&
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
  Map<String, Object?> data,
) {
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
  for (final String d in differences) {
    final String part = _partOf(d);
    if (allowed.contains(part)) continue;
    if (part.startsWith('word/media/') &&
        d.endsWith(': added to the actual package')) {
      continue;
    }
    final String? story = _storyOfRels(part);
    if (story != null && allowed.contains(story)) {
      inParts ??= _zipParts(input);
      outParts ??= _zipParts(saved);
      final List<String> gained = _relsProblems(inParts[part], outParts[part]);
      problems.addAll(<String>[for (final String g in gained) '$part: $g']);
      continue;
    }
    if (part == '[Content_Types].xml') {
      inParts ??= _zipParts(input);
      outParts ??= _zipParts(saved);
      problems.addAll(<String>[
        for (final String g in _contentTypeProblems(
          inParts[part],
          outParts[part],
          addedMedia,
        ))
          '$part: $g',
      ]);
      continue;
    }
    problems.add('a part outside the allowed set: $d');
  }
  return problems;
}

/// The story part whose relationships part is [part]
/// (`word/_rels/header1.xml.rels` for `word/header1.xml`), or `null`.
String? _storyOfRels(String part) {
  final RegExpMatch? m = RegExp(r'^(.*)_rels/([^/]+)\.rels$').firstMatch(part);
  return m == null ? null : '${m[1]}${m[2]}';
}

/// Every entry of the ZIP [bytes] by name.
Map<String, Uint8List> _zipParts(Uint8List bytes) => <String, Uint8List>{
  for (final f in ZipDecoder().decodeBytes(bytes).files)
    if (f.isFile) f.name: Uint8List.fromList(f.content as List<int>),
};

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
/// was, and the ones gained must be image relationships to `media/`.
List<String> _relsProblems(Uint8List? before, Uint8List? after) {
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
              !(n['Target'] ?? '').startsWith('media/')))
        'relationship ${n['Id']} gained is not an image in media/',
  ];
}

/// The image relationship type.
const String _imageRelType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/image';

/// The content types a fill may add, by extension.
const Map<String, String> _pictureTypes = <String, String>{
  'png': 'image/png',
  'jpeg': 'image/jpeg',
};

/// What is wrong with `[Content_Types].xml` [after] the fill, given it was
/// [before]: every entry must stay, and the ones gained must be a `Default`
/// for `png` or `jpeg` of an extension in [addedMedia].
List<String> _contentTypeProblems(
  Uint8List? before,
  Uint8List? after,
  Set<String> addedMedia,
) {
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
      if (!picture) {
        problems.add(
          '$element ${extension ?? n['PartName']} added that is not a png or '
          'jpeg of an added media part',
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
Map<String, List<String>> _partTexts(DocxDocument doc, String mainPart) {
  final Map<String, List<String>> texts = <String, List<String>>{
    mainPart: _paragraphTexts(doc.body.blocks),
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
      if (part == null || texts.containsKey(part)) continue;
      texts[part] = _paragraphTexts(story.blocks);
    }
  }
  return texts;
}

/// The text of every paragraph of [blocks], tables' cells included.
List<String> _paragraphTexts(Iterable<DocxBlock> blocks) => <String>[
  for (final DocxBlock block in blocks)
    ...switch (block) {
      DocxParagraph() => <String>[block.text],
      DocxTable() => <String>[
        for (final DocxTableRow row in block.rows)
          for (final DocxTableCell cell in row.cells)
            ..._paragraphTexts(cell.blocks),
      ],
      _ => const <String>[],
    },
];

/// The image bytes every picture of the body (under [mainPart]) and of every
/// header and footer part of [doc] shows, by absolute part name: its inline
/// pictures' (`DocxPicture.image`) and its anchored pictures', which the
/// model keeps opaque, read from [saved] (`_anchoredImages`).
Map<String, List<List<int>>> _partImages(
  DocxDocument doc,
  String mainPart,
  Uint8List saved,
) {
  final Map<String, List<List<int>>> images = _inlineImages(doc, mainPart);
  final Map<String, Uint8List> parts = _zipParts(saved);
  for (final MapEntry<String, List<List<int>>> e in images.entries) {
    e.value.addAll(_anchoredImages(parts, e.key));
  }
  return images;
}

/// The image bytes each `wp:anchor` of [part] (an absolute part name) of
/// the package [parts] shows: the media part its blip's `r:embed` names in
/// the part's relationships; an anchor whose image is not found shows none.
List<List<int>> _anchoredImages(Map<String, Uint8List> parts, String part) {
  final String entry = part.startsWith('/') ? part.substring(1) : part;
  final Uint8List? xml = parts[entry];
  final int slash = entry.lastIndexOf('/');
  final Uint8List? rels =
      parts['${entry.substring(0, slash + 1)}_rels/'
          '${entry.substring(slash + 1)}.rels'];
  if (xml == null || rels == null) return const <List<int>>[];
  final Map<String, String> targets = <String, String>{
    for (final Map<String, String> r in _elements(
      utf8.decode(rels),
      'Relationship',
    ))
      if (r['Id'] != null && r['Target'] != null && r['TargetMode'] == null)
        r['Id']!: r['Target']!,
  };
  final List<List<int>> out = <List<int>>[];
  for (final RegExpMatch anchor in RegExp(
    r'<wp:anchor\b[\s\S]*?</wp:anchor>',
  ).allMatches(utf8.decode(xml))) {
    final String? id = RegExp(
      r'r:embed="([^"]+)"',
    ).firstMatch(anchor.group(0)!)?.group(1);
    final String? target = id == null ? null : targets[id];
    if (target == null) continue;
    final String media = Uri.parse('/$entry').resolve(target).path.substring(1);
    final Uint8List? bytes = parts[media];
    if (bytes != null) out.add(bytes);
  }
  return out;
}

/// The image bytes every inline picture of the body (under [mainPart]) and
/// of every header and footer part of [doc] shows, by absolute part name.
Map<String, List<List<int>>> _inlineImages(DocxDocument doc, String mainPart) {
  final Map<String, List<List<int>>> images = <String, List<List<int>>>{
    mainPart: _blockImages(doc.body.blocks),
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
      if (part == null || images.containsKey(part)) continue;
      images[part] = _blockImages(story.blocks);
    }
  }
  return images;
}

/// The image bytes of every picture of [blocks]: in runs, hyperlinks and
/// tables' cells.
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
      }
    }
  }

  walk(blocks);
  return out;
}
