// Tests tool/consume_check.sh's pubspec: the four jet packages at one
// repository and one full commit sha, each at its own path (decision 0029,
// point 8). The check itself needs Flutter and git and is run by hand.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

const String _sha = '0123456789abcdef0123456789abcdef01234567';

ProcessResult _run(List<String> args) =>
    Process.runSync('bash', <String>['tool/consume_check.sh', ...args]);

/// The git entries of [pubspec]: package name to its url, path and ref.
Map<String, Map<String, String>> _gitEntries(String pubspec) {
  final RegExp entry = RegExp(
    r'^  (\w+):\n    git:\n      url: (\S+)\n      path: (\S+)\n      ref: (\S+)$',
    multiLine: true,
  );
  return <String, Map<String, String>>{
    for (final RegExpMatch m in entry.allMatches(pubspec))
      m[1]!: <String, String>{'url': m[2]!, 'path': m[3]!, 'ref': m[4]!},
  };
}

void main() {
  test('the app lists four packages at one url and one full sha', () {
    final ProcessResult result = _run(<String>['--pubspec', _sha]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final Map<String, Map<String, String>> entries = _gitEntries(
      result.stdout as String,
    );
    expect(entries.keys, <String>[
      'jet_charts_flutter',
      'jet_charts_core',
      'jet_core',
      'jet_office',
    ]);
    expect(
      entries.values.map((Map<String, String> e) => e['url']).toSet(),
      hasLength(1),
    );
    final Set<String?> refs = entries.values
        .map((Map<String, String> e) => e['ref'])
        .toSet();
    expect(refs, <String>{_sha});
    expect(refs.single, matches(RegExp(r'^[0-9a-f]{40}$')));
    expect(
      entries['jet_charts_flutter']!['path'],
      'packages/jet_charts_flutter',
    );
    expect(entries['jet_charts_core']!['path'], 'packages/jet_charts_core');
    expect(entries['jet_core']!['path'], 'packages/jet_core');
    expect(entries['jet_office']!['path'], '.');
  });

  test('each listed path holds the package of that name', () {
    final Map<String, Map<String, String>> entries = _gitEntries(
      _run(<String>['--pubspec', _sha]).stdout as String,
    );
    for (final MapEntry<String, Map<String, String>> e in entries.entries) {
      final String pubspec = File(
        '${e.value['path']}/pubspec.yaml',
      ).readAsStringSync();
      expect(pubspec, startsWith('name: ${e.key}\n'));
    }
  });

  test('a short sha, a tag or no argument is refused with exit 2', () {
    expect(_run(<String>['0123456']).exitCode, 2);
    expect(_run(<String>['jet-2026-12-14']).exitCode, 2);
    expect(_run(<String>[]).exitCode, 2);
    expect(_run(<String>[_sha.toUpperCase()]).exitCode, 2);
  });

  test('a full sha that is no commit here is refused with exit 2', () {
    expect(_run(<String>['f' * 40]).exitCode, 2);
  });
}
