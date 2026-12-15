// Ties the goldens to the package's minor version (decision 0031, points 4
// and 5): `test/goldens_release.txt` holds `<major>.<minor> <digest>`, so
// whoever rewrites a golden is told that a published layout must not move
// within a minor. `tool/release_compare.sh` at the repository's root is the
// check against the last release itself.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

const String _pin = 'test/goldens_release.txt';

const String _changed =
    'The goldens changed. If one that existed changed and the last release on '
    'pub.dev has this minor, raise the minor (decision 0031, point 4). If one '
    'was only added, the minor stays. Then write the new digest.';

/// The 30-bit digest of [files], a name and its text each, in name order.
int goldenDigest(Map<String, String> files) {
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

/// What is wrong with the pin [line] for goldens of [digest] in a package of
/// [version], its `major.minor`; null when it fits.
String? pinProblem(String line, int digest, String version) {
  final RegExpMatch? m = RegExp(r'^(\d+\.\d+) (\d+)$').firstMatch(line);
  if (m == null) {
    return '$_pin must be one line, "<major>.<minor> <digest>", such as '
        '"$version $digest", not "$line".';
  }
  if (m[2] != '$digest') return '$_changed It is $digest, not ${m[2]}.';
  if (m[1] != version) {
    return '$_pin is for ${m[1]}, but pubspec.yaml has $version: write '
        '"$version $digest".';
  }
  return null;
}

void main() {
  test('the digest takes names, texts and their order by name', () {
    final int digest = goldenDigest(<String, String>{'a': 'x', 'b': 'y'});
    // 17, then a, x, b, y: h * 31 + the code unit.
    expect(digest, (((17 * 31 + 97) * 31 + 120) * 31 + 98) * 31 + 121);
    expect(goldenDigest(<String, String>{'b': 'y', 'a': 'x'}), digest);
    for (final Map<String, String> other in <Map<String, String>>[
      <String, String>{'a': 'x', 'b': 'z'},
      <String, String>{'a': 'x', 'c': 'y'},
      <String, String>{'a': 'x'},
    ]) {
      expect(goldenDigest(other), isNot(digest), reason: '$other');
    }
  });

  test('pinProblem tells a wrong digest, version and form apart', () {
    expect(pinProblem('0.1 42', 42, '0.1'), isNull);
    expect(pinProblem('0.1 42', 43, '0.1'), contains('raise the minor'));
    expect(pinProblem('0.1 42', 42, '0.2'), contains('"0.2 42"'));
    for (final String line in <String>['', '42', '0.1', '0.1.0 42', '0.1 x']) {
      expect(pinProblem(line, 42, '0.1'), contains('"0.1 42"'), reason: line);
    }
  });

  test('the pin has the digest of the goldens and the pubspec\'s minor', () {
    final int digest = goldenDigest(<String, String>{
      for (final File f in Directory('test/goldens').listSync().cast<File>())
        f.uri.pathSegments.last: f.readAsStringSync(),
    });
    final String version = RegExp(
      r'^version: (\d+\.\d+)\.',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;
    final File pin = File(_pin);
    final String text = pin.existsSync() ? pin.readAsStringSync() : '';
    final String? problem = pinProblem(text.trimRight(), digest, version);
    expect(problem, isNull, reason: problem);
  });
}
