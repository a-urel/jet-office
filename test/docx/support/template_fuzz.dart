/// Test helper: seeded mutation fuzzing of `DocxTemplate` (decision 0024, T1
/// to T3).
///
/// New in jet_office. [templateFuzzCorpus] is the set of templates the fuzzer
/// starts from, [templateFuzzCases] derives mutated copies of them from a
/// seed, and [exerciseTemplate] drives `DocxTemplate` over one file.
/// `test/docx/template/template_fuzz_test.dart` runs seeds 1 to 4 in the
/// quality gate; `tool/fuzz_docx.dart --template` runs any range by hand.
///
/// The mutations are those of `test/docx/support/docx_fuzz.dart` (the archive
/// and byte mutations of `test/support/fuzz_mutations.dart` with the DOCX
/// tokens, and the attribute mutation), and those of the template's own, on the
/// main, header and footer parts: [_insertTagText] puts `{{`, `}}`, `{{a}}` or
/// a random tag body into the text of a `w:t`, [_insertSwitch] puts a
/// field switch into the text of a `w:instrText`, and [_setAltText] sets a
/// picture's alt text (`wp:docPr/@descr` or `@name`) to a tag, a part of one
/// or a random tag body, and [_setControlTag] does the same to a content
/// control's `w:tag`. Each text is inserted at a character boundary, so
/// the part stays valid UTF-8.
///
/// A seed gives the same cases on the VM and in a browser: the corpus is
/// rebuilt stored, not deflated (decision 0006).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../../../tool/src/docx_ids.dart';
import '../../../tool/src/fill_data.dart';
import '../../../tool/src/part_compare.dart';
import '../../fixtures/c3_fixtures.dart' show c3Template;
import '../../fixtures/docx_fixtures.dart'
    show
        t1MergeFieldsTemplate,
        t1ValuesTemplate,
        t2NestedTemplate,
        t2ValuesTemplate;
import '../../support/fuzz_mutations.dart';
import '../../support/read_xlsx.dart';
import 'd7_documents.dart' show d7Template;
import 'd8_documents.dart' show d8Template;
import 'docx_fuzz.dart'
    show
        docxEditContents,
        docxAttributeMutation,
        docxFuzzTokens,
        docxRebuildStored;
import 't3_documents.dart';
import 'template_documents.dart';

export '../../support/fuzz_mutations.dart' show FuzzCase, mutatedPart;

/// The templates the fuzzer mutates, in a fixed order: `t1_template` (the
/// template of the `t1_values` fixture: split, formatted, coloured, header,
/// footer and table tags), `t1_merge_fields` (the template of the
/// `t1_merge_fields` fixture: complex `MERGEFIELD`s with switches and a
/// `w:fldSimple`), `word_split_header` (`templateWithHeader`, a tag split by
/// `wordSplitTag` in the header and one with its first brace bold in the
/// body) and `word_split_kinds` (a tag split by `wordSplitTag`, one over a
/// hyperlink's edge, around a tab, in a field result, in a tracked insertion,
/// in a content control, a section and a malformed tag), `t2_template` (the
/// template of the `t2_values` fixture: a map section, inline conditions, a
/// repeated table row with a bookmark under a header row, block lists and a
/// missing section), `t2_nested_template` (the template of `t2_nested`:
/// groups repeating blocks with a tracked insertion, a comment, a picture,
/// a content control and a table whose row repeats with an inline
/// condition), `sections_by_hand` ([sectionsByHand]: the section hard
/// cases), `t3_invoice_template` (the template of `t3_invoice`: a header
/// logo placeholder, a commented tag, a map section, a repeated line row
/// over totals rows, conditions, notes, a signature placeholder and page
/// fields) and `t3_contract_template` (the template of `t3_contract`: party
/// map sections, repeated clause blocks with a heading style, an optional
/// block with a tracked insertion and a bookmark, a payment row, a merge
/// field and a signature table of placeholders named by `name`) and
/// `t3_pictures_template` (the template of `t3_pictures`: placeholders by
/// `descr` and by `name`, wide, tall, stretched, cropped and SVG ones, in
/// the header, a cell and a repeated row, text tags of pictures, a text
/// value, a missing name and a placeholder in a tracked insertion) and
/// `t3_anchored_template` (the template of `t3_anchored`: a floating logo
/// placeholder in the header and a square-wrapped one in the body) and
/// `c3_template` (`c3Template()`: a chart in a repeated block, copied once
/// per item, C3) and `d7_template` (`d7Template()`: content controls of every
/// kind as placeholders, in the body, the header and a repeated row, D7) and
/// `d8_template` (`d8Template()`: a table of contents over headings that hold
/// tags, repeat and go, D8),
/// each rebuilt with stored entries, a chart's embedded
/// workbook too.
List<({String name, Uint8List bytes})> templateFuzzCorpus() =>
    <({String name, Uint8List bytes})>[
      (name: 't1_template', bytes: _rebuild(t1ValuesTemplate())),
      (name: 't1_merge_fields', bytes: _rebuild(t1MergeFieldsTemplate())),
      (
        name: 'word_split_header',
        bytes: _rebuild(
          templateWithHeader(
            bodyInline: wordSplitTag('{{musteri.ad}}', boldFirstBrace: true),
          ),
        ),
      ),
      (
        name: 'word_split_kinds',
        bytes: _rebuild(
          templateDocument(<String>[
            wordSplitTag('{{firma.unvan}}'),
            tagInHyperlink('{{tu', <String>['tar:0.00'], '}}'),
            tagAroundTab(),
            tagInFieldResult('{{tarih}}'),
            tagInInsertion('{{miktar}}'),
            tagInInlineSdt('{{Ad}}'),
            templateRun('{{#liste}}{{.}}{{/liste}} {{a b c'),
          ]),
        ),
      ),
      (name: 't2_template', bytes: _rebuild(t2ValuesTemplate())),
      (name: 't2_nested_template', bytes: _rebuild(t2NestedTemplate())),
      (name: 'sections_by_hand', bytes: _rebuild(sectionsByHand())),
      (name: 't3_invoice_template', bytes: _rebuild(t3InvoiceTemplate())),
      (name: 't3_contract_template', bytes: _rebuild(t3ContractTemplate())),
      (name: 't3_pictures_template', bytes: _rebuild(t3PicturesTemplate())),
      (name: 't3_anchored_template', bytes: _rebuild(t3AnchoredTemplate())),
      (name: 'c3_template', bytes: _rebuild(c3Template())),
      (name: 'd7_template', bytes: _rebuild(d7Template())),
      (name: 'd8_template', bytes: _rebuild(d8Template())),
    ];

/// A paragraph of one run of [text].
String _para(String text) => templateParagraph(templateRun(text));

/// A template of the section fill's hard cases: crossing sections, an
/// unclosed opener, a stray closer, an inline section across a hyperlink's
/// edge, a blocks section whose tag paragraph carries a section break, one
/// whose tag paragraph holds other text, a rows section across a vertical
/// merge, 34 sections nested with `{{#a}}` alone in each paragraph (past the
/// default depth of 32), and an inline section holding a bookmark's start
/// whose end is outside it. The body ends in a paragraph.
Uint8List sectionsByHand() {
  const String restart = '<w:tcPr><w:vMerge w:val="restart"/></w:tcPr>';
  const String continues = '<w:tcPr><w:vMerge/></w:tcPr>';
  return templateWithStories(
    body: <String>[
      _para('{{#a}}{{#b}}{{/a}}{{/b}}'),
      _para('{{#u}}unclosed'),
      _para('stray {{/s}}'),
      templateParagraph(
        templateRun('{{#odendi}}x') + hyperlinkOf(<String>['y{{/odendi}}']),
      ),
      '<w:p><w:pPr><w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr>'
          '</w:pPr>${templateRun('{{#odendi}}')}</w:p>',
      _para('z'),
      _para('{{/odendi}}'),
      _para('text {{#notlar}}'),
      _para('{{.}}'),
      _para('{{/notlar}}'),
      '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr>'
          '<w:tblGrid><w:gridCol w:w="3000"/></w:tblGrid>'
          '<w:tr><w:tc>$restart${_para('top')}</w:tc></w:tr>'
          '<w:tr><w:tc>$continues${_para('{{#kalemler}}')}</w:tc></w:tr>'
          '<w:tr><w:tc>${_para('{{aciklama}}{{/kalemler}}')}</w:tc></w:tr>'
          '</w:tbl>',
      for (int i = 0; i < 34; i++) _para('{{#a}}'),
      _para('{{.}}'),
      for (int i = 0; i < 34; i++) _para('{{/a}}'),
      templateParagraph(
        '${templateRun('{{#iskonto}}')}'
        '<w:bookmarkStart w:id="40" w:name="yarim"/>'
        '${templateRun('in{{/iskonto}} out')}<w:bookmarkEnd w:id="40"/>',
      ),
      _para('son'),
    ].join(),
    header: _para('{{#odendi}}H{{/odendi}}'),
    footer: _para('{{firma.adres}}'),
  );
}

/// [zip] with the same entries in the same order, written again stored, a
/// chart's embedded workbook too (`docxRebuildStored`).
Uint8List _rebuild(Uint8List zip) => docxRebuildStored(zip);

/// Whether the part [name] holds a story whose tags the fill fills: the main
/// part, a header or a footer. The extra mutations go there.
bool _storyPart(String name) =>
    RegExp(r'^word/(document|header\d*|footer\d*)\.xml$').hasMatch(name);

/// The texts [_insertTagText] puts into a `w:t`, besides a random body.
const List<String> _tagTexts = <String>[
  '{{',
  '}}',
  '{{a}}',
  '{{#a}}',
  '{{/a}}',
  '{{^a}}',
];

/// The characters of a random tag body: path, format, section and brace
/// characters, a space, a digit, a quote and a Turkish letter; never U+FFFC,
/// which the fill uses for what is not text.
const String _bodyAlphabet = 'ab.:#/^ 0,"{}ş%';

/// The switches [_insertSwitch] puts into a `w:instrText`.
const List<String> _switches = <String>[
  r' \* Upper',
  r' \* MERGEFORMAT',
  r' \* Roman',
  r' \@ "dd.MM.yyyy"',
  r' \@ "',
  r' \# "#,##0.00"',
  r' \# "x##"',
  r' \b "Sayın "',
  r' \f ","',
  r' \v',
  r' \',
  ' "',
  ' MERGEFIELD',
  ' MERGEFIELD Ad',
];

/// [part] (as text, `latin1`) with [insert] put at a character boundary of
/// the text of one element [element] chosen by [random]; `null` when the part
/// has no such element with text.
(String, List<int>)? _insertInto(
  String element,
  Uint8List part,
  Xorshift32 random,
  String insert,
) {
  final String text = latin1.decode(part);
  final List<RegExpMatch> found = RegExp(
    '<$element(?: [^>]*)?>([^<]*)</$element>',
  ).allMatches(text).toList();
  if (found.isEmpty) return null;
  final RegExpMatch match = found[random.nextInt(found.length)];
  final int start = match.start + match.group(0)!.indexOf('>') + 1;
  final int length = match.group(1)!.length;
  int at = start + random.nextInt(length + 1);
  // Not inside a UTF-8 sequence: back up over continuation bytes.
  while (at > start && (part[at] & 0xC0) == 0x80) {
    at--;
  }
  return (
    'insert ${jsonEncode(insert)} in $element at $at',
    <int>[...part.sublist(0, at), ...utf8.encode(insert), ...part.sublist(at)],
  );
}

/// The token insert of a part with no element to insert into.
(String, List<int>) _insertAnywhere(
  Uint8List part,
  Xorshift32 random,
  String insert,
) {
  final int at = random.nextInt(part.length + 1);
  return (
    'insert ${jsonEncode(insert)} at $at',
    <int>[...part.sublist(0, at), ...utf8.encode(insert), ...part.sublist(at)],
  );
}

/// Puts one of [_tagTexts], or a random tag body of [_bodyAlphabet] between
/// `{{` and `}}`, into the text of a `w:t` of [part].
(String, List<int>) _insertTagText(
  String name,
  Uint8List part,
  Xorshift32 random,
) {
  final int pick = random.nextInt(_tagTexts.length + 1);
  final String insert;
  if (pick < _tagTexts.length) {
    insert = _tagTexts[pick];
  } else {
    final int length = 1 + random.nextInt(12);
    final StringBuffer body = StringBuffer('{{');
    for (int i = 0; i < length; i++) {
      body.write(_bodyAlphabet[random.nextInt(_bodyAlphabet.length)]);
    }
    insert = (body..write('}}')).toString();
  }
  // `"` and `{` are markup-safe in element text; `<` and `&` are not used.
  return _insertInto('w:t', part, random, insert) ??
      _insertAnywhere(part, random, insert);
}

/// Puts one of [_switches] into the text of a `w:instrText` of [part], or of
/// a `w:t` when it has none.
(String, List<int>) _insertSwitch(
  String name,
  Uint8List part,
  Xorshift32 random,
) {
  final String insert = _switches[random.nextInt(_switches.length)];
  return _insertInto('w:instrText', part, random, insert) ??
      _insertInto('w:t', part, random, insert) ??
      _insertAnywhere(part, random, insert);
}

/// The alt texts [_setAltText] gives a picture, besides a random body;
/// `{{kotu}}` names the fill data's image that is no PNG or JPEG.
const List<String> _altTexts = <String>[
  '{{a}}',
  '{{logo}}',
  '{{',
  '{{#a}}',
  '{{a:0}}',
  '{{kotu}}',
];

/// Sets the `descr` or the `name` of one `wp:docPr` of [part] (added when
/// absent) to one of [_altTexts], or to a random tag body of
/// [_bodyAlphabet] between `{{` and `}}`; a part with no `wp:docPr` takes a
/// tag text in a `w:t` instead ([_insertTagText]).
(String, List<int>) _setAltText(
  String name,
  Uint8List part,
  Xorshift32 random,
) {
  final String text = latin1.decode(part);
  final List<RegExpMatch> found = RegExp(
    r'<wp:docPr\b[^>]*?(/?)>',
  ).allMatches(text).toList();
  if (found.isEmpty) return _insertTagText(name, part, random);
  final RegExpMatch match = found[random.nextInt(found.length)];
  final String attribute = random.nextInt(2) == 0 ? 'descr' : 'name';
  final int pick = random.nextInt(_altTexts.length + 1);
  final String value;
  if (pick < _altTexts.length) {
    value = _altTexts[pick];
  } else {
    final int length = 1 + random.nextInt(12);
    final StringBuffer body = StringBuffer('{{');
    for (int i = 0; i < length; i++) {
      body.write(_bodyAlphabet[random.nextInt(_bodyAlphabet.length)]);
    }
    value = (body..write('}}')).toString();
  }
  final String escaped = value.replaceAll('"', '&quot;');
  final String element = match.group(0)!;
  // The element's own text is Latin-1 of the part's bytes; the new value is
  // UTF-8, put in place of the old attribute or before the element's end.
  final RegExpMatch? existing = RegExp(
    '\\s$attribute="[^"]*"',
  ).firstMatch(element);
  final int cut =
      existing?.start ?? element.length - match.group(1)!.length - 1;
  final int resume = existing?.end ?? cut;
  return (
    'set $attribute ${jsonEncode(value)} of wp:docPr at ${match.start}',
    <int>[
      ...part.sublist(0, match.start),
      ...latin1.encode(element.substring(0, cut)),
      ...utf8.encode(' $attribute="$escaped"'),
      ...latin1.encode(element.substring(resume)),
      ...part.sublist(match.end),
    ],
  );
}

/// The tags [_setControlTag] gives a content control, besides a random body:
/// a list, a picture, an item, a check, a date, texts, the section's own item,
/// and tags that are no placeholder.
const List<String> _controlTags = <String>[
  '{{a}}',
  '{{logo}}',
  '{{durum}}',
  '{{onay}}',
  '{{tarih}}',
  '{{firma.unvan}}',
  '{{.}}',
  '{{kotu}}',
  '{{',
  '{{#a}}',
  '{{a:0}}',
  'x{{a}}',
];

/// Sets the `w:tag` of one `w:sdtPr` of [part] (added when absent) to one of
/// [_controlTags], or to a random tag body of [_bodyAlphabet] between `{{` and
/// `}}`; a part with no content control takes a tag text in a `w:t` instead
/// ([_insertTagText]).
(String, List<int>) _setControlTag(
  String name,
  Uint8List part,
  Xorshift32 random,
) {
  final String text = latin1.decode(part);
  final List<RegExpMatch> found = RegExp(
    '<w:sdtPr>.*?</w:sdtPr>',
    dotAll: true,
  ).allMatches(text).toList();
  if (found.isEmpty) return _insertTagText(name, part, random);
  final RegExpMatch match = found[random.nextInt(found.length)];
  final int pick = random.nextInt(_controlTags.length + 1);
  final String value;
  if (pick < _controlTags.length) {
    value = _controlTags[pick];
  } else {
    final int length = 1 + random.nextInt(12);
    final StringBuffer body = StringBuffer('{{');
    for (int i = 0; i < length; i++) {
      body.write(_bodyAlphabet[random.nextInt(_bodyAlphabet.length)]);
    }
    value = (body..write('}}')).toString();
  }
  final String escaped = value.replaceAll('"', '&quot;');
  final RegExpMatch? existing = RegExp(
    '<w:tag w:val="[^"]*"/>',
  ).firstMatch(match.group(0)!);
  final int cut = match.start + (existing?.start ?? '<w:sdtPr>'.length);
  final int resume = match.start + (existing?.end ?? '<w:sdtPr>'.length);
  return (
    'set w:tag ${jsonEncode(value)} of w:sdtPr at ${match.start}',
    <int>[
      ...part.sublist(0, cut),
      ...utf8.encode('<w:tag w:val="$escaped"/>'),
      ...part.sublist(resume),
    ],
  );
}

/// The extra mutations of a case, after the eight of
/// `test/support/fuzz_mutations.dart`: the DOCX attribute mutation once, the
/// tag text insert three times, the switch insert twice, the alt text
/// mutation twice and the control tag mutation twice, so about half of the
/// cases change a tag, a field, a picture's alt text or a control's tag.
const List<PartMutation> _extra = <PartMutation>[
  docxAttributeMutation,
  _insertTagText,
  _insertTagText,
  _insertTagText,
  _insertSwitch,
  _insertSwitch,
  _setAltText,
  _setAltText,
  _setControlTag,
  _setControlTag,
];

/// The first [count] cases of [seed], each one mutation of one corpus entry.
///
/// Lazy, and the same for the same arguments every time.
Iterable<FuzzCase> templateFuzzCases(int seed, int count) {
  final List<({String name, Uint8List bytes})> corpus = templateFuzzCorpus();
  final List<List<(String, Uint8List)>> parts = <List<(String, Uint8List)>>[
    for (final ({String name, Uint8List bytes}) entry in corpus)
      <(String, Uint8List)>[
        for (final MapEntry<String, Uint8List> e in readXlsxBytes(
          entry.bytes,
        ).entries)
          (e.key, e.value),
      ],
  ];
  return mutationCases(
    seed: seed,
    count: count,
    corpus: corpus,
    parts: parts,
    tokens: docxFuzzTokens,
    extra: _extra,
    extraParts: _storyPart,
  );
}

/// The options of every fill: Turkish, as `tool/fill_docx.dart` fills.
const DocxTemplateOptions _options = DocxTemplateOptions(
  locale: FormatLocale.trTR,
);

/// The data of every fill: `fillDocxInvoiceData()` (`fillDocxData()` with
/// the invoice's keys, its pictures `logo` and `imza` among them), the keys
/// of `fillDocxContractData()` it lacks, `a`, a list of two maps that each
/// have an `a`, so `{{#a}}` repeats and a nested `{{#a}}` finds the item's,
/// and `kotu`, an image of three bytes that is no PNG or JPEG.
Map<String, Object?> _data() =>
    <String, Object?>{...fillDocxContractData(), ...fillDocxInvoiceData()}
      ..['a'] = <Object?>[
        <String, Object?>{'a': 1},
        <String, Object?>{'a': 2},
      ]
      ..['kotu'] = OfficeImage(Uint8List(3));

/// [template] filled with the fuzz's data and options.
DocxResult fillFuzzTemplate(DocxTemplate template) =>
    template.fill(_data(), options: _options);

/// Opens [bytes] as a template, reads every tag, fills it with
/// the invoice and contract data (and `a`) and with data that names nothing, and checks
/// both.
///
/// Throws [DocxReadException] only from `DocxTemplate(bytes)` (a file that
/// cannot be read) or from a fill (a part it loads that cannot be read);
/// anything else they throw is a defect and propagates. Once the template
/// opened:
///
/// * every tag's fields read, and every warning renders in every locale;
/// * the filled bytes open and their body and stories load, unless the
///   template's own refuse the same part: a failure there is a [StateError];
/// * the filled story parts write no drawing, revision or content control id
///   more often than the template did (`duplicateIds`): a [StateError]
///   otherwise;
/// * `fill({})` changes nothing: `comparePackages` finds no difference
///   between it and the template opened, with its body and stories loaded as
///   the fill loads them, and saved unchanged (a [StateError] otherwise). That
///   is the template itself for a file the model saves as read; a mutated
///   package the model's own save rewrites (a `[Content_Types].xml` whose
///   namespace is not the package one is written with it; a relationship
///   without an `Id` is left out once the stories are loaded) is not the
///   fill's change. With [exact], the comparison is with [bytes] themselves,
///   as for the corpus. The check is skipped when the yardstick cannot
///   compare the input with itself (a part it cannot parse).
void exerciseTemplate(Uint8List bytes, {bool exact = false}) {
  final DocxTemplate template = DocxTemplate(bytes);
  for (final DocxTemplateTag tag in template.tags) {
    tag.kind.name;
    tag.name?.length;
    tag.format?.length;
    tag.text.length;
    tag.part.length;
    tag.location?.length;
    tag.problem?.name;
    tag.depth.isNegative;
  }
  final DocxResult filled = fillFuzzTemplate(template);
  _render(filled.warnings);
  final List<String> twice = duplicateIds(filled.bytes, template: bytes);
  if (twice.isNotEmpty) {
    throw StateError('the filled file repeats an id: ${twice.first}');
  }
  try {
    docxEditContents(_loaded(filled.bytes), (DocxReadException _) {});
  } on DocxReadException catch (e) {
    // A story part the template could not read either is copied as it was.
    if (!_storyRefused(bytes, e)) {
      throw StateError('the filled file does not read back: $e');
    }
  } on Object catch (e) {
    throw StateError('the filled file does not read back: $e');
  }
  final DocxResult empty = template.fill(
    <String, Object?>{},
    options: _options,
  );
  _render(empty.warnings);
  List<String>? same;
  try {
    same = comparePackages(bytes, bytes);
  } on Object {
    same = null;
  }
  if (same == null || same.isNotEmpty) return;
  final Uint8List expected;
  if (exact) {
    expected = bytes;
  } else {
    try {
      expected = _loaded(bytes).save().bytes;
    } on DocxReadException {
      return;
    }
  }
  final List<String> differences = comparePackages(expected, empty.bytes);
  if (differences.isNotEmpty) {
    throw StateError('fill({}) changed the template: ${differences.first}');
  }
}

/// [bytes] opened, with the body and the six stories of every section loaded.
DocxDocument _loaded(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  doc.body.blocks.length;
  for (final DocxSection section in doc.sections) {
    for (final DocxHeaderFooter story in <DocxHeaderFooter>[
      section.header,
      section.firstHeader,
      section.evenHeader,
      section.footer,
      section.firstFooter,
      section.evenFooter,
    ]) {
      story.blocks.length;
    }
  }
  return doc;
}

/// Whether [e], from reading the filled file back, names a part that reading
/// the template [bytes] the same way refuses too.
bool _storyRefused(Uint8List bytes, DocxReadException e) {
  try {
    _loaded(bytes);
  } on DocxReadException catch (original) {
    return original.part == e.part;
  }
  return false;
}

/// Renders every warning of [warnings] in every locale.
void _render(List<DocxWarning> warnings) {
  for (final DocxWarning warning in warnings) {
    for (final OfficeLocale locale in OfficeLocale.values) {
      warning.message(locale);
    }
  }
}
