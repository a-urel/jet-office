// Tests the rule that ties a core's output to its version (decision 0031,
// point 4): tool/src/release_rule.dart and its command, tool/release_rule.dart.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

import '../../tool/src/release_rule.dart';

const ReleaseChange _same = ReleaseChange.same;
const ReleaseChange _changed = ReleaseChange.changed;
const ReleaseChange _broken = ReleaseChange.broken;

/// The problems of a release after `0.1.0` of both packages.
List<String> _after(
  String coreNow,
  String chartsNow,
  ReleaseChange core,
  ReleaseChange charts, {
  String was = '0.1.0',
}) => releaseProblems(
  coreWas: was,
  coreNow: coreNow,
  chartsWas: was,
  chartsNow: chartsNow,
  core: core,
  charts: charts,
);

/// One problem, about [package], naming every one of [parts].
Matcher _one(String package, [List<String> parts = const <String>[]]) =>
    equals(<Matcher>[
      allOf(<Matcher>[startsWith('$package '), ...parts.map(contains)]),
    ]);

ProcessResult _run(List<String> args) => Process.runSync(
  Platform.resolvedExecutable,
  <String>['tool/release_rule.dart', ...args],
);

void main() {
  group('releaseProblems', () {
    test('asks nothing of a release that changed nothing', () {
      expect(_after('0.1.0', '0.1.0', _same, _same), isEmpty);
      expect(_after('0.1.1', '0.1.1', _same, _same), isEmpty);
    });

    test('asks for the next minor when a layout changed', () {
      expect(
        _after('0.1.0', '0.1.0', _same, _changed),
        _one('jet_charts_core', <String>['0.2.0']),
      );
      expect(
        _after('0.1.0', '0.1.1', _same, _changed),
        _one('jet_charts_core', <String>['0.2.0']),
      );
    });

    test('allows a change with a raised minor or major', () {
      expect(_after('0.1.0', '0.2.0', _same, _changed), isEmpty);
      expect(_after('0.1.0', '0.2.0-dev.1', _same, _broken), isEmpty);
      expect(_after('0.2.0', '0.2.0', _changed, _changed), isEmpty);
      expect(_after('0.1.0', '1.0.0', _same, _changed), isEmpty);
    });

    test('asks for both minors when jet_core changed', () {
      expect(
        _after('0.2.0', '0.1.1', _changed, _same),
        _one('jet_charts_core', <String>['0.2.0', 'jet_core']),
      );
      expect(
        _after('0.2.0', '0.1.1', _broken, _same),
        _one('jet_charts_core', <String>['0.2.0', 'jet_core']),
      );
      expect(
        _after('0.1.1', '0.2.0', _changed, _changed),
        _one('jet_core', <String>['0.2.0']),
      );
      expect(_after('0.1.0', '0.1.0', _changed, _changed), <Matcher>[
        startsWith('jet_core '),
        startsWith('jet_charts_core '),
      ]);
    });

    test('refuses a version that went backwards', () {
      expect(
        _after('0.0.9', '0.1.0', _same, _same),
        _one('jet_core', <String>['backwards']),
      );
      expect(
        _after('0.1.0-dev.1', '0.1.0', _same, _same),
        _one('jet_core', <String>['backwards']),
      );
      expect(
        _after('0.1.0-dev.9', '0.1.0', _same, _same, was: '0.1.0-dev.10'),
        _one('jet_core', <String>['backwards']),
      );
      expect(
        _after('0.1.0-dev.10', '0.1.0', _same, _same, was: '0.1.0-dev.9'),
        isEmpty,
      );
    });

    test('asks for the major from 1.0.0 on, as a caret range does', () {
      expect(
        _after('1.2.0', '1.3.0', _same, _changed, was: '1.2.0'),
        _one('jet_charts_core', <String>['2.0.0']),
      );
      expect(_after('1.2.0', '2.0.0', _same, _changed, was: '1.2.0'), isEmpty);
    });

    test('throws on a version it cannot read', () {
      for (final String bad in <String>['', '0.1', 'v0.1.0', '0.1.0+1']) {
        expect(
          () => _after(bad, '0.1.0', _same, _same),
          throwsFormatException,
          reason: bad,
        );
      }
    });
  });

  group('the command', () {
    test('exits 0 and prints nothing when the versions allow it', () {
      final ProcessResult r = _run(<String>[
        ...<String>['0.1.0', '0.1.1', '0.1.0', '0.2.0', 'same', 'changed'],
      ]);
      expect((r.exitCode, r.stdout), (0, ''), reason: '${r.stderr}');
    });

    test('exits 1 and prints each problem', () {
      final ProcessResult r = _run(<String>[
        ...<String>['0.1.0', '0.1.0', '0.1.0', '0.1.0', 'broken', 'changed'],
      ]);
      expect(r.exitCode, 1, reason: '${r.stderr}');
      expect((r.stdout as String).trim().split('\n'), <Matcher>[
        startsWith('jet_core '),
        startsWith('jet_charts_core '),
      ]);
    });

    test('exits 2 on arguments it does not understand', () {
      const List<String> good = <String>['0.1.0', '0.1.0', '0.1.0', '0.1.0'];
      for (final List<String> args in <List<String>>[
        <String>[],
        good,
        <String>[...good, 'same', 'other'],
        <String>[...good, 'same', 'same', 'same'],
        <String>['x', '0.1.0', '0.1.0', '0.1.0', 'same', 'same'],
      ]) {
        final ProcessResult r = _run(args);
        expect(r.exitCode, 2, reason: '$args');
        expect(r.stderr, contains('usage:'));
      }
    });
  });
}
