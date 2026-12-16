// Updates the table of contents of random documents (plan D8, Task 3.3): the
// text, the bookmarks and the sections around the field stay, a second update
// changes nothing, the saved entries read back, and the update can be undone
// and redone. The same documents run on the VM and in Chrome. Longer runs:
// `dart run tool/fuzz_docx.dart --contents`.
import 'dart:convert';

import 'package:test/test.dart';

import '../../support/event_loop.dart';
import '../../support/fuzz_mutations.dart' show FuzzCase;
import '../support/contents_random.dart';

/// The seeds the quality gate runs, each with [_cases] documents.
const List<int> _seeds = <int>[1, 2, 3, 4];

/// The documents per seed in the quality gate.
const int _cases = 150;

/// Adler-32 of every document's shape and bytes, computed once on the VM; the
/// Chrome leg compares it.
const int _casesDigest = 351485446;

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
      for (final FuzzCase c in contentsCases(seed, _cases)) {
        all.writeln('${c.mutation} ${_adler32(c.bytes)}');
      }
    }
    expect(_adler32(utf8.encode(all.toString())), _casesDigest);
  });

  group('updating the table of a random document keeps what is around it', () {
    for (final int seed in _seeds) {
      test('seed $seed', () async {
        final List<String> failures = <String>[];
        final EventLoopBreather breather = EventLoopBreather();
        int updated = 0;
        for (final FuzzCase c in contentsCases(seed, _cases)) {
          try {
            if (exerciseContents(c.bytes) == ContentsOutcome.updated) updated++;
          } on Object catch (e) {
            failures.add('seed ${c.seed} case ${c.index} (${c.mutation}): $e');
          }
          // Chrome runs every suite on this thread: give the others a turn.
          await breather.breathe();
        }
        expect(failures, isEmpty);
        expect(updated, greaterThan(_cases ~/ 2));
      }, timeout: const Timeout(Duration(minutes: 4)));
    }
  });
}
