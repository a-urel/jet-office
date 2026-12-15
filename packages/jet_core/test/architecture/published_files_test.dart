// Architecture guard: what goes to pub.dev with this package (the
// repository's decision 0031, point 7).
//
// `.pubignore` leaves out agent notes, docs, tests, tools and benchmarks; a new
// file at the package's top is decided on here, not shipped by accident; and
// what does ship links to a page that does not only by its URL. `jet_core` and
// `jet_charts_core` hold the same file.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

/// The lines of `.pubignore`.
const List<String> _ignored = <String>[
  '/AGENTS.md',
  '/CLAUDE.md',
  '/benchmark/',
  '/dart_test.yaml',
  '/docs/',
  '/test/',
  '/tool/',
];

/// The entries at the package's top that ship, and `.pubignore` itself.
const Set<String> _shipped = <String>{
  '.pubignore',
  'CHANGELOG.md',
  'LICENSE',
  'README.md',
  'analysis_options.yaml',
  'example',
  'lib',
  'pubspec.yaml',
};

/// A link to a page of the repository; its path from the root is group 1.
final RegExp _url = RegExp(
  r'https://github\.com/a-urel/jet-office/blob/main/([\w./-]*\w)',
);

/// A path or page that does not ship.
final RegExp _unshipped = RegExp(
  r'(?<!\w)(?:docs|test|tool|benchmark)/|\]\(\.\./|AGENTS\.md',
);

/// The lines of [files], a path and its text each, that name what does not
/// ship other than by its URL.
List<String> unshippedNames(Map<String, String> files) => <String>[
  for (final MapEntry<String, String> file in files.entries)
    for (final (int i, String line) in file.value.split('\n').indexed)
      if (line.replaceAll(_url, '').contains(_unshipped))
        '${file.key}:${i + 1}: ${line.trim()}',
];

/// The text files that ship and are read by people.
Map<String, String> _texts() => <String, String>{
  for (final String folder in <String>['lib', 'example'])
    if (Directory(folder).existsSync())
      for (final File f in Directory(
        folder,
      ).listSync(recursive: true).whereType<File>())
        f.path: f.readAsStringSync(),
  for (final String name in <String>['README.md', 'CHANGELOG.md'])
    name: File(name).readAsStringSync(),
};

void main() {
  test('.pubignore lists what stays in the repository', () {
    final File file = File('.pubignore');
    expect(file.existsSync(), isTrue, reason: 'no .pubignore');
    expect(file.readAsLinesSync(), _ignored);
  });

  test('every entry at the top is shipped or ignored on purpose', () {
    // Untracked files count: pub ships them too.
    final ProcessResult git = Process.runSync('git', <String>[
      'ls-files',
      '--cached',
      '--others',
      '--exclude-standard',
    ]);
    expect(git.exitCode, 0, reason: '${git.stderr}');
    final Set<String> entries = <String>{
      for (final String path in (git.stdout as String).trim().split('\n'))
        path.split('/').first,
    };
    expect(entries, containsAll(_shipped));
    expect(
      entries.difference(_shipped).difference(<String>{
        for (final String line in _ignored) line.replaceAll('/', ''),
      }),
      isEmpty,
      reason: 'add each to .pubignore or to what ships',
    );
  });

  test('unshippedNames flags a relative path and no URL', () {
    const String root = 'https://github.com/a-urel/jet-office/blob/main';
    expect(
      unshippedNames(<String, String>{
        'a.dart':
            '/// See `docs/x.md`.\n/// See [x]($root/packages/a/docs/x.md).\n'
            '/// The latest/first run, a tooltip.\n',
        'README.md':
            '[b](../../docs/b.md), AGENTS.md\n$root/AGENTS.md\n'
            '[c](../../README.md)\nbenchmark/c.dart\n',
        'c.dart': "import 'test/c.dart';\n/// $root/docs/c.md, `tool/c.sh`",
      }),
      <String>[
        'a.dart:1: /// See `docs/x.md`.',
        'README.md:1: [b](../../docs/b.md), AGENTS.md',
        'README.md:3: [c](../../README.md)',
        'README.md:4: benchmark/c.dart',
        "c.dart:1: import 'test/c.dart';",
        'c.dart:2: /// $root/docs/c.md, `tool/c.sh`',
      ],
    );
  });

  test('what ships names a page that does not only by its URL', () {
    expect(unshippedNames(_texts()), isEmpty);
  });

  test('every URL of the repository leads to a file', () {
    for (final MapEntry<String, String> file in _texts().entries) {
      for (final RegExpMatch m in _url.allMatches(file.value)) {
        expect(
          FileSystemEntity.typeSync('../../${m[1]}'),
          isNot(FileSystemEntityType.notFound),
          reason: '${file.key}: ${m[0]}',
        );
      }
    }
  });

  test('the changelog starts with this version, and nothing is unreleased', () {
    final String version = RegExp(
      r'^version: (\S+)$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
    final String changelog = File('CHANGELOG.md').readAsStringSync();
    expect(
      RegExp(r'^## .*$', multiLine: true).firstMatch(changelog)?[0],
      '## $version',
    );
    for (final String name in <String>['README.md', 'CHANGELOG.md']) {
      expect(
        File(name).readAsStringSync(),
        isNot(
          contains(
            RegExp('unreleased|not[ \n]published', caseSensitive: false),
          ),
        ),
        reason: name,
      );
    }
  });
}
