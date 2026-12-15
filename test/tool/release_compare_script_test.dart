// Tests the arguments of tool/release_compare.sh (decision 0031, point 5).
// The comparison itself lays out some 10,000 charts twice and is run by hand,
// before a release.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

ProcessResult _run(List<String> args) =>
    Process.runSync('bash', <String>['tool/release_compare.sh', ...args]);

void main() {
  test('anything but one known ref is refused with exit 2 and the usage', () {
    for (final List<String> args in <List<String>>[
      <String>[],
      <String>['HEAD', 'HEAD'],
      <String>[''],
      <String>['no-such-ref'],
      <String>['f' * 40],
      <String>['--all'],
      // A tree, not a commit.
      <String>['HEAD:tool'],
    ]) {
      final ProcessResult result = _run(args);
      expect(result.exitCode, 2, reason: '$args: ${result.stderr}');
      expect(result.stderr, contains('usage: tool/release_compare.sh <ref>'));
      expect(result.stdout, isEmpty, reason: '$args');
    }
  });
}
