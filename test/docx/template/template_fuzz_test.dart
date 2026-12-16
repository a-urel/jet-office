// Fuzzes DocxTemplate (decision 0024, T1 to T3): seeded mutations of
// templates whose tags are split as Word splits them, of merge fields, of
// sections and of the template fill's hard cases, with tags and switches
// inserted into their text. Only DocxReadException may come out of opening a
// template or filling it; the filled file must read back and write no
// drawing, revision or content control id twice, and data that names
// nothing must give the template back. The same cases run on the VM and in
// Chrome.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../support/event_loop.dart';
import '../../support/timing.dart';
import '../support/template_fuzz.dart';

/// The seeds the quality gate fuzzes, each with [_cases] cases.
const List<int> _seeds = <int>[1, 2, 3, 4];

/// The cases per seed in the quality gate.
const int _cases = 300;

/// Adler-32 of every case's mutation and bytes, computed once on the VM. The
/// Chrome leg compares it, which proves both get the same cases. A change to
/// the corpus (the `t1_*`, `t2_*` and `t3_*` templates, `t3_pictures`,
/// `t3_anchored`, `c3_template`, `d7_template` and the fill data's pictures among them,
/// `template_documents.dart`, `t3_documents.dart`, `sectionsByHand`), to the
/// mutations or to the `package:archive` version resolved changes it.
const int _casesDigest = 2809790354;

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

void main() {
  test('the corpus is the fourteen templates, and each opens and fills', () {
    final List<({String name, Uint8List bytes})> corpus = templateFuzzCorpus();
    expect(
      <String>[for (final c in corpus) c.name],
      <String>[
        't1_template',
        't1_merge_fields',
        'word_split_header',
        'word_split_kinds',
        't2_template',
        't2_nested_template',
        'sections_by_hand',
        't3_invoice_template',
        't3_contract_template',
        't3_pictures_template',
        't3_anchored_template',
        'c3_template',
        'd7_template',
        'd8_template',
      ],
    );
    for (final ({String name, Uint8List bytes}) entry in corpus) {
      expect(DocxTemplate(entry.bytes).tags, isNotEmpty, reason: entry.name);
      exerciseTemplate(entry.bytes, exact: true);
    }
  });

  test('the cases are the pinned ones, the same on every platform', () {
    final StringBuffer all = StringBuffer();
    for (final int seed in _seeds) {
      for (final FuzzCase c in templateFuzzCases(seed, _cases)) {
        all.writeln('${c.mutation} ${_adler32(c.bytes)}');
      }
    }
    expect(_adler32(utf8.encode(all.toString())), _casesDigest);
  });

  test('the cases insert tags, switches, alt texts and control tags into the '
      'story parts', () {
    final List<String> mutations = <String>[
      for (final int seed in _seeds)
        for (final FuzzCase c in templateFuzzCases(seed, _cases)) c.mutation,
    ];
    expect(
      mutations.where((String m) => m.contains(' in w:t at ')),
      isNotEmpty,
    );
    expect(
      mutations.where((String m) => m.contains(' in w:instrText at ')),
      isNotEmpty,
    );
    expect(
      mutations.where((String m) => m.contains('word/header1.xml: insert')),
      isNotEmpty,
    );
    expect(
      mutations.where((String m) => m.contains('word/footer1.xml: insert')),
      isNotEmpty,
    );
    for (final String attribute in <String>['descr', 'name']) {
      expect(
        mutations.where(
          (String m) => m.contains('word/document.xml: set $attribute '),
        ),
        isNotEmpty,
        reason: attribute,
      );
    }
    expect(
      mutations.where((String m) => m.contains('word/header1.xml: set ')),
      isNotEmpty,
    );
    for (final String part in <String>['document', 'header1']) {
      expect(
        mutations.where((String m) => m.contains('word/$part.xml: set w:tag ')),
        isNotEmpty,
        reason: part,
      );
    }
    expect(
      mutations.where((String m) => m.contains('"{{logo}}" of wp:docPr')),
      isNotEmpty,
    );
  });

  // One test per seed, so the timeout bounds one seed's cases and not all
  // four, which passed it on a busy machine.
  group('mutated templates raise only DocxReadException', () {
    for (final int seed in _seeds) {
      test('seed $seed', () async {
        final List<String> failures = <String>[];
        final EventLoopBreather breather = EventLoopBreather();
        int refused = 0;
        for (final FuzzCase c in templateFuzzCases(seed, _cases)) {
          final Stopwatch watch = Stopwatch()..start();
          try {
            exerciseTemplate(c.bytes);
          } on DocxReadException {
            // A file problem, reported as the template promises.
            refused++;
          } on Object catch (e) {
            failures.add('seed ${c.seed} case ${c.index} (${c.mutation}): $e');
          }
          // A case over the bound runs again, as a busy machine can slow one
          // run; only a case slow in every run is a hang.
          final Duration? hang = confirmedHang(watch.elapsed, () {
            try {
              exerciseTemplate(c.bytes);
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
        printOnFailure('$refused of $_cases refused');
        expect(failures, isEmpty);
        // Most cases must reach the fill, not stop at a refused file.
        expect(refused, lessThan(_cases ~/ 2));
      }, timeout: const Timeout(Duration(minutes: 4)));
    }
  });
}
