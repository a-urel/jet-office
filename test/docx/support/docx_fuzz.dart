/// Test helper: seeded mutation fuzzing of `DocxDocument`.
///
/// New in jet_office (phase 4, D1). [docxFuzzCorpus] is the set of valid
/// packages the fuzzer starts from, [docxFuzzCases] derives mutated copies
/// of them from a seed with the mutations of `test/support/fuzz_mutations.dart`
/// (the ones that fuzz the XLSX reader), and [exerciseDocx] drives the
/// public surface of `DocxDocument` over one file.
/// `test/docx/fuzz_test.dart` runs a fixed range of seeds in the quality
/// gate; `tool/fuzz_docx.dart` runs any range by hand.
///
/// A seed gives the same cases on the VM and in a browser: the corpus is
/// rebuilt stored, not deflated, so its bytes do not depend on the
/// platform's deflater (decision 0006).
///
/// The 5 s hang bound is checked after a case returns, so a real infinite
/// loop is not reported as a hang: the test's timeout stops it and names no
/// case. In `test/docx/fuzz_test.dart` a case over the bound runs up to
/// twice more and is a hang only when every run is over it
/// (`confirmedHang`, `test/support/timing.dart`), as a busy machine once
/// slowed one case to 20 s. `tool/fuzz_docx.dart --verbose` writes each case to stderr before
/// it runs, so the last line names it.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/opc/ooxml.dart';

import '../../fixtures/docx_fixtures.dart';
import '../../fixtures/m4_fixtures.dart' show png4x2;
import '../../support/fuzz_mutations.dart';
import '../../support/read_xlsx.dart';
import '../../xlsx/read/support/zip_builder.dart';
import 'charts_document.dart';
import 'drawings_document.dart';
import 'localized_document.dart';
import 'numbering_documents.dart';
import 'producer_variants.dart';
import 'sections_document.dart';
import 'styles_documents.dart';
import 'table_document.dart';
import 'word_document.dart';

export '../../support/fuzz_mutations.dart'
    show FuzzCase, PartMutation, Xorshift32, mutatedPart;

/// The valid packages the fuzzer mutates, in a fixed order: `word_like`,
/// the Word-like document of `richWordDocx()` (tracked changes, a
/// hyperlink, content controls, a table, markup compatibility content,
/// fields and a bookmark), `localized_word`, the document of
/// `localizedWordDocx()` with Word's styles part (Turkish ids, `w14` and
/// `w15` content) and numbering part, then every fixture of
/// `docxFixtures()` (the `d3_*` and `d4_*` fixtures and `c3_charts`,
/// `c3_floating`, `c3_template_filled`, `d7_controls`,
/// `d7_template_filled` and `d8_contents_word` among them; not those of
/// [_notFuzzed]), `tables_by_hand`,
/// the document of `tablesByHandDocx()` with every element the table values
/// read, `sections_by_hand`, the document of `sectionsByHandDocx()` with
/// every section child, six stories, broken references and broken fields,
/// `drawings_by_hand`, the document of `drawingsByHandDocx()` with inline,
/// anchored, linked and broken pictures, external, anchor and broken
/// hyperlinks, bookmarks with bad ids, a header with a picture and a link and
/// properties parts with values that cannot be read, `charts_by_hand`, the
/// document of `chartsByHandDocx()` with inline, anchored, cell, header and
/// broken charts (C3), and every `producerVariants()` entry, each rebuilt
/// with stored entries and a fixed timestamp, a chart's embedded workbook
/// too, so the bytes are equal on every platform.
///
/// Nothing is deflated, so inflation is fuzzed only by the archive
/// mutations, which damage the stored headers and sizes.
List<({String name, Uint8List bytes})> docxFuzzCorpus() =>
    <({String name, Uint8List bytes})>[
      (name: 'word_like', bytes: _rebuild(richWordDocx())),
      (name: 'localized_word', bytes: _rebuild(_localizedWithNumbering())),
      for (final DocxFixture f in docxFixtures())
        if (!_notFuzzed.contains(f.name))
          (name: f.name, bytes: _rebuild(f.build().bytes)),
      (name: 'tables_by_hand', bytes: _rebuild(tablesByHandDocx())),
      (name: 'sections_by_hand', bytes: _rebuild(sectionsByHandDocx())),
      (name: 'drawings_by_hand', bytes: _rebuild(drawingsByHandDocx())),
      (name: 'charts_by_hand', bytes: _rebuild(chartsByHandDocx())),
      for (final ProducerVariant v in producerVariants())
        (name: v.name, bytes: _rebuild(v.bytes)),
    ];

/// The fixtures the corpus leaves out: two of C3's, whose charts the others
/// cover (`c3_charts`, `c3_floating`, `c3_template_filled` and
/// `charts_by_hand`; the template fuzz takes `c3_template`), and two of D7's,
/// whose controls `d7_controls` and `d7_template_filled` cover (the template
/// fuzz takes `d7_template`), and three of D8's: the fuzz adds and updates a
/// table in every case, and `d8_contents_word` holds Word's (the template fuzz
/// takes `d8_template`). Each entry
/// dilutes the share of the others' parts, and with every C3 fixture the
/// gate's seeds left part names unmutated below about 3,000 cases a seed.
const Set<String> _notFuzzed = <String>{
  'c3_options',
  'c3_template',
  'd7_built',
  'd7_template',
  'd8_contents',
  'd8_template',
  'd8_template_filled',
};

/// `localizedWordDocx()` with `wordStylesXml` as its styles part (Turkish
/// ids; `w14` and `w15` declared and used) and `wordNumberingXml` as a
/// numbering part, related from the main part.
Uint8List _localizedWithNumbering() {
  final Map<String, Uint8List> entries = readXlsxBytes(localizedWordDocx());
  String text(String name) => utf8.decode(entries[name]!);
  return buildZipOrdered(<(String, List<int>)>[
    for (final MapEntry<String, Uint8List> e in entries.entries)
      switch (e.key) {
        'word/styles.xml' => (e.key, utf8.encode(wordStylesXml)),
        '[Content_Types].xml' => (
          e.key,
          utf8.encode(
            text(e.key).replaceFirst(
              '</Types>',
              '<Override PartName="/word/numbering.xml" '
                  'ContentType="${ContentType.wmlNumbering}"/></Types>',
            ),
          ),
        ),
        'word/_rels/document.xml.rels' => (
          e.key,
          utf8.encode(
            text(e.key).replaceFirst(
              '</Relationships>',
              '${numberingRelationship('numbering.xml')}</Relationships>',
            ),
          ),
        ),
        _ => (e.key, e.value),
      },
    ('word/numbering.xml', utf8.encode(wordNumberingXml)),
  ], store: true);
}

/// [zip] with the same entries in the same order, written again stored; an
/// entry under `word/embeddings/` ending `.xlsx` (a chart's workbook, C3) is
/// itself rebuilt stored first, so no deflated stream is left at any depth
/// and the bytes are equal on every platform (decision 0006).
Uint8List _rebuild(Uint8List zip) => buildZipOrdered(<(String, List<int>)>[
  for (final MapEntry<String, Uint8List> e in readXlsxBytes(zip).entries)
    (e.key, _isEmbeddedWorkbook(e.key) ? _rebuild(e.value) : e.value),
], store: true);

/// [_rebuild], for the other DOCX fuzzers (the template fuzz).
Uint8List docxRebuildStored(Uint8List zip) => _rebuild(zip);

/// Whether [name] is a chart's embedded workbook in a DOCX package.
bool _isEmbeddedWorkbook(String name) =>
    name.startsWith('word/embeddings/') && name.endsWith('.xlsx');

/// The entry names of the corpus package [zip], in archive order.
List<String> docxCorpusPartNames(Uint8List zip) =>
    readXlsxBytes(zip).keys.toList();

/// The tokens the insert mutation puts into a part: markup, entities,
/// relationship ids and numbers that the DOCX parsers treat specially.
final List<String> _tokens = <String>[
  '<',
  '>',
  '&',
  '"',
  '</w:p>',
  '<w:p>',
  '<w:r>',
  '<w:t>',
  '</w:t>',
  '<w:t xml:space="preserve">',
  '<w:pStyle w:val="Heading1"/>',
  '<w:rStyle w:val=""/>',
  '<w:tab/>',
  '<w:br w:type="page"/>',
  '<w:sectPr/>',
  '<w:body>',
  '<w:tbl>',
  '<w:sdt>',
  ' r:id="rId999"',
  ' Target="../../x.xml"',
  ' TargetMode="External"',
  '<!DOCTYPE a>',
  '<![CDATA[',
  '&#0;',
  '&#xD800;',
  '_x0000_',
  '99999999999999999999',
  '<w:r>' * 300,
];

/// The tokens of the insert mutation, for the other DOCX fuzzers (the
/// template fuzz, `test/docx/support/template_fuzz.dart`).
List<String> get docxFuzzTokens => List<String>.unmodifiable(_tokens);

/// The attribute mutation (`_replaceAttributeValue`), for the other DOCX
/// fuzzers.
const PartMutation docxAttributeMutation = _replaceAttributeValue;

/// How many of the operations of a case, out of eight plus this many, are
/// the attribute mutation: a share of about one in three, so that every
/// seed of the gate reaches the styles and numbering parts.
const int _attributeShare = 5;

/// The values the attribute mutation writes: text where a number is read,
/// a number past every range, a bare sign and a unit the readers do not
/// take.
const List<String> _attributeValues = <String>[
  'abc',
  '99999999999999999999',
  '-',
  '1in',
];

/// The attributes of the `w` prefix whose values the typed codecs read as
/// numbers, enumerations or flags: the ones the attribute mutation prefers.
const Set<String> typedAttributes = <String>{
  'val',
  'w',
  'left',
  'right',
  'start',
  'end',
  'hanging',
  'firstLine',
  'before',
  'after',
  'line',
  'lineRule',
  'sz',
  'szCs',
  'pos',
  'space',
  'color',
  'fill',
  'themeColor',
  'themeShade',
  'themeTint',
  'ilvl',
  'numId',
  'type',
  'leader',
  'ascii',
  'hAnsi',
  'eastAsia',
  'cs',
  'hRule',
  'firstRow',
  'lastRow',
  'firstColumn',
  'lastColumn',
  'noHBand',
  'noVBand',
};

/// Whether the part [name] holds typed properties: the main part, the
/// styles part, the numbering part and the document properties parts
/// ([_propertiesPart]).
bool _typedPart(String name) =>
    name == 'word/document.xml' ||
    name == 'word/styles.xml' ||
    name == 'word/numbering.xml' ||
    _propertiesPart(name);

/// Whether the part [name] is a document properties part, under `docProps/`,
/// whose values are element text as much as attributes.
bool _propertiesPart(String name) => name.startsWith('docProps/');

/// Replaces the value of one `w:` attribute of [part], by one of
/// [_attributeValues].
///
/// It runs only on a part that holds typed properties ([_typedPart]) when
/// the document has one, and chooses uniformly among the `w:` attributes
/// named in [typedAttributes], among all `w:` attributes when it holds none,
/// and among all attributes when it holds no `w:` attribute. A part without
/// an attribute gets a token inserted instead, as the digit mutation does.
/// The description reads `replace <attribute> at <offset> with "<value>"`.
///
/// A document properties part ([_propertiesPart]) keeps its values in element
/// text (`<cp:revision>3</cp:revision>`, `<vt:i4>1</vt:i4>`) as much as in
/// attributes, so there the choice is uniform among every attribute and every
/// element's text, and a text replaced reads
/// `replace text at <offset> with "<value>"`.
(String, List<int>) _replaceAttributeValue(
  String name,
  Uint8List part,
  Xorshift32 random,
) {
  final String text = latin1.decode(part);
  if (_propertiesPart(name)) return _replacePropertyValue(text, part, random);
  final List<RegExpMatch> all = RegExp(
    r'([\w:.-]+)="([^"]*)"',
  ).allMatches(text).toList();
  final List<RegExpMatch> w = <RegExpMatch>[
    for (final RegExpMatch m in all)
      if (m.group(1)!.startsWith('w:')) m,
  ];
  final List<RegExpMatch> typed = <RegExpMatch>[
    for (final RegExpMatch m in w)
      if (typedAttributes.contains(m.group(1)!.substring(2))) m,
  ];
  final List<RegExpMatch> found = typed.isNotEmpty
      ? typed
      : w.isNotEmpty
      ? w
      : all;
  if (found.isEmpty) {
    final int at = random.nextInt(part.length + 1);
    return (
      'insert "abc" at $at',
      <int>[
        ...part.sublist(0, at),
        ...latin1.encode('abc'),
        ...part.sublist(at),
      ],
    );
  }
  final RegExpMatch match = found[random.nextInt(found.length)];
  final String value =
      _attributeValues[random.nextInt(_attributeValues.length)];
  final int from = match.start + match.group(1)!.length + 2;
  return (
    'replace ${match.group(1)} at $from with "$value"',
    <int>[
      ...part.sublist(0, from),
      ...latin1.encode(value),
      ...part.sublist(match.end - 1),
    ],
  );
}

/// Replaces one attribute value or element text of the properties part
/// [part] (as [text]) by one of [_attributeValues], chosen uniformly; a part
/// with neither gets a token inserted, as [_replaceAttributeValue] does.
(String, List<int>) _replacePropertyValue(
  String text,
  Uint8List part,
  Xorshift32 random,
) {
  final List<({String what, int from, int to})> values =
      <({String what, int from, int to})>[
        for (final RegExpMatch m in RegExp(
          r'([\w:.-]+)="([^"]*)"',
        ).allMatches(text))
          (
            what: m.group(1)!,
            from: m.start + m.group(1)!.length + 2,
            to: m.end - 1,
          ),
        for (final RegExpMatch m in RegExp(r'>([^<]+)<').allMatches(text))
          (what: 'text', from: m.start + 1, to: m.end - 1),
      ];
  if (values.isEmpty) {
    final int at = random.nextInt(part.length + 1);
    return (
      'insert "abc" at $at',
      <int>[
        ...part.sublist(0, at),
        ...latin1.encode('abc'),
        ...part.sublist(at),
      ],
    );
  }
  final ({String what, int from, int to}) chosen =
      values[random.nextInt(values.length)];
  final String value =
      _attributeValues[random.nextInt(_attributeValues.length)];
  return (
    'replace ${chosen.what} at ${chosen.from} with "$value"',
    <int>[
      ...part.sublist(0, chosen.from),
      ...latin1.encode(value),
      ...part.sublist(chosen.to),
    ],
  );
}

/// The first [count] cases of [seed], each one mutation of one corpus
/// entry, chosen and mutated as `mutationCases` describes.
///
/// Lazy, and the same for the same arguments every time.
Iterable<FuzzCase> docxFuzzCases(int seed, int count) {
  final List<({String name, Uint8List bytes})> corpus = docxFuzzCorpus();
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
    tokens: _tokens,
    extra: List<PartMutation>.filled(_attributeShare, _replaceAttributeValue),
    extraParts: _typedPart,
  );
}

/// Cases for the parts of the corpus that the seeded ones left alone: for each
/// part name not in [mutated], five mutations of that part, one by each
/// operation on bytes, in the first entry that has it.
///
/// A small part of one entry among fifty is chosen seldom: to reach one 80 byte
/// picture by chance took over 3,000 cases a seed. These make sure that every
/// part is mutated without that cost. Their seed is 0.
Iterable<FuzzCase> docxRarePartCases(Set<String> mutated) sync* {
  final Xorshift32 random = Xorshift32(0);
  final Set<String> seen = mutated.toSet();
  int index = 0;
  for (final ({String name, Uint8List bytes}) entry in docxFuzzCorpus()) {
    final Map<String, Uint8List> parts = readXlsxBytes(entry.bytes);
    for (final String name in parts.keys) {
      if (!seen.add(name)) continue;
      for (int operation = 0; operation < 5; operation++) {
        final (String what, List<int> bytes) = mutateBytes(
          parts[name]!,
          operation,
          random,
          _tokens,
        );
        yield (
          seed: 0,
          index: index++,
          mutation: '${entry.name} $name: $what',
          bytes: buildZipOrdered(<(String, List<int>)>[
            for (final MapEntry<String, Uint8List> e in parts.entries)
              (e.key, e.key == name ? bytes : e.value),
          ], store: true),
        );
      }
    }
  }
}

/// Opens [bytes], renders every warning in English, German and Turkish,
/// reads the body, the styles, the numbering and the document properties
/// with every typed property, every picture, hyperlink and bookmark, edits
/// what loaded, saves, and opens the saved bytes again.
///
/// Returns normally or throws [DocxReadException], and only from `open`,
/// from loading the body, the styles, the numbering or the properties (the
/// first access to `body`, `blocks`, `styles`, `numbering` or `properties`),
/// from a story's blocks (a header or footer part that cannot be read) or the
/// edit of that story (the footer paragraph added), from a hyperlink added
/// while the styles part cannot be read, from a save that finds a story's
/// relationships part unreadable once a picture or link was added to it
/// (plan D5, Ruling H; the walk then takes them out and saves again), or from
/// an edit of a part that could not be used (`DocxStyles.ensure` on a styles
/// part whose content is not what it says, `properties` set on a properties
/// part whose root is not one): a file that opens but has such a part is
/// saved anyway (the part is copied as it was), and the first exception is
/// rethrown after the save and the reopen. Anything else thrown by `open`
/// or those steps is a defect and propagates at once.
///
/// Every content control of what loaded is read and edited
/// ([docxEditControls]): its title, tag, lock and value, where only the
/// [StateError]s and [ArgumentError]s the setters document may come out, and
/// the saved body must hold every control with the values the model had.
///
/// Every table of contents is read and, when it says it can be, updated, and
/// one is inserted before the first block ([docxEditContents]); the saved body
/// must hold the entries the model had.
///
/// Every chart of what loaded is read (its frame, view and typed form), then
/// the body's are resized, replaced and removed in turn ([docxEditCharts]);
/// nothing may come out of those edits. Every table of what loaded is read
/// (its properties, its rows' and its cells', the grid, nested tables), then
/// gets a row added and merges over a range of its cells; only
/// [ArgumentError] may come out of those edits.
/// A table the file left without rows is a read one: the save writes it as
/// read and throws no [StateError].
///
/// Reading a property or an accessor of what loaded throws nothing,
/// whatever the file holds: a [DocxReadException] from there is a defect
/// too, for the loading is guarded apart from the reading. When styles and
/// numbering both opened, `styles.ensure(DocxBuiltInStyle.heading1)` and
/// `numbering.addBulletList()` run before the save. When the properties
/// loaded, they are set to [fuzzProperties]. A paragraph added to the body
/// and the one added to the last section's footer each get a picture, a
/// chart ([fuzzChart]), a content control of each kind, a bookmark pair and two hyperlinks (`_addInlines`).
///
/// The model makes nothing worse: `save()` may throw nothing, the saved
/// bytes must open, and their body, styles and numbering must load unless
/// the input's did not; the styles then hold the id `ensure` returned, the
/// numbering has one instance more, the body (and the footer, when its
/// edits were saved) holds the picture, chart (read back typed), bookmark and
/// link added, and the
/// properties hold the title set. A failure there is a [StateError]
/// naming the step, so a [DocxReadException] from a later step cannot pass
/// for a refused file.
void exerciseDocx(Uint8List bytes) {
  final DocxDocument doc = DocxDocument.open(bytes);
  DocxReadException? first;
  void refused(DocxReadException e) => first ??= e;
  DocxBody? body;
  List<DocxBlock>? blocks;
  DocxStyles? styles;
  DocxNumbering? numbering;
  _guard(() {
    body = doc.body;
    blocks = body!.blocks.toList();
  }, refused);
  _guard(() => styles = doc.styles, refused);
  _guard(() => numbering = doc.numbering, refused);
  OfficeProperties? properties;
  _guard(() => properties = doc.properties, refused);
  bool propertiesSet = false;
  if (properties != null) {
    _readProperties(properties!);
    try {
      doc.properties = fuzzProperties;
      propertiesSet = true;
    } on DocxReadException catch (e) {
      // A part whose root is not a properties part cannot take the value.
      if (e.reason != DocxReadFailure.malformedXml ||
          doc.properties != properties) {
        throw StateError('setting properties that loaded threw: $e');
      }
      refused(e);
    }
  }
  Set<_StoryKey> refusedStories = <_StoryKey>{};
  int sectionCount = 0;
  DocxParagraph? storyEdit;
  bool linkAdded = false;
  bool footerLinks = false;
  if (blocks != null) {
    _walk(blocks!);
    docxEditCharts(blocks!);
    docxEditTables(blocks!);
    docxEditControls(blocks!);
    docxEditContents(doc, refused);
    final DocxParagraph added = body!.addParagraph('x')..addRun('y');
    linkAdded = _addInlines(added, stylesReadable: styles != null, refused);
    final ({
      Set<_StoryKey> refused,
      int count,
      DocxParagraph? footer,
      bool footerLinks,
    })
    read = _sections(doc, refused, stylesReadable: styles != null);
    refusedStories = read.refused;
    sectionCount = read.count;
    storyEdit = read.footer;
    footerLinks = read.footerLinks;
  }
  if (styles != null) _readStyles(styles!);
  final int instancesBefore = numbering == null
      ? 0
      : _readNumbering(numbering!);
  String? ensured;
  bool listAdded = false;
  if (styles != null && numbering != null) {
    _guard(() {
      ensured = styles!.ensure(DocxBuiltInStyle.heading1);
      numbering!.addBulletList();
      listAdded = true;
    }, refused);
  }
  for (final DocxWarning warning in doc.warnings) {
    for (final OfficeLocale locale in OfficeLocale.values) {
      warning.message(locale);
    }
  }
  final List<String>? controls = blocks == null
      ? null
      : docxControlValues(body!);
  final List<String>? contents = blocks == null
      ? null
      : docxContentsValues(body!);
  Uint8List saved;
  try {
    saved = doc.save().bytes;
  } on DocxReadException catch (e) {
    // Ruling H: a link or picture built in a story whose relationships part
    // cannot be read makes the save throw, naming that relationships part.
    // Without them it must save.
    if (storyEdit == null || !_storyRelationshipsPart(e.part)) {
      throw StateError('save() threw: $e');
    }
    refused(e);
    while (storyEdit.inlines.length > 1) {
      storyEdit.removeInlineAt(storyEdit.inlines.length - 1);
    }
    storyEdit = null;
    try {
      saved = doc.save().bytes;
    } on Object catch (e) {
      throw StateError('save() without the story edits threw: $e');
    }
  } on Object catch (e) {
    throw StateError('save() threw: $e');
  }
  _reopen(
    saved,
    bodyReadable: blocks != null,
    stylesReadable: styles != null,
    numberingReadable: numbering != null,
    ensuredId: ensured,
    instancesAfter: listAdded ? instancesBefore + 1 : null,
    refusedStories: refusedStories,
    sectionCount: sectionCount,
    propertiesLoaded: properties != null,
    propertiesSet: propertiesSet,
    linkAdded: linkAdded,
    footerLinked: storyEdit != null && footerLinks,
    controls: controls,
    contents: contents,
  );
  if (first != null) throw first!;
}

/// Whether [part] names the relationships part of a story: a `.rels` part
/// in a `_rels` folder, not the package root's.
bool _storyRelationshipsPart(String? part) =>
    part != null &&
    part != '/_rels/.rels' &&
    RegExp(r'/_rels/[^/]+\.rels$').hasMatch(part);

/// The properties the walk sets on a document whose properties loaded.
final OfficeProperties fuzzProperties = OfficeProperties(
  title: 'Fuzzed',
  creator: 'jet_office',
  revision: 7,
  created: DateTime.utc(2026, 11, 8),
  custom: const <String, Object>{'Fuzz': 1, 'Flag': true},
);

/// The url of the hyperlinks the walk adds.
const String fuzzUrl = 'https://example.com/fuzz';

/// The name of the bookmark the walk adds.
const String fuzzBookmark = 'Fuzz_mark';

/// Adds to [paragraph] a picture of `png4x2`, a bookmark pair named
/// [fuzzBookmark] around it, a chart of [fuzzChart] named [fuzzChartName], a
/// content control of each kind ([_addControls]) and, unless the styles could not be read, hyperlinks to
/// [fuzzUrl] and to that bookmark, then a picture inside nothing else.
///
/// Nothing of it may throw, except [DocxReadException] from a hyperlink when
/// the styles part cannot be read ([stylesReadable] false), which goes to
/// [onRefusal]. Returns whether the hyperlinks were added.
bool _addInlines(
  DocxParagraph paragraph,
  void Function(DocxReadException) onRefusal, {
  required bool stylesReadable,
}) {
  final DocxBookmarkStart start = paragraph.addBookmarkStart(fuzzBookmark);
  paragraph.addPicture(
    OfficeImage(png4x2),
    widthPt: 30,
    name: 'Fuzz picture',
    description: 'Fuzzed',
  );
  paragraph.addBookmarkEnd(start);
  paragraph.addChart(DocxChart(fuzzChart, name: fuzzChartName));
  _addControls(paragraph);
  try {
    paragraph
      ..addHyperlink('link', url: fuzzUrl, tooltip: 'Fuzz')
      ..addHyperlink('back', anchor: fuzzBookmark);
  } on DocxReadException catch (e) {
    if (stylesReadable) {
      throw StateError('adding a hyperlink with readable styles threw: $e');
    }
    onRefusal(e);
    return false;
  }
  return true;
}

/// Reads every field of [p].
void _readProperties(OfficeProperties p) => <Object?>[
  p.title,
  p.subject,
  p.creator,
  p.keywords,
  p.description,
  p.lastModifiedBy,
  p.category,
  p.company,
  p.manager,
  p.contentStatus,
  p.revision,
  p.application,
  p.created,
  p.modified,
  for (final MapEntry<String, Object> e in p.custom.entries)
    '${e.key}=${e.value}',
  p.hashCode,
  p == p,
].toString();

/// A story of a section: its index, its type and whether it is a header.
typedef _StoryKey = (int, DocxHeaderFooterType, bool);

/// Reads every section of [doc], every typed value of each, `evenAndOddHeaders`
/// and all six stories (blocks, inlines and fields); then sets the result text
/// of every field of the body and the stories, adds a paragraph to the last
/// section's footer, and adds a section.
///
/// Reading a section value or what a story loaded throws nothing: only the
/// load, `h.blocks`, may throw [DocxReadException], for a part that cannot be
/// read, and that goes to [onRefusal] and the story's key to the returned set
/// (a story that inherits a refused part is refused too). The edit of the last
/// footer may throw it only when that story's own load was refused; anything
/// else, an [ArgumentError] included, propagates. Returns the refused stories
/// and the number of sections read.
({Set<_StoryKey> refused, int count, DocxParagraph? footer, bool footerLinks})
_sections(
  DocxDocument doc,
  void Function(DocxReadException) onRefusal, {
  required bool stylesReadable,
}) {
  final Set<_StoryKey> refused = <_StoryKey>{};
  doc.evenAndOddHeaders;
  final List<DocxField> fields = <DocxField>[];
  _fields(doc.body.blocks.toList(), fields);
  final List<DocxSection> sections = doc.sections;
  for (int i = 0; i < sections.length; i++) {
    final DocxSection section = sections[i];
    <Object?>[
      section.pageSize,
      section.margins,
      section.columns,
      section.start,
      section.titlePage,
      section.verticalAlignment,
      section.pageNumbering,
      section.lineNumbering,
      section.textWidthPt,
    ].toString();
    for (final DocxHeaderFooter h in <DocxHeaderFooter>[
      section.header,
      section.firstHeader,
      section.evenHeader,
      section.footer,
      section.firstFooter,
      section.evenFooter,
    ]) {
      <Object?>[h.type, h.isHeader, h.isInherited].toString();
      List<DocxBlock>? blocks;
      if (!_guard(() => blocks = h.blocks.toList(), onRefusal)) {
        refused.add((i, h.type, h.isHeader));
        continue;
      }
      _walk(blocks!);
      docxEditControls(blocks!);
      _fields(blocks!, fields);
    }
  }
  for (final DocxField field in fields) {
    field.resultText = 'x';
    field.text;
  }
  final DocxHeaderFooter footer = sections.last.footer;
  DocxParagraph? added;
  try {
    added = footer.addParagraph('footer');
  } on DocxReadException catch (e) {
    final _StoryKey key = (
      sections.length - 1,
      DocxHeaderFooterType.primary,
      false,
    );
    if (!refused.contains(key)) {
      throw StateError('adding to a footer that loaded threw: $e');
    }
    onRefusal(e);
  }
  final bool links =
      added != null &&
      _addInlines(added, onRefusal, stylesReadable: stylesReadable);
  doc.body.addSection();
  return (
    refused: refused,
    count: sections.length,
    footer: added,
    footerLinks: links,
  );
}

/// Adds every field of [blocks], tables and nested fields included, to [out].
void _fields(List<DocxBlock> blocks, List<DocxField> out) {
  void inline(DocxInline i) {
    if (i is DocxHyperlink) i.inlines.forEach(inline);
    if (i is DocxInlineContentControl) i.inlines.forEach(inline);
    if (i is! DocxField) return;
    out.add(i);
    i.result.forEach(inline);
  }

  for (final DocxBlock block in blocks) {
    if (block is DocxParagraph) block.inlines.forEach(inline);
    if (block is DocxBlockContentControl) _fields(block.blocks.toList(), out);
    if (block is! DocxTable) continue;
    for (final DocxTableRow row in block.rows) {
      for (final DocxTableCell cell in row.cells) {
        _fields(cell.blocks.toList(), out);
      }
    }
  }
}

/// Runs [action]; a [DocxReadException] goes to [onRefusal] and the result
/// is false, anything else propagates.
bool _guard(
  void Function() action,
  void Function(DocxReadException) onRefusal,
) {
  try {
    action();
    return true;
  } on DocxReadException catch (e) {
    e.toString();
    onRefusal(e);
    return false;
  }
}

/// Reads every block, inline and run content of [blocks], and every typed
/// property of its paragraphs and runs.
void _walk(List<DocxBlock> blocks) {
  for (final DocxBlock block in blocks) {
    block.toString();
    if (block is DocxTable) {
      _table(block);
      continue;
    }
    if (block is DocxBlockContentControl) {
      _controlValue(block);
      _walk(block.blocks.toList());
      continue;
    }
    if (block is! DocxParagraph) continue;
    block.text;
    block.style;
    _paragraph(block.properties);
    block.inlines.forEach(_inline);
  }
}

/// Reads [inline] and, for a field, its instruction and what is in its result,
/// for a hyperlink, its url, anchor, tooltip and inlines, and for a content
/// control, its members and inlines.
void _inline(DocxInline inline) {
  inline.text;
  inline.toString();
  if (inline is DocxField) {
    inline.instruction;
    inline.name;
    inline.result.forEach(_inline);
  }
  if (inline is DocxBookmarkStart) {
    <Object?>[inline.id, inline.name].toString();
  }
  if (inline is DocxBookmarkEnd) {
    <Object?>[inline.id, inline.start].toString();
  }
  if (inline is DocxHyperlink) {
    <Object?>[inline.url, inline.anchor, inline.tooltip].toString();
    inline.inlines.forEach(_inline);
  }
  if (inline is DocxInlineContentControl) {
    _controlValue(inline);
    inline.inlines.forEach(_inline);
  }
  if (inline is! DocxRun) return;
  inline.style;
  _run(inline.properties);
  for (final DocxRunContent content in inline.content) {
    content.toString();
    if (content is DocxPicture) {
      final OfficeImage? image = content.image;
      <Object?>[
        content.widthPt,
        content.heightPt,
        content.name,
        content.description,
        image?.format,
        image?.bytes.length,
      ].toString();
    }
    if (content is DocxChartDrawing) {
      final DocxChart? typed = content.typed;
      <Object?>[
        content.widthPt,
        content.heightPt,
        content.name,
        content.description,
        content.floating,
        content.view?.kind,
        content.view?.series.length,
        content.view?.title,
        typed?.chart.kind,
        typed?.widthPt,
        typed?.name,
      ].toString();
    }
  }
}

/// The chart the walk adds and replaces charts with: a column chart of two
/// series over three categories.
final Chart fuzzChart = Chart(
  kind: ChartKind.column,
  series: <ChartSeries>[
    for (final (String name, List<double?> values) in <(String, List<double?>)>[
      ('North', <double?>[1, 2, 3]),
      ('South', <double?>[4, 5, 6]),
    ])
      ChartSeries(
        name: ChartData<String>(values: <String?>[name]),
        categories: ChartData<Object>(values: <Object?>['a', 'b', 'c']),
        values: ChartData<double>(values: values),
      ),
  ],
);

/// The name of the chart the walk adds.
const String fuzzChartName = 'Fuzz chart';

/// Edits every chart of the runs of [blocks] (cells and nested tables
/// included), in turn: the first is resized to 100 by 80 points, the second
/// replaced by [fuzzChart], the third removed, and so on. The index is a
/// chart's and the size and chart are valid, so none of the errors those
/// edits document may come out, whatever the file holds: anything thrown
/// propagates. Returns the number of edits made.
int docxEditCharts(List<DocxBlock> blocks) {
  int n = 0;
  void run(DocxRun r) {
    for (int i = 0; i < r.content.length; i++) {
      if (r.content[i] is! DocxChartDrawing) continue;
      switch (n++ % 3) {
        case 0:
          r.resizeChartAt(i, widthPt: 100, heightPt: 80);
        case 1:
          r.replaceChartAt(i, fuzzChart);
        default:
          r.removeChartAt(i);
          i--;
      }
    }
  }

  void inline(DocxInline i) {
    if (i is DocxRun) run(i);
    if (i is DocxHyperlink) i.inlines.forEach(inline);
    if (i is DocxInlineContentControl) i.inlines.toList().forEach(inline);
    if (i is DocxField) i.result.forEach(inline);
  }

  void walk(List<DocxBlock> blocks) {
    for (final DocxBlock block in blocks) {
      if (block is DocxParagraph) block.inlines.toList().forEach(inline);
      if (block is DocxBlockContentControl) walk(block.blocks.toList());
      if (block is! DocxTable) continue;
      for (final DocxTableRow row in block.rows) {
        for (final DocxTableCell cell in row.cells) {
          walk(cell.blocks.toList());
        }
      }
    }
  }

  walk(blocks);
  return n;
}

/// Every member of [control], as one line. Reading them throws nothing.
String _controlValue(DocxContentControl control) => <Object?>[
  control.type.name,
  control.title,
  control.tag,
  control.lock.name,
  control.isShowingPlaceholder,
  control.isBound,
  control.isChecked,
  control.date,
  control.text,
  for (final DocxContentControlItem item in control.items)
    '${item.text}=${item.value}',
].toString();

/// The values of every content control of [body], in document order, all but
/// its id, which a save may give it anew.
List<String> docxControlValues(DocxBody body) => <String>[
  for (final DocxContentControl c in body.contentControls) _controlValue(c),
];

/// Edits the tables of contents of [doc], and returns how many it updated or
/// added: each one that says it can be updated is, which must not throw and
/// must leave nothing for a second update, each other one must refuse with a
/// [StateError], and a new one with a title goes before the first block, which
/// may throw only a [DocxReadException], for a styles or settings part that
/// cannot be read; that goes to [onRefusal].
int docxEditContents(
  DocxDocument doc,
  void Function(DocxReadException) onRefusal,
) {
  int edits = 0;
  for (final DocxTableOfContents table in doc.body.tablesOfContents.toList()) {
    if (table.canUpdate) {
      table.updateEntries();
      if (table.updateEntries()) {
        throw StateError('a second update changed ${table.instruction}');
      }
      edits++;
      continue;
    }
    final String before = docxContentsValues(doc.body).join('\n');
    bool refused = false;
    try {
      table.updateEntries();
    } on StateError {
      refused = true;
    }
    if (!refused || docxContentsValues(doc.body).join('\n') != before) {
      throw StateError('${table.instruction} was updated, or changed');
    }
  }
  final int tables = doc.body.tablesOfContents.length;
  try {
    final DocxTableOfContents added = doc.body.insertTableOfContents(
      0,
      title: 'Fuzz contents',
    );
    edits++;
    if (doc.body.tablesOfContents.length != tables + 1 ||
        added.updateEntries()) {
      throw StateError('the table added is not there, or was behind');
    }
  } on DocxReadException catch (e) {
    if (doc.body.tablesOfContents.length != tables) {
      throw StateError('a refused table was added: $e');
    }
    onRefusal(e);
  }
  return edits;
}

/// What each table of contents of [body] holds: its instruction and entries.
List<String> docxContentsValues(DocxBody body) => <String>[
  for (final DocxTableOfContents t in body.tablesOfContents)
    <String>[
      t.instruction,
      for (final DocxContentsEntry e in t.entries)
        '${e.level}|${e.text}|${e.anchor}|${e.pageText}',
    ].join('\n'),
];

/// Edits every content control of [blocks] (those in cells and in other
/// controls included): its title, its tag, its lock and its value, by the
/// setter of its kind. A control that holds others keeps its content every
/// second time, so theirs are saved too. Every setter that is not of its kind
/// must throw [StateError] and change nothing.
///
/// Only the documented errors are taken, each where it is documented: anything
/// else propagates, and a value that does not read back, a control that still
/// shows a prompt or is still bound after a write is a [StateError]. Returns
/// how many controls got a value.
int docxEditControls(List<DocxBlock> blocks) {
  int n = 0;
  int edits = 0;

  void refused(DocxContentControl c, String what, void Function() edit) {
    final String before = _controlValue(c);
    try {
      edit();
    } on StateError {
      if (_controlValue(c) == before) return;
      throw StateError('$what was refused but changed the control');
    }
    throw StateError('$what took on a ${c.type.name} control');
  }

  void check(DocxContentControl c, bool holds, String what) {
    if (!holds || c.isShowingPlaceholder || c.isBound) {
      throw StateError('$what did not take: ${_controlValue(c)}');
    }
    edits++;
  }

  void edit(DocxContentControl c, {required bool holdsControls}) {
    final int turn = n++;
    c
      ..title = turn.isEven ? 'T$turn' : null
      ..tag = turn % 3 == 0 ? null : 'tag$turn'
      ..lock = DocxContentControlLock
          .values[turn % DocxContentControlLock.values.length];
    final DocxContentControlType type = c.type;
    final bool list =
        type == DocxContentControlType.comboBox ||
        type == DocxContentControlType.dropDownList;
    final bool date = type == DocxContentControlType.date;
    final bool text =
        list ||
        date ||
        type == DocxContentControlType.plainText ||
        type == DocxContentControlType.richText;
    final bool box = type == DocxContentControlType.checkBox;
    if (!text) refused(c, 'setText', () => c.setText('x'));
    if (!list) refused(c, 'selectItem', () => c.selectItem('x'));
    if (!date) refused(c, 'setDate', () => c.setDate(DateTime(2026, 12, 16)));
    if (!box) refused(c, 'isChecked', () => c.isChecked = true);
    if (holdsControls && turn.isOdd) return;
    if (box) {
      final bool value = !c.isChecked!;
      c.isChecked = value;
      check(c, c.isChecked == value, 'isChecked');
    } else if (date) {
      c.setDate(DateTime(2026, 12, 16, 13, 45));
      check(c, c.date == DateTime.utc(2026, 12, 16), 'setDate');
    } else if (list && c.items.isNotEmpty) {
      final DocxContentControlItem item = c.items.last;
      c.selectItem(item.text);
      // Another item may have this one's text as its value.
      check(
        c,
        c.items.any(
          (DocxContentControlItem i) =>
              i.text == c.text && (i.text == item.text || i.value == item.text),
        ),
        'selectItem',
      );
    } else if (type == DocxContentControlType.dropDownList) {
      try {
        c.selectItem('x');
      } on ArgumentError {
        return;
      }
      throw StateError('selectItem took an item the list does not have');
    } else if (text) {
      c.setText(turn.isEven ? 'set $turn' : 'first\nsecond');
      check(
        c,
        c.text == (turn.isEven ? 'set $turn' : 'first\nsecond'),
        'setText',
      );
    }
  }

  // Each returns whether what it walked holds a control.
  bool inline(DocxInline i) {
    final List<DocxInline> held = switch (i) {
      DocxHyperlink() => i.inlines,
      DocxField() => i.result,
      DocxInlineContentControl() => i.inlines,
      _ => const <DocxInline>[],
    };
    bool found = false;
    for (final DocxInline h in held.toList()) {
      if (inline(h)) found = true;
    }
    if (i is! DocxInlineContentControl) return found;
    edit(i, holdsControls: found);
    return true;
  }

  bool walk(List<DocxBlock> blocks) {
    bool found = false;
    for (final DocxBlock block in blocks) {
      switch (block) {
        case DocxParagraph():
          for (final DocxInline i in block.inlines.toList()) {
            if (inline(i)) found = true;
          }
        case DocxTable():
          for (final DocxTableRow row in block.rows) {
            for (final DocxTableCell cell in row.cells) {
              if (walk(cell.blocks.toList())) found = true;
            }
          }
        case DocxBlockContentControl():
          edit(block, holdsControls: walk(block.blocks.toList()));
          found = true;
        case DocxOpaqueBlock():
          break;
      }
    }
    return found;
  }

  walk(blocks);
  return edits;
}

/// Adds to [paragraph] a content control of each kind the model creates, with
/// [fuzzControlTitle] as title; nothing of it may throw.
void _addControls(DocxParagraph paragraph) {
  const List<DocxContentControlItem> items = <DocxContentControlItem>[
    DocxContentControlItem('One', value: '1'),
    DocxContentControlItem('Two', value: '2'),
  ];
  for (final DocxNewContentControl control in <DocxNewContentControl>[
    DocxNewContentControl.plainText('a\nb', title: fuzzControlTitle),
    DocxNewContentControl.richText('rich', title: fuzzControlTitle),
    DocxNewContentControl.checkBox(checked: true, title: fuzzControlTitle),
    DocxNewContentControl.dropDownList(
      items,
      selected: '2',
      title: fuzzControlTitle,
    ),
    DocxNewContentControl.comboBox(items, text: 'x', title: fuzzControlTitle),
    DocxNewContentControl.date(
      DateTime(2026, 12, 16),
      format: 'dd.MM.yyyy',
      language: 'tr-TR',
      title: fuzzControlTitle,
    ),
  ]) {
    paragraph.addContentControl(control);
  }
}

/// The title of the content controls the walk adds.
const String fuzzControlTitle = 'Fuzz control';

/// What the controls [_addControls] adds show, in order.
const List<String> _controlTexts = <String>[
  'a\nb',
  'rich',
  '\u2612',
  'Two',
  'x',
  '16.12.2026',
];

/// Reads every typed property of [table], its rows and its cells, and walks
/// the blocks of each cell, nested tables included.
void _table(DocxTable table) {
  final DocxTableProperties p = table.properties;
  <Object?>[
    p.style,
    p.width,
    p.layout,
    p.alignment,
    p.indentationPt,
    p.borders,
    p.cellMargins,
    p.look,
    table.gridColumnsPt,
  ].toString();
  for (final DocxTableRow row in table.rows) {
    final DocxTableRowProperties r = row.properties;
    <Object?>[r.height, r.cantSplit, r.repeatAsHeader, row.isHeader].toString();
    for (final DocxTableCell cell in row.cells) {
      final DocxTableCellProperties c = cell.properties;
      <Object?>[
        c.width,
        c.gridSpan,
        c.verticalMerge,
        c.verticalAlignment,
        c.shading,
        c.borders,
        c.textDirection,
        cell.toString(),
      ].toString();
      _walk(cell.blocks.toList());
    }
  }
}

/// Edits every table of [blocks] and of the cells below them: a row added,
/// then merges over a range of what loaded (the whole table, its first
/// rows and columns, its last cell, its first row, its first column).
///
/// Only [ArgumentError] may come out of the calls, for a table whose grid
/// or rows do not allow the edit; anything else, a [RangeError] too, is a
/// defect and propagates. Returns how many rows and merges took.
({int rows, int merges}) docxEditTables(List<DocxBlock> blocks) {
  int rows = 0;
  int merges = 0;
  for (final DocxBlock block in blocks) {
    if (block is DocxBlockContentControl) {
      final ({int rows, int merges}) held = docxEditTables(
        block.blocks.toList(),
      );
      rows += held.rows;
      merges += held.merges;
    }
    if (block is! DocxTable) continue;
    final int columns = block.gridColumnsPt?.length ?? 0;

    /// Whether [edit] took. A [RangeError] is a bug inside the model: every
    /// argument here is in range or refused with a plain [ArgumentError].
    bool attempt(void Function() edit) {
      try {
        edit();
        return true;
      } on RangeError {
        rethrow;
      } on ArgumentError {
        // The table's shape does not allow it, as the API documents.
        return false;
      }
    }

    if (attempt(() => block.addRow(<String?>['x', null]))) rows++;
    final int last = block.rows.length - 1;
    for (final (int, int, int, int) range in <(int, int, int, int)>[
      (0, 0, last, columns - 1),
      (0, 0, 1, 1),
      (last, columns - 1, last, columns - 1),
      (0, 0, 0, columns - 1),
      (0, 0, last, 0),
    ]) {
      final bool merged = attempt(
        () => block.mergeCells(
          firstRow: range.$1,
          firstColumn: range.$2,
          lastRow: range.$3,
          lastColumn: range.$4,
        ),
      );
      if (merged) merges++;
    }
    for (final DocxTableRow row in block.rows) {
      for (final DocxTableCell cell in row.cells) {
        final ({int rows, int merges}) nested = docxEditTables(
          cell.blocks.toList(),
        );
        rows += nested.rows;
        merges += nested.merges;
      }
    }
  }
  return (rows: rows, merges: merges);
}

/// Reads the defaults, every style and every typed property of [styles].
void _readStyles(DocxStyles styles) {
  _paragraph(styles.defaults.paragraphProperties);
  _run(styles.defaults.runProperties);
  for (final DocxStyle style in styles.styles) {
    <Object?>[
      style.id,
      style.type,
      style.name,
      style.basedOn,
      style.next,
      style.link,
      style.uiPriority,
      style.quickFormat,
      style.isDefault,
      style.isCustom,
    ].toString();
    _paragraph(style.paragraphProperties);
    _run(style.runProperties);
    if (style.id case final String id) styles.byId(id);
    styles.byName(style.name ?? '');
  }
}

/// Reads every level, instance and override of [numbering]; returns how
/// many instances it lists.
int _readNumbering(DocxNumbering numbering) {
  for (final DocxAbstractNumbering abstract in numbering.abstractNumberings) {
    abstract.id.toString();
    for (final DocxNumberingLevel level in abstract.levels) {
      <Object?>[
        level.format,
        level.text,
        level.start,
        level.alignment,
        level.indentation,
        level.bulletFont,
      ].toString();
    }
  }
  for (final DocxNumberingInstance instance in numbering.instances) {
    <Object?>[
      instance.id,
      instance.abstractId,
      instance.abstractNumbering,
      numbering.instanceById(instance.id),
      instance.ref(),
    ].toString();
    for (final DocxLevelOverride o in instance.overrides) {
      o.startOverride.toString();
    }
  }
  return numbering.instances.length;
}

void _paragraph(DocxParagraphProperties p) => <Object?>[
  p.style,
  p.alignment,
  p.indentation,
  p.spacing,
  p.keepWithNext,
  p.keepLines,
  p.pageBreakBefore,
  p.widowControl,
  p.outlineLevel,
  p.borders,
  p.shading,
  p.tabs,
  p.numbering,
].toString();

void _run(DocxRunProperties r) => <Object?>[
  r.style,
  r.fonts,
  r.bold,
  r.italic,
  r.caps,
  r.smallCaps,
  r.strike,
  r.doubleStrike,
  r.color,
  r.characterSpacingPt,
  r.sizePt,
  r.highlight,
  r.underline,
  r.shading,
  r.verticalAlign,
  r.language,
].toString();

/// Throws a [StateError] unless [blocks] of the saved [story] hold the
/// picture, the chart (typed), the content controls and the bookmark that [_addInlines] added and, when [linkAdded],
/// its hyperlink to [fuzzUrl].
void _checkAdded(
  String story,
  List<DocxBlock> blocks, {
  required bool linkAdded,
}) {
  bool picture = false;
  bool chart = false;
  bool bookmark = false;
  bool link = false;
  final List<String> controls = <String>[];
  void inline(DocxInline i) {
    if (i is DocxBookmarkStart && i.name == fuzzBookmark) bookmark = true;
    if (i is DocxHyperlink) {
      if (i.url == fuzzUrl) link = true;
      i.inlines.forEach(inline);
    }
    if (i is DocxInlineContentControl) {
      if (i.title == fuzzControlTitle) controls.add(i.text);
      i.inlines.forEach(inline);
    }
    if (i is DocxField) i.result.forEach(inline);
    if (i is! DocxRun) return;
    for (final DocxRunContent c in i.content) {
      if (c is DocxChartDrawing && c.name.startsWith(fuzzChartName)) {
        if (c.typed?.chart.kind != ChartKind.column) {
          throw StateError('the saved chart of the $story reads untyped');
        }
        chart = true;
      }
      if (c is DocxPicture && c.name.startsWith('Fuzz picture')) {
        if (c.image != OfficeImage(png4x2)) {
          throw StateError('the saved picture of the $story shows no image');
        }
        picture = true;
      }
    }
  }

  void walk(List<DocxBlock> blocks) {
    for (final DocxBlock block in blocks) {
      if (block is DocxParagraph) block.inlines.forEach(inline);
      if (block is DocxBlockContentControl) walk(block.blocks.toList());
      if (block is! DocxTable) continue;
      for (final DocxTableRow row in block.rows) {
        for (final DocxTableCell cell in row.cells) {
          walk(cell.blocks.toList());
        }
      }
    }
  }

  walk(blocks);
  if ('$controls' != '$_controlTexts') {
    throw StateError('the saved $story holds the added controls $controls');
  }
  if (!picture || !chart || !bookmark || (linkAdded && !link)) {
    throw StateError(
      'the saved $story lacks what was added: picture $picture, '
      'chart $chart, bookmark $bookmark, link $link',
    );
  }
}

/// Opens [saved] and loads its body, styles and numbering; only a part
/// that the input could not read ([bodyReadable], [stylesReadable],
/// [numberingReadable] false) may throw a [DocxReadException]. Anything
/// else is a [StateError].
///
/// A story of the saved document may throw [DocxReadException] from its
/// blocks only when the same story of the input did ([refusedStories], by
/// section index; the section added by the walk, at [sectionCount] or later,
/// inherits from the last one read).
///
/// When [controls] is not null the body's content controls must read back
/// with those values ([docxControlValues]).
///
/// When [ensuredId] is not null the styles must hold that id; when
/// [instancesAfter] is not null the numbering must list that many
/// instances.
void _reopen(
  Uint8List saved, {
  required bool bodyReadable,
  required bool stylesReadable,
  required bool numberingReadable,
  required String? ensuredId,
  required int? instancesAfter,
  required Set<_StoryKey> refusedStories,
  required int sectionCount,
  required bool propertiesLoaded,
  required bool propertiesSet,
  required bool linkAdded,
  required bool footerLinked,
  required List<String>? controls,
  required List<String>? contents,
}) {
  final DocxDocument again;
  try {
    again = DocxDocument.open(saved);
  } on Object catch (e) {
    throw StateError('opening the saved document threw: $e');
  }
  void load(String what, bool readable, void Function() read) {
    try {
      read();
    } on DocxReadException catch (e) {
      if (readable) throw StateError('the saved $what threw: $e');
    } on Object catch (e) {
      throw StateError('the saved $what threw: $e');
    }
  }

  load('body', bodyReadable, () {
    final List<DocxBlock> blocks = again.body.blocks.toList();
    _walk(blocks);
    if (bodyReadable) _checkAdded('body', blocks, linkAdded: linkAdded);
    if (controls == null) return;
    final List<String> read = docxControlValues(again.body);
    for (int i = 0; i < controls.length || i < read.length; i++) {
      final String? before = controls.elementAtOrNull(i);
      final String? after = read.elementAtOrNull(i);
      if (before == after) continue;
      throw StateError('content control $i was $before and reads $after');
    }
    final String tables = docxContentsValues(again.body).join('\n');
    if (tables != contents!.join('\n')) {
      throw StateError('the contents tables were $contents and read $tables');
    }
  });
  if (footerLinked) {
    try {
      _checkAdded(
        'footer',
        again.sections[sectionCount - 1].footer.blocks.toList(),
        linkAdded: true,
      );
    } on StateError {
      rethrow;
    } on Object catch (e) {
      throw StateError('reading the saved footer threw: $e');
    }
  }
  try {
    final OfficeProperties p = again.properties;
    _readProperties(p);
    if (propertiesSet && p.title != fuzzProperties.title) {
      throw StateError('the saved title is "${p.title}", not "Fuzzed"');
    }
  } on DocxReadException catch (e) {
    // Properties that loaded load again, set or not (a refused set leaves the
    // parts as read).
    if (propertiesLoaded) throw StateError('the saved properties threw: $e');
  } on StateError {
    rethrow;
  } on Object catch (e) {
    throw StateError('the saved properties threw: $e');
  }
  if (bodyReadable) {
    final List<DocxSection> sections = again.sections;
    for (int i = 0; i < sections.length; i++) {
      final DocxSection section = sections[i];
      final int read = i < sectionCount ? i : sectionCount - 1;
      for (final DocxHeaderFooter h in <DocxHeaderFooter>[
        section.header,
        section.firstHeader,
        section.evenHeader,
        section.footer,
        section.firstFooter,
        section.evenFooter,
      ]) {
        List<DocxBlock> blocks;
        try {
          blocks = h.blocks.toList();
        } on DocxReadException catch (e) {
          if (refusedStories.contains((read, h.type, h.isHeader))) continue;
          throw StateError('the saved story ${h.type} of section $i threw: $e');
        } on Object catch (e) {
          throw StateError('the saved story of section $i threw: $e');
        }
        try {
          _walk(blocks);
        } on Object catch (e) {
          throw StateError('walking the saved story of section $i threw: $e');
        }
      }
    }
  }
  load('styles', stylesReadable, () {
    final DocxStyles styles = again.styles;
    _readStyles(styles);
    if (ensuredId != null && styles.byId(ensuredId) == null) {
      throw StateError('the style "$ensuredId" ensure returned is missing');
    }
  });
  load('numbering', numberingReadable, () {
    final int count = _readNumbering(again.numbering);
    if (instancesAfter != null && count != instancesAfter) {
      throw StateError('$count instances, not $instancesAfter');
    }
  });
}
