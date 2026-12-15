// Tests the arguments and the pubspecs of tool/consume_check.sh: how an app
// outside the workspace takes the jet packages (decision 0031, point 3). The
// check itself needs Flutter, git and pub.dev and is run by hand.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

const String _sha = '0123456789abcdef0123456789abcdef01234567';

/// Each jet package and its path in the repository, in the app's order.
const Map<String, String> _paths = <String, String>{
  'jet_charts_flutter': 'packages/jet_charts_flutter',
  'jet_charts_core': 'packages/jet_charts_core',
  'jet_core': 'packages/jet_core',
  'jet_office': '.',
};

const List<String> _cores = <String>['jet_charts_core', 'jet_core'];

ProcessResult _run(List<String> args) =>
    Process.runSync('bash', <String>['tool/consume_check.sh', ...args]);

String _pubspec(String form) {
  final ProcessResult result = _run(<String>['--pubspec', form, _sha]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return result.stdout as String;
}

/// The lines of the top-level [section] of [pubspec]; empty without one.
String _section(String pubspec, String section) =>
    RegExp(
      '^$section:\n((?:(?:  .*)?\n)*)',
      multiLine: true,
    ).firstMatch(pubspec)?[1] ??
    '';

/// The git entries of a [section]: package name to its url, path and ref.
Map<String, Map<String, String>> _gitEntries(String section) {
  final RegExp entry = RegExp(
    r'^  (\w+):\n    git:\n      url: (\S+)\n      path: (\S+)\n      ref: (\S+)$',
    multiLine: true,
  );
  return <String, Map<String, String>>{
    for (final RegExpMatch m in entry.allMatches(section))
      m[1]!: <String, String>{'url': m[2]!, 'path': m[3]!, 'ref': m[4]!},
  };
}

/// The entries of a [section] that name a version.
Map<String, String> _hostedEntries(String section) => <String, String>{
  for (final RegExpMatch m in RegExp(
    r'^  (\w+): (\S+)$',
    multiLine: true,
  ).allMatches(section))
    m[1]!: m[2]!,
};

/// Expects [entries] to be exactly [names], at one url and the sha, each at
/// its path.
void _expectGit(
  Map<String, Map<String, String>> entries,
  Iterable<String> names,
) {
  expect(entries.keys, names);
  expect(
    entries.values.map((Map<String, String> e) => e['url']).toSet(),
    hasLength(1),
  );
  for (final MapEntry<String, Map<String, String>> e in entries.entries) {
    expect(e.value['path'], _paths[e.key], reason: e.key);
    expect(e.value['ref'], _sha, reason: e.key);
  }
}

void main() {
  test('overrides: four packages by git, the two cores overridden', () {
    final String pubspec = _pubspec('overrides');
    final String dependencies = _section(pubspec, 'dependencies');
    _expectGit(_gitEntries(dependencies), _paths.keys);
    expect(_hostedEntries(dependencies), isEmpty);
    final String overrides = _section(pubspec, 'dependency_overrides');
    _expectGit(_gitEntries(overrides), _cores);
    expect(_hostedEntries(overrides), isEmpty);
  });

  test('hosted: the cores by version, the other two by git', () {
    final String pubspec = _pubspec('hosted');
    final String dependencies = _section(pubspec, 'dependencies');
    _expectGit(_gitEntries(dependencies), <String>[
      'jet_charts_flutter',
      'jet_office',
    ]);
    expect(_hostedEntries(dependencies), <String, String>{
      for (final String core in _cores)
        core:
            '^${RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(File('packages/$core/pubspec.yaml').readAsStringSync())![1]}',
    });
    expect(pubspec, isNot(contains('dependency_overrides')));
  });

  test('git: four packages by git and no overrides', () {
    final String pubspec = _pubspec('git');
    final String dependencies = _section(pubspec, 'dependencies');
    _expectGit(_gitEntries(dependencies), _paths.keys);
    expect(_hostedEntries(dependencies), isEmpty);
    expect(pubspec, isNot(contains('dependency_overrides')));
  });

  test('each listed path holds the package of that name', () {
    for (final MapEntry<String, String> e in _paths.entries) {
      expect(
        File('${e.value}/pubspec.yaml').readAsStringSync(),
        startsWith('name: ${e.key}\n'),
      );
    }
  });

  test('unusable arguments are refused with exit 2 and a usage line', () {
    for (final List<String> args in <List<String>>[
      <String>[],
      <String>['0123456'],
      <String>['jet-2026-12-14'],
      <String>[_sha.toUpperCase()],
      <String>[_sha, _sha],
      <String>['--published'],
      <String>['--published', 'jet-2026-12-14'],
      <String>['--pubspec', _sha],
      <String>['--pubspec', 'path', _sha],
      <String>['--pubspec', 'hosted'],
      <String>['--pubspec', 'hosted', '0123456'],
      <String>['--pubspec', 'git', 'jet-2026-12-14'],
      <String>['--other', _sha],
    ]) {
      final ProcessResult result = _run(args);
      expect(result.exitCode, 2, reason: '$args');
      expect(result.stderr, contains('usage: tool/consume_check.sh'));
    }
  });

  test('a full sha that is no commit here is refused with exit 2', () {
    for (final List<String> args in <List<String>>[
      <String>['f' * 40],
      <String>['--published', 'f' * 40],
    ]) {
      final ProcessResult result = _run(args);
      expect(result.exitCode, 2, reason: '$args');
      expect(result.stderr, contains('no such commit'));
    }
  });
}
