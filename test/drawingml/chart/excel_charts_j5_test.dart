@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';

import '../../support/read_xlsx.dart';
import 'support/excel_charts_j5.dart';

void main() {
  final Map<String, Uint8List> parts = readXlsxBytes(
    File(
      'test/fixtures/owner/charts/chart_reference_j5.xlsx',
    ).readAsBytesSync(),
  );

  test('chart_reference_j5.xlsx holds one chart', () {
    expect(
      parts.keys.where(
        (String n) => RegExp(r'^xl/charts/chart\d+\.xml$').hasMatch(n),
      ),
      <String>['xl/charts/chart1.xml'],
    );
  });

  test('excelJ5Chart is chart1.xml of chart_reference_j5.xlsx', () {
    expect(utf8.encode(excelJ5Chart), parts['xl/charts/chart1.xml']);
  });
}
