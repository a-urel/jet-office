/// The constants of `support/word_charts.dart` are the owner's
/// `chart_reference.docx`'s chart parts, byte for byte.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';

import '../../support/read_xlsx.dart';
import 'support/word_charts.dart';

void main() {
  final Map<String, Uint8List> parts = readXlsxBytes(
    File('test/fixtures/owner/docx/chart_reference.docx').readAsBytesSync(),
  );

  test('chart_reference.docx holds four charts', () {
    expect(
      parts.keys.where(
        (String n) => RegExp(r'^word/charts/chart\d+\.xml$').hasMatch(n),
      ),
      hasLength(wordCharts.length),
    );
    expect(wordCharts, hasLength(4));
  });

  for (int n = 1; n <= wordCharts.length; n++) {
    test('chart$n.xml is its constant', () {
      expect(utf8.decode(parts['word/charts/chart$n.xml']!), wordCharts[n - 1]);
    });
  }

  test("Word's sample numbers are in its parts, spelled with 17 digits", () {
    for (final String number in wordSampleNumbers.keys) {
      expect(
        wordCharts.any((String part) => part.contains('<c:v>$number</c:v>')),
        isTrue,
        reason: number,
      );
      expect(double.parse(number), double.parse(wordSampleNumbers[number]!));
    }
  });
}
