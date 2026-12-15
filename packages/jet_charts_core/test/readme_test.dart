// README.md's Dart block is the code of `example/jet_charts_core_example.dart`,
// which `example_test.dart` runs, so the README compiles and runs.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('the README shows the code of the example', () {
    final String example = File(
      'example/jet_charts_core_example.dart',
    ).readAsStringSync();
    final List<String> blocks = <String>[
      for (final RegExpMatch m in RegExp(
        r'^```dart\n(.*?)^```$',
        multiLine: true,
        dotAll: true,
      ).allMatches(File('README.md').readAsStringSync()))
        m[1]!,
    ];
    expect(blocks, <String>[example.substring(example.indexOf('import '))]);
  });
}
