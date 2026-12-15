// Architecture guard: jet_core and jet_charts_core can be published, and every
// pubspec here names them by version (decision 0031, points 2 and 6).
//
// The five pubspecs are read as text. `tool/released_packages.txt` holds the
// digest of the `lib/` of each core at its version, so a change to a released
// core is noticed and gets its next `-dev.1` version.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

const String _released = 'tool/released_packages.txt';

/// The published packages, by name, and their folders.
const Map<String, String> _cores = <String, String>{
  'jet_core': 'packages/jet_core',
  'jet_charts_core': 'packages/jet_charts_core',
};

/// The folders of the packages that are not published.
const List<String> _private = <String>[
  '.',
  'packages/jet_charts_flutter',
  'packages/jet_charts_flutter/example',
];

const String _changed =
    '`lib/` changed after the release: give the package its next -dev.1 '
    'version and the dependents that constraint (decision 0031, point 6). '
    'Before that version is on pub.dev, write the new digest to $_released '
    'instead (docs/publishing.md).';

String _pubspec(String folder) =>
    File('$folder/pubspec.yaml').readAsStringSync();

/// The value of the top-level [key] of [pubspec], its folded lines joined by a
/// space; null when there is none.
String? topValue(String pubspec, String key) {
  final RegExpMatch? m = RegExp(
    '^$key:(.*(?:\\n[ ]+.*)*)',
    multiLine: true,
  ).firstMatch(pubspec);
  return m?[1]!
      .replaceFirst(RegExp(r'^ *>-?'), '')
      .trim()
      .replaceAll(RegExp(r'\s*\n\s*'), ' ');
}

/// The entries of the top-level list [key] of [pubspec].
List<String> topList(String pubspec, String key) => <String>[
  for (final RegExpMatch m in RegExp(
    r'- (\S+)',
  ).allMatches(topValue(pubspec, key) ?? ''))
    m[1]!,
];

/// What is wrong with how [pubspec] names the cores of [versions], one line
/// each: an entry must be one line, `^` and a version, which for a core at a
/// `-dev` version is that version and else is in its minor and not above it.
List<String> constraintProblems(String pubspec, Map<String, String> versions) {
  final List<String> problems = <String>[];
  if (RegExp('^dependency_overrides:', multiLine: true).hasMatch(pubspec)) {
    problems.add('has dependency_overrides');
  }
  for (final MapEntry<String, String> core in versions.entries) {
    final String name = core.key, version = core.value;
    for (final RegExpMatch entry in RegExp(
      '^  $name:(.*(?:\\n {3,}\\S.*)*)',
      multiLine: true,
    ).allMatches(pubspec)) {
      final String value = entry[1]!.trim();
      final RegExpMatch? m = RegExp(
        r'^\^((\d+\.\d+)\.(\d+)(?:-dev\.\d+)?)$',
      ).firstMatch(value);
      if (m == null) {
        problems.add('$name must be ^x.y.z or ^x.y.z-dev.n, not "$value"');
        continue;
      }
      final bool fits;
      if (version.contains('-') || m[1]!.contains('-')) {
        fits = m[1] == version;
      } else {
        final int dot = version.lastIndexOf('.');
        fits =
            m[2] == version.substring(0, dot) &&
            int.parse(m[3]!) <= int.parse(version.substring(dot + 1));
      }
      if (!fits) problems.add('$name is at $version, not in "$value"');
    }
  }
  return problems;
}

/// The 30-bit digest of [files], a path and its text each, in path order: the
/// one `release_pin_test.dart` of `jet_charts_core` takes of the goldens.
int filesDigest(Map<String, String> files) {
  int h = 17;
  for (final String name in files.keys.toList()..sort()) {
    for (final String s in <String>[name, files[name]!]) {
      for (final int unit in s.codeUnits) {
        h = (h * 31 + unit) & 0x3FFFFFFF;
      }
    }
  }
  return h;
}

/// What is wrong with the [released] list for a core [name] at [version] whose
/// `lib/` has [digest]; null when it fits, and for a `-dev` version, which is
/// not released.
String? releasedProblem(
  String released,
  String name,
  String version,
  int digest,
) {
  if (version.contains('-')) return null;
  final String wanted = '$name $version $digest';
  final List<String> lines = <String>[
    for (final String line in released.split('\n'))
      if (line.startsWith('$name ')) line.split(' ').take(3).join(' '),
  ];
  if (lines.length == 1 && lines.single == wanted) return null;
  final String has = lines.isEmpty ? 'nothing' : '"${lines.join('", "')}"';
  if (lines.length == 1 && lines.single.startsWith('$name $version ')) {
    return '$_changed It is "$wanted", and the file has $has.';
  }
  return '$_released must have the one line "$wanted" for $name, and has '
      '$has.';
}

/// What is wrong when both cores are at released versions: the released
/// `jet_charts_core` was uploaded with a `jet_core` constraint of another
/// minor than [core], so no app can take both. The [released] list holds that
/// constraint as the fourth word of `jet_charts_core`'s line. Null when they
/// fit, and while either version is a `-dev` one.
String? pairProblem(String released, String core, String charts) {
  if (core.contains('-') || charts.contains('-')) return null;
  final RegExpMatch? line = RegExp(
    r'^jet_charts_core (\S+) \d+ \^((\d+\.\d+)\.\S+)$',
    multiLine: true,
  ).firstMatch(released);
  if (line == null) {
    return '$_released must give the jet_core constraint of jet_charts_core '
        'as the fourth word of its line.';
  }
  if (core.startsWith('${line[3]}.')) return null;
  return 'jet_charts_core ${line[1]} needs jet_core ^${line[2]}, so no app can '
      'take it with jet_core $core: release a new jet_charts_core with it '
      '(docs/publishing.md), and write its constraint to $_released.';
}

void main() {
  final Map<String, String> versions = <String, String>{
    for (final MapEntry<String, String> core in _cores.entries)
      core.key: topValue(_pubspec(core.value), 'version')!,
  };

  test('topValue and topList read folded values and lists', () {
    const String pubspec =
        'name: x\ndescription: >-\n  One\n  two.\ntopics:\n  - a\n  - b-c\n\n'
        '# text\nversion: 1.2.3\n';
    expect(topValue(pubspec, 'description'), 'One two.');
    expect(topValue(pubspec, 'version'), '1.2.3');
    expect(topValue(pubspec, 'publish_to'), isNull);
    expect(topList(pubspec, 'topics'), <String>['a', 'b-c']);
    expect(topList(pubspec, 'workspace'), isEmpty);
  });

  test('constraintProblems takes a version that fits and nothing else', () {
    List<String> problems(String entry, String version) => constraintProblems(
      'name: x\ndependencies:\n  a: ^1.0.0\n  jet_core:$entry\n  b: any\n',
      <String, String>{'jet_core': version},
    );

    expect(problems(' ^0.1.0', '0.1.0'), isEmpty);
    expect(problems(' ^0.1.0', '0.1.2'), isEmpty);
    expect(problems(' ^0.1.9', '0.1.10'), isEmpty);
    expect(problems(' ^0.2.0-dev.1', '0.2.0-dev.1'), isEmpty);
    for (final (String, String) wrong in <(String, String)>[
      (' ^0.1.3', '0.1.2'),
      (' ^0.1.0', '0.2.0'),
      (' ^0.1.0', '0.2.0-dev.1'),
      (' ^0.2.0', '0.2.0-dev.1'),
      (' ^0.2.0-dev.1', '0.2.0-dev.2'),
      (' ^0.2.0-dev.1', '0.2.0'),
      (' 0.1.0', '0.1.0'),
      (' any', '0.1.0'),
      ('', '0.1.0'),
      ('\n    path: ../jet_core', '0.1.0'),
      ('\n    git:\n      url: x', '0.1.0'),
    ]) {
      expect(problems(wrong.$1, wrong.$2), hasLength(1), reason: '$wrong');
    }
    expect(
      constraintProblems(
        'dependency_overrides:\n  jet_core: ^0.1.0\n',
        <String, String>{'jet_core': '0.1.0'},
      ),
      <String>['has dependency_overrides'],
    );
  });

  test('releasedProblem tells a changed lib, a new version and a gap', () {
    const String list = 'jet_core 0.1.0 42\njet_charts_core 0.1.0 43\n';
    expect(releasedProblem(list, 'jet_core', '0.1.0', 42), isNull);
    expect(releasedProblem(list, 'jet_core', '0.2.0-dev.1', 7), isNull);
    expect(
      releasedProblem(list, 'jet_core', '0.1.0', 7),
      allOf(startsWith('`lib/` changed'), contains('"jet_core 0.1.0 7"')),
    );
    expect(
      releasedProblem(list, 'jet_core', '0.1.1', 7),
      allOf(startsWith(_released), contains('"jet_core 0.1.1 7"')),
    );
    expect(
      releasedProblem('', 'jet_core', '0.1.0', 7),
      contains('has nothing'),
    );
    expect(
      releasedProblem('$list$list', 'jet_core', '0.1.0', 42),
      startsWith(_released),
    );
  });

  test('pairProblem tells a jet_core minor without a jet_charts_core', () {
    const String list = 'jet_core 0.2.0 42\njet_charts_core 0.1.0 43 ^0.1.0\n';
    expect(pairProblem(list, '0.1.0', '0.1.0'), isNull);
    expect(pairProblem(list, '0.1.3', '0.1.0'), isNull);
    expect(pairProblem(list, '0.2.0-dev.1', '0.1.0'), isNull);
    expect(pairProblem(list, '0.2.0', '0.1.1-dev.1'), isNull);
    expect(
      pairProblem(list, '0.2.0', '0.1.0'),
      allOf(contains('jet_core ^0.1.0'), contains('0.2.0')),
    );
    expect(
      pairProblem('jet_charts_core 0.1.0 43\n', '0.1.0', '0.1.0'),
      startsWith(_released),
    );
  });

  test('only the two cores can be published', () {
    for (final String folder in _cores.values) {
      expect(topValue(_pubspec(folder), 'publish_to'), isNull, reason: folder);
    }
    for (final String folder in _private) {
      expect(topValue(_pubspec(folder), 'publish_to'), 'none', reason: folder);
    }
  });

  test('every pubspec names the cores by a version that fits', () {
    // Who lists which core, so an entry the pattern misses is noticed.
    const Map<String, List<String>> lists = <String, List<String>>{
      'packages/jet_core': <String>[],
      'packages/jet_charts_core': <String>['jet_core'],
      '.': <String>['jet_core', 'jet_charts_core'],
      'packages/jet_charts_flutter': <String>['jet_core', 'jet_charts_core'],
      'packages/jet_charts_flutter/example': <String>[
        'jet_core',
        'jet_charts_core',
      ],
    };
    expect(lists.keys.toSet(), <String>{..._cores.values, ..._private});
    for (final MapEntry<String, List<String>> e in lists.entries) {
      final String pubspec = _pubspec(e.key);
      expect(constraintProblems(pubspec, versions), isEmpty, reason: e.key);
      expect(
        <String>[
          for (final String name in _cores.keys)
            if (pubspec.contains('\n  $name:')) name,
        ],
        e.value,
        reason: e.key,
      );
    }
  });

  test('the lib/ of a core at a released version is the released one', () {
    final File file = File(_released);
    final String released = file.existsSync() ? file.readAsStringSync() : '';
    final List<String> problems = <String>[];
    for (final MapEntry<String, String> core in _cores.entries) {
      final String lib = '${core.value}/lib';
      final int digest = filesDigest(<String, String>{
        for (final File f in Directory(
          lib,
        ).listSync(recursive: true).whereType<File>())
          f.uri.pathSegments
              .skip(Uri.directory(lib).pathSegments.length - 1)
              .join('/'): f
              .readAsStringSync(),
      });
      final String? problem = releasedProblem(
        released,
        core.key,
        versions[core.key]!,
        digest,
      );
      if (problem != null) problems.add(problem);
    }
    final String? pair = pairProblem(
      released,
      versions['jet_core']!,
      versions['jet_charts_core']!,
    );
    if (pair != null) problems.add(pair);
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('the cores have topics and a description pub.dev scores in full', () {
    for (final String folder in _cores.values) {
      final String pubspec = _pubspec(folder);
      final List<String> topics = topList(pubspec, 'topics');
      expect(topics.length, inInclusiveRange(1, 5), reason: folder);
      expect(
        topics,
        everyElement(matches(RegExp(r'^[a-z][a-z0-9-]{0,30}[a-z0-9]$'))),
        reason: folder,
      );
      expect(
        topValue(pubspec, 'description')!.length,
        inInclusiveRange(60, 180),
        reason: folder,
      );
    }
  });
}
