// Runs the example pub.dev shows, so it compiles and prints what it says.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('the example runs and prints its lines', () {
    final ProcessResult result = Process.runSync(
      Platform.resolvedExecutable,
      <String>['example/jet_charts_core_example.dart'],
      stdoutEncoding: utf8,
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(const LineSplitter().convert(result.stdout as String), <String>[
      'rectangles: 8',
      'paths: 12',
      'arcs: 0',
      'texts: 17',
      'clips: 1',
    ]);
  });
}
