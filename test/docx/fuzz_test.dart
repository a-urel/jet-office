import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../fixtures/m4_fixtures.dart' show png4x2;
import '../support/event_loop.dart';
import '../support/read_xlsx.dart';
import '../support/timing.dart';
import 'support/charts_document.dart';
import 'support/d7_documents.dart';
import 'support/d8_documents.dart';
import 'support/docx_fuzz.dart';
import 'support/drawings_document.dart';
import 'support/table_document.dart';

/// The seeds the quality gate fuzzes, each with [_cases] cases.
const List<int> _seeds = <int>[1, 2, 3, 4];

/// The cases per seed in the quality gate.
const int _cases = 1900;

/// The timeout of the tests that walk the corpus or every seed's cases and
/// await the breather between them. Awaiting lets the default 30 seconds run
/// out, which a synchronous test never notices: such a test takes up to 12
/// seconds on a free machine and took over a minute on a loaded one. Like the
/// seeds' timeout below it is no hang check.
const Timeout _walkTimeout = Timeout(Duration(minutes: 15));

/// The length and Adler-32 checksum of every corpus entry, computed once on
/// the VM. The Chrome leg compares them, which proves the corpus (and so
/// every seed's cases) is the same bytes in a browser. Every entry is
/// rebuilt stored, so none depends on the platform's deflater (decision
/// 0006). The bytes are those of the `package:archive` version resolved, so
/// a release that changes its ZIP layout changes them.
const Map<String, ({int length, int adler32})> _corpus =
    <String, ({int length, int adler32})>{
      'word_like': (length: 8453, adler32: 2713099753),
      'localized_word': (length: 8747, adler32: 3839375278),
      'd1_blank': (length: 26844, adler32: 977744039),
      'd1_paragraphs': (length: 27133, adler32: 3186070677),
      'd1_text_rules': (length: 27528, adler32: 1424365293),
      'd1_unicode': (length: 27239, adler32: 4169520655),
      'd1_large': (length: 227731, adler32: 1592063295),
      'd2_run_formatting': (length: 28625, adler32: 445085634),
      'd2_paragraph_formatting': (length: 28931, adler32: 1867241301),
      'd2_styles': (length: 33434, adler32: 239062779),
      'd2_lists': (length: 33284, adler32: 1929608764),
      'd3_basic': (length: 28845, adler32: 3066803131),
      'd3_header_row': (length: 70020, adler32: 3183794624),
      'd3_merges': (length: 30134, adler32: 2775992460),
      'd3_formatting': (length: 30246, adler32: 3404101736),
      'd3_nested': (length: 33071, adler32: 2045718154),
      'd4_sections': (length: 29750, adler32: 1806293741),
      'd4_headers': (length: 33335, adler32: 2013299904),
      'd4_fields': (length: 29559, adler32: 1228128671),
      'd5_pictures': (length: 34132, adler32: 745372615),
      'd5_links': (length: 29267, adler32: 492200954),
      'd5_properties': (length: 28838, adler32: 351789149),
      'd6_list': (length: 109543, adler32: 1758588635),
      'd6_list_landscape': (length: 94517, adler32: 3123984213),
      't1_values': (length: 28001, adler32: 336088688),
      't1_merge_fields': (length: 26667, adler32: 2366027467),
      't1_merge_fields_template': (length: 28487, adler32: 2668103445),
      't1_template': (length: 28864, adler32: 1319076355),
      't2_template': (length: 29718, adler32: 3762724552),
      't2_values': (length: 29123, adler32: 2094448540),
      't2_empty': (length: 27606, adler32: 1929503560),
      't2_nested_template': (length: 28156, adler32: 2151779193),
      't2_nested': (length: 30359, adler32: 2394640410),
      't3_invoice_template': (length: 35762, adler32: 2877251878),
      't3_invoice': (length: 41718, adler32: 1083602762),
      't3_contract_template': (length: 32296, adler32: 1308370221),
      't3_contract': (length: 34051, adler32: 1193556892),
      't3_pictures_template': (length: 40473, adler32: 386774438),
      't3_pictures': (length: 49003, adler32: 3491878917),
      't3_anchored_template': (length: 29180, adler32: 1960646471),
      't3_anchored': (length: 30073, adler32: 4278802350),
      't3_removed_comment_template': (length: 25787, adler32: 86545123),
      't3_removed_comment': (length: 25276, adler32: 2837441821),
      'c3_charts': (length: 126813, adler32: 2927380655),
      'c3_floating': (length: 43117, adler32: 2858338705),
      'c3_template_filled': (length: 73659, adler32: 1069765229),
      'd7_controls': (length: 37383, adler32: 455188549),
      'd7_template_filled': (length: 35061, adler32: 802719494),
      'd8_contents_word': (length: 37808, adler32: 2809352627),
      'tables_by_hand': (length: 9996, adler32: 2530907752),
      'sections_by_hand': (length: 10839, adler32: 3271755158),
      'drawings_by_hand': (length: 18633, adler32: 842550552),
      'charts_by_hand': (length: 46686, adler32: 1282192978),
      'ns0_prefix': (length: 1407, adler32: 3668097186),
      'default_namespace': (length: 1344, adler32: 3335628311),
      'no_override': (length: 1259, adler32: 3490218517),
      'libreoffice': (length: 6318, adler32: 1326981182),
      'google_docs': (length: 4167, adler32: 3568252968),
      'docm': (length: 2695, adler32: 1708433424),
      'google_docs_no_numbering': (length: 3626, adler32: 4219505065),
    };

/// Adler-32 of [data], in arithmetic that stays exact in a browser.
int _adler32(List<int> data) {
  int a = 1;
  int b = 0;
  for (final int byte in data) {
    a = (a + byte) % 65521;
    b = (b + a) % 65521;
  }
  return b * 65536 + a;
}

/// The names of the entries of [zip] that are not stored, at any depth: an
/// entry ending `.xlsx` is looked into too, as `<entry>/<nested entry>`.
List<String> _compressed(Uint8List zip) {
  final ByteData d = ByteData.sublistView(zip);
  int end = zip.length - 22;
  while (end >= 0 && d.getUint32(end, Endian.little) != 0x06054b50) {
    end--;
  }
  final Map<String, Uint8List> entries = readXlsxBytes(zip);
  final List<String> found = <String>[];
  int at = d.getUint32(end + 16, Endian.little);
  for (int n = d.getUint16(end + 10, Endian.little); n > 0; n--) {
    final int method = d.getUint16(at + 10, Endian.little);
    final int nameLength = d.getUint16(at + 28, Endian.little);
    final String name = String.fromCharCodes(
      zip.sublist(at + 46, at + 46 + nameLength),
    );
    if (method != 0) found.add(name);
    if (name.endsWith('.xlsx')) {
      found.addAll(<String>[
        for (final String inner in _compressed(entries[name]!)) '$name/$inner',
      ]);
    }
    at +=
        46 +
        nameLength +
        d.getUint16(at + 30, Endian.little) +
        d.getUint16(at + 32, Endian.little);
  }
  return found;
}

void main() {
  test('no corpus entry holds a deflated entry, at any depth', () {
    for (final ({String name, Uint8List bytes}) e in docxFuzzCorpus()) {
      expect(_compressed(e.bytes), isEmpty, reason: e.name);
    }
    final Uint8List charts = docxFuzzCorpus()
        .firstWhere(
          (({String name, Uint8List bytes}) e) => e.name == 'c3_charts',
        )
        .bytes;
    expect(
      readXlsxBytes(charts).keys.where((String k) => k.endsWith('.xlsx')),
      hasLength(6),
    );
  });

  test('charts_by_hand reads its charts, edits them and saves', () {
    final DocxDocument doc = DocxDocument.open(chartsByHandDocx());
    final List<DocxBlock> blocks = doc.body.blocks.toList();
    final List<DocxChartDrawing> charts = <DocxChartDrawing>[];
    void walk(List<DocxBlock> list) {
      for (final DocxBlock b in list) {
        if (b is DocxParagraph) {
          for (final DocxRun r in b.inlines.whereType<DocxRun>()) {
            charts.addAll(r.content.whereType<DocxChartDrawing>());
          }
        } else if (b is DocxTable) {
          for (final DocxTableRow row in b.rows) {
            for (final DocxTableCell cell in row.cells) {
              walk(cell.blocks);
            }
          }
        }
      }
    }

    walk(blocks);
    walk(doc.sections.single.header.blocks);
    expect(charts.map((DocxChartDrawing c) => c.name), <String>[
      'Grafik 1',
      'Grafik 2',
      'Cell chart',
      'Huge',
      'Not a chart',
      'Bad workbook',
      'Grafik 5',
    ]);
    expect(charts[1].floating, isTrue);
    expect(charts[1].typed, isNotNull, reason: "Excel's part reads typed");
    expect(charts[3].widthPt, greaterThan(1584), reason: 'read as written');
    expect(charts[3].heightPt, isNull, reason: 'a negative extent');
    expect(charts[4].view, isNull);
    expect(docxEditCharts(blocks), 6);
    expect(() => doc.save(), returnsNormally);
  });

  test('the content control edits take on d7_controls, and the saved file '
      'holds them', () {
    final DocxDocument doc = DocxDocument.open(d7ControlsDocx());
    final int controls = doc.body.contentControls.length;
    expect(controls, greaterThan(15));
    final int edits = docxEditControls(doc.body.blocks.toList());
    expect(edits, greaterThan(10));
    expect(
      docxControlValues(DocxDocument.open(doc.save().bytes).body),
      docxControlValues(doc.body),
    );
  });

  test('the contents edits take on d8_contents_word, and the saved file holds '
      'them', () {
    final DocxDocument doc = DocxDocument.open(d8ContentsWordDocx());
    // Two of its three tables can be updated, and one is added.
    expect(docxEditContents(doc, (DocxReadException e) => throw e), 3);
    final List<String> values = docxContentsValues(doc.body);
    expect(values, hasLength(4));
    expect(
      docxContentsValues(DocxDocument.open(doc.save().bytes).body),
      values,
    );
  });

  test('the table edits take on tables_by_hand', () {
    final ({int rows, int merges}) edits = docxEditTables(
      DocxDocument.open(tablesByHandDocx()).body.blocks.toList(),
    );
    expect(edits.rows, greaterThan(0));
    expect(edits.merges, greaterThan(0));
  });

  test('drawings_by_hand reads its pictures, links, bookmarks and '
      'properties', () {
    final DocxDocument doc = DocxDocument.open(drawingsByHandDocx());
    final List<DocxInline> inlines = <DocxInline>[];
    void collect(DocxInline i) {
      inlines.add(i);
      if (i is DocxHyperlink) i.inlines.forEach(collect);
      if (i is DocxField) i.result.forEach(collect);
    }

    for (final DocxBlock b in doc.body.blocks) {
      if (b is DocxParagraph) b.inlines.forEach(collect);
    }
    final List<DocxPicture> pictures = <DocxPicture>[
      for (final DocxRun r in inlines.whereType<DocxRun>())
        ...r.content.whereType<DocxPicture>(),
    ];
    expect(
      pictures.where((DocxPicture p) => p.image == OfficeImage(png4x2)),
      isNotEmpty,
    );
    expect(pictures.where((DocxPicture p) => p.image == null), isNotEmpty);
    expect(pictures.where((DocxPicture p) => p.widthPt == null), isNotEmpty);
    final List<DocxHyperlink> links = inlines
        .whereType<DocxHyperlink>()
        .toList();
    expect(
      links.map((DocxHyperlink l) => l.url),
      containsAll(<String?>['https://example.com/a?b=1&c=2', null]),
    );
    expect(links.map((DocxHyperlink l) => l.anchor), contains('Top'));
    final List<DocxBookmarkStart> starts = inlines
        .whereType<DocxBookmarkStart>()
        .toList();
    expect(starts.map((DocxBookmarkStart s) => s.id), contains(isNull));
    final DocxHeaderFooter header = doc.sections.single.header;
    final List<DocxInline> headerInlines = <DocxInline>[
      for (final DocxParagraph p in header.blocks.whereType<DocxParagraph>())
        ...p.inlines,
    ];
    expect(
      headerInlines.whereType<DocxHyperlink>().map((DocxHyperlink l) => l.url),
      contains('https://example.com/home'),
    );
    expect(
      headerInlines
          .whereType<DocxRun>()
          .expand((DocxRun r) => r.content)
          .whereType<DocxPicture>()
          .map((DocxPicture p) => p.image),
      contains(OfficeImage(png4x2)),
    );
    final OfficeProperties p = doc.properties;
    expect(p.title, 'Drawings');
    expect(p.revision, isNull);
    expect(p.created, isNull);
    expect(p.company, 'Acme');
    expect(p.custom['Text'], 'value');
    expect(p.custom.containsKey('Count'), isFalse);
    expect(
      doc.save().warnings.map((DocxWarning w) => w.code),
      contains(DocxWarningCode.propertyValueInvalid),
    );
  });

  test('the corpus is the pinned bytes, the same on every run', () {
    final List<({String name, Uint8List bytes})> first = docxFuzzCorpus();
    final List<({String name, Uint8List bytes})> second = docxFuzzCorpus();
    expect(<String>[for (final c in first) c.name], _corpus.keys.toList());
    for (int i = 0; i < first.length; i++) {
      final ({String name, Uint8List bytes}) entry = first[i];
      expect(second[i].bytes, entry.bytes, reason: entry.name);
      final ({int length, int adler32}) pinned = _corpus[entry.name]!;
      expect(entry.bytes.length, pinned.length, reason: entry.name);
      expect(_adler32(entry.bytes), pinned.adler32, reason: entry.name);
    }
  });

  test('a seed gives the same cases every time', () {
    final List<FuzzCase> first = docxFuzzCases(3, 20).toList();
    final List<FuzzCase> second = docxFuzzCases(3, 20).toList();
    for (int i = 0; i < first.length; i++) {
      expect(second[i].index, i);
      expect(second[i].mutation, first[i].mutation);
      expect(second[i].bytes, first[i].bytes, reason: first[i].mutation);
    }
  });

  test('every corpus entry opens and saves unmutated', () async {
    final EventLoopBreather breather = EventLoopBreather();
    for (final ({String name, Uint8List bytes}) entry in docxFuzzCorpus()) {
      exerciseDocx(entry.bytes);
      await breather.breathe();
    }
  }, timeout: _walkTimeout);

  test('typed attributes are replaced in the typed parts', () async {
    final EventLoopBreather breather = EventLoopBreather();
    final RegExp replacement = RegExp(r'replace w:(\w+) at \d+ with "(.*)"$');
    final Map<String, Map<String, int>> perPart = <String, Map<String, int>>{};
    final Set<String> values = <String>{};
    for (final int seed in _seeds) {
      final Set<String> hit = <String>{};
      for (final FuzzCase c in docxFuzzCases(seed, _cases)) {
        // Deriving the cases alone takes seconds: give other suites a turn.
        await breather.breathe();
        final RegExpMatch? m = replacement.firstMatch(c.mutation);
        if (m == null || !typedAttributes.contains(m.group(1))) continue;
        values.add(m.group(2)!);
        hit.add(mutatedPart(c.mutation)!);
        final Map<String, int> counts = perPart.putIfAbsent(
          mutatedPart(c.mutation)!,
          () => <String, int>{},
        );
        counts.update(m.group(1)!, (int n) => n + 1, ifAbsent: () => 1);
      }
      // Few corpus entries hold numbering, so it is required over all seeds.
      expect(
        hit,
        containsAll(<String>['word/document.xml', 'word/styles.xml']),
        reason: 'seed $seed',
      );
    }
    // The counts, for the report: replacements per part and attribute.
    printOnFailure('$perPart');
    expect(perPart.keys.toSet(), <String>{
      'word/document.xml',
      'word/styles.xml',
      'word/numbering.xml',
    });
    for (final MapEntry<String, Map<String, int>> e in perPart.entries) {
      expect(e.value['val'], greaterThan(0), reason: e.key);
      expect(e.value.length, greaterThanOrEqualTo(3), reason: e.key);
    }
    expect(values, <String>{'abc', '99999999999999999999', '-', '1in'});
  }, timeout: _walkTimeout);

  test(
    'values of the core, app and custom properties parts are replaced',
    () async {
      final EventLoopBreather breather = EventLoopBreather();
      final RegExp replacement = RegExp(r'replace [\w:.-]+ at \d+ with "');
      final Map<String, int> perPart = <String, int>{};
      for (final int seed in _seeds) {
        for (final FuzzCase c in docxFuzzCases(seed, _cases)) {
          await breather.breathe();
          final String? part = mutatedPart(c.mutation);
          if (part == null || !part.startsWith('docProps/')) continue;
          if (!replacement.hasMatch(c.mutation)) continue;
          perPart.update(part, (int n) => n + 1, ifAbsent: () => 1);
        }
      }
      printOnFailure('$perPart');
      for (final String part in <String>[
        'docProps/core.xml',
        'docProps/app.xml',
        'docProps/custom.xml',
      ]) {
        expect(perPart[part] ?? 0, greaterThan(0), reason: part);
      }
    },
    timeout: _walkTimeout,
  );

  test('every part name is mutated in some corpus entry, those no seed reaches '
      'by cases of their own', () async {
    final EventLoopBreather breather = EventLoopBreather();
    final Set<String> parts = <String>{
      for (final ({String name, Uint8List bytes}) entry in docxFuzzCorpus())
        ...docxCorpusPartNames(entry.bytes),
    };
    final Set<String> mutated = <String>{};
    for (final int seed in _seeds) {
      for (final FuzzCase c in docxFuzzCases(seed, _cases)) {
        final String? part = mutatedPart(c.mutation);
        if (part != null) mutated.add(part);
        await breather.breathe();
      }
    }
    final Set<String> rare = parts.difference(mutated);
    printOnFailure('$rare');
    // The seeds must reach nearly all of them; raise `_cases` otherwise.
    expect(rare.length, lessThanOrEqualTo(5));
    final List<FuzzCase> cases = docxRarePartCases(mutated).toList();
    expect(<String?>{
      for (final FuzzCase c in cases) mutatedPart(c.mutation),
    }, rare);
    final List<String> failures = <String>[];
    for (final FuzzCase c in cases) {
      try {
        exerciseDocx(c.bytes);
      } on DocxReadException {
        // A file problem, reported as the document promises.
      } on Object catch (e) {
        failures.add('rare case ${c.index} (${c.mutation}): $e');
      }
      await breather.breathe();
    }
    expect(failures, isEmpty);
  }, timeout: _walkTimeout);

  // One test per seed, so the timeout bounds one seed's cases: all four
  // shared six minutes and take over three on a free machine. One seed takes
  // about a minute there, spread evenly over its cases, and several under
  // heavy load, hence the timeout. It is no hang check: a single slow case is
  // reported by name below.
  group('mutated files raise only DocxReadException', () {
    for (final int seed in _seeds) {
      test('seed $seed', () async {
        final List<String> failures = <String>[];
        final EventLoopBreather breather = EventLoopBreather();
        for (final FuzzCase c in docxFuzzCases(seed, _cases)) {
          final Stopwatch watch = Stopwatch()..start();
          try {
            exerciseDocx(c.bytes);
          } on DocxReadException {
            // A file problem, reported as the document promises.
          } on Object catch (e) {
            failures.add('seed ${c.seed} case ${c.index} (${c.mutation}): $e');
          }
          // A case over the bound runs again, as a busy machine can slow one
          // run; only a case slow in every run is a hang.
          final Duration? hang = confirmedHang(watch.elapsed, () {
            try {
              exerciseDocx(c.bytes);
            } on Object {
              // Reported by the first run.
            }
          });
          if (hang != null) {
            failures.add(
              'seed ${c.seed} case ${c.index} (${c.mutation}): hang, '
              '${hang.inMilliseconds} ms',
            );
          }
          // Chrome runs every suite on this thread: give the others a turn.
          await breather.breathe();
        }
        expect(failures, isEmpty);
      }, timeout: const Timeout(Duration(minutes: 15)));
    }
  });
}
