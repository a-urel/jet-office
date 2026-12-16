// Fuzzes DocxTemplate with random templates from a grammar (plan D7, Task
// 4.3): well-formed documents in which content controls, sections, fields,
// links, insertions and tables hold each other at random. Opening and filling
// one throws nothing, the filled file reads back and repeats no id, data that
// names nothing gives the template back, and a tag Word split over runs fills
// as one in a single run does. The same documents run on the VM and in Chrome.
import 'dart:convert';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../support/event_loop.dart';
import '../../support/timing.dart';
import '../support/template_fuzz.dart' show FuzzCase;
import '../support/template_grammar.dart';

/// The seeds the quality gate runs, each with [_cases] documents.
const List<int> _seeds = <int>[1, 2, 3, 4];

/// The documents per seed in the quality gate.
const int _cases = 100;

/// Adler-32 of every document's outline and bytes, computed once on the VM;
/// the Chrome leg compares it. A change to the grammar, to the blank
/// document's parts or to the `package:archive` version resolved changes it.
const int _casesDigest = 4194789275;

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
  test('the documents are the pinned ones, the same on every platform', () {
    final StringBuffer all = StringBuffer();
    for (final int seed in _seeds) {
      for (final FuzzCase c in grammarCases(seed, _cases)) {
        all.writeln('${c.mutation} ${_adler32(c.bytes)}');
      }
    }
    expect(_adler32(utf8.encode(all.toString())), _casesDigest);
  });

  test('the documents nest controls, sections and fields in each other', () {
    final String outlines = <String>[
      for (final FuzzCase c in grammarCases(1, _cases)) c.mutation,
    ].join('\n');
    for (final String nested in <String>[
      r'sdt:\w+=\{\{[\w.]+\}\}\([^()]*sdt:', // a control in a placeholder
      r'#\w+\([^()]*sdt:\w+=', // a placeholder in a section
      r'sdt:\w+\([^()]*#\w+\(', // a section in a control
      r'#\w+\([^()]*field0 \)', // an empty merge field before a closing tag
      'tbl', '!open', '!crossed', 'link', 'ins',
    ]) {
      expect(outlines, matches(RegExp(nested)), reason: nested);
    }
  });

  group('a random template is filled, and given back by no data', () {
    for (final int seed in _seeds) {
      test('seed $seed', () async {
        final List<String> failures = <String>[];
        final EventLoopBreather breather = EventLoopBreather();
        int tags = 0;
        for (final FuzzCase c in grammarCases(seed, _cases)) {
          final Stopwatch watch = Stopwatch()..start();
          try {
            // Every document is well formed: not even DocxReadException.
            exerciseGrammar(c.bytes);
            if (DocxTemplate(c.bytes).tags.isNotEmpty) tags++;
          } on Object catch (e) {
            failures.add('seed ${c.seed} case ${c.index} (${c.mutation}): $e');
          }
          final Duration? hang = confirmedHang(watch.elapsed, () {
            try {
              exerciseGrammar(c.bytes);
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
        expect(tags, greaterThan(_cases ~/ 2));
      }, timeout: const Timeout(Duration(minutes: 4)));
    }
  });
}
