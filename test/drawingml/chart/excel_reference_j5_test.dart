/// The owner's J5 workbook, `chart_reference_j5.xlsx`: what Excel for Mac
/// 16.115.2 writes for a pie's data labels deleted by hand, the form the
/// writer gives the labels a pie's `minShare` leaves out (decision 0029,
/// point 4).
///
/// The sheet `Veri` holds `Satış` of `Kuzey` 50, `Güney` 30, `Doğu` 12,
/// `Batı` 5 and `Merkez` 3, and its one chart, a pie titled `Pasta eşik`,
/// shows the values with the labels of `Batı` and `Merkez` deleted
/// (`test/fixtures/owner/charts/TALIMATLAR_J5_REF.md`). This test pins
/// Excel's form in the XML and reads the part with `minShare` 0.12, the
/// smallest share labelled. The owner's title, typed in two runs, is not one
/// the writer writes, so the part is a view; with the writer's title in its
/// place it reads typed and writes the part again, deleted labels and their
/// points' ids included.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_office/src/common/theme_colors.dart';
import 'package:jet_office/src/drawingml/chart/chart_reader.dart';
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/drawingml/chart/chart_writer.dart';
import 'package:jet_office/src/xml/xml_equivalence.dart';
import 'package:test/test.dart';

import 'support/excel_files.dart';

const String _path = 'test/fixtures/owner/charts/chart_reference_j5.xlsx';

/// Excel's deleted label of slice [index], whose point's `c16:uniqueId` is
/// [id].
String _deleted(int index, String id) =>
    '<c:dLbl><c:idx val="$index"/><c:delete val="1"/><c:extLst>'
    '<c:ext uri="{CE6537A1-D6FC-4f65-9D91-7224C49458BB}" '
    'xmlns:c15="http://schemas.microsoft.com/office/drawing/2012/chart"/>'
    '<c:ext uri="{C3380CC4-5D6E-409C-BE32-E72D297353CC}" '
    'xmlns:c16="http://schemas.microsoft.com/office/drawing/2014/chart">'
    '<c16:uniqueId val="$id"/></c:ext></c:extLst></c:dLbl>';

void main() {
  late final Uint8List part;
  late final String xml;
  setUpAll(() {
    part = chartPartOf(_path, 1);
    xml = utf8.decode(part);
  });

  test('a deleted label: its index, delete, an empty c15 extension and the '
      "point's unique id, first in the series' labels", () {
    expect(
      xml,
      contains(
        '<c:dLbls>'
        '${_deleted(3, '{00000001-C900-0143-99E7-19FEC13FB48A}')}'
        '${_deleted(4, '{00000002-C900-0143-99E7-19FEC13FB48A}')}'
        '<c:spPr><a:noFill/>',
      ),
    );
    // The points of the deleted labels carry the same ids; the others none.
    for (final (int index, String id) in <(int, String)>[
      (3, '{00000001-C900-0143-99E7-19FEC13FB48A}'),
      (4, '{00000002-C900-0143-99E7-19FEC13FB48A}'),
    ]) {
      expect(
        xml,
        matches(
          RegExp(
            '<c:dPt><c:idx val="$index"/>((?!</c:dPt>).)*'
            '</c:spPr><c:extLst><c:ext '
            'uri="\\{C3380CC4-5D6E-409C-BE32-E72D297353CC\\}" '
            'xmlns:c16="[^"]*"><c16:uniqueId val="'
            '${RegExp.escape(id)}"/></c:ext></c:extLst></c:dPt>',
          ),
        ),
      );
    }
    expect(
      RegExp(
        '<c:dPt>((?!</c:dPt>).)*</c:dPt>',
      ).allMatches(xml).where((RegExpMatch m) => m[0]!.contains('<c:extLst>')),
      hasLength(2),
    );
    // The series is the counter's 0, its deleted labels' points 1 and 2.
    expect(
      xml,
      contains(
        '<c16:uniqueId val="{00000000-C900-0143-99E7-19FEC13FB48A}"/>'
        '</c:ext></c:extLst></c:ser>',
      ),
    );
  });

  test('reads with minShare 0.12, the smallest labelled share; as a view, '
      "for the owner's title alone", () {
    final DrawingChartRead read = readDrawingChartSpace(
      part,
      themeColors: themeColorsOf(_path),
    );
    expect(read.issues, isEmpty);
    // The owner typed the title in two runs, with an end of paragraph
    // format; the writer writes a title as one run without one.
    expect(read.typed, isNull);
    final Chart chart = read.chart!;
    expect(chart.kind, ChartKind.pie);
    expect(chart.title?.text, 'Pasta eşik');
    expect(chart.dataLabels.visible, isTrue);
    expect(chart.dataLabels.showValue, isTrue);
    expect(chart.dataLabels.showPercent, isFalse);
    expect(chart.dataLabels.minShare, closeTo(0.12, 1e-12));
    expect(chart.series.single.values.values, <double>[50, 30, 12, 5, 3]);
  });

  test("with the writer's title, reads typed and writes the part again: "
      "Excel's deleted labels are the writer's", () {
    final ThemeColors theme = themeColorsOf(_path);
    final Chart chart = readDrawingChartSpace(part, themeColors: theme).chart!;
    final String written = utf8.decode(
      writeDrawingChartSpace(
        DrawingChartSpace(
          chart: chart,
          language: 'tr-TR',
          ids: const DrawingChartIds(
            series: <String>['{00000000-C900-0143-99E7-19FEC13FB48A}'],
          ),
        ),
        ChartTheme.office,
      ).bytes,
    );
    final RegExp title = RegExp('<c:title>.*?</c:title>');
    final Uint8List retitled = utf8.encode(
      xml.replaceFirst(title, title.firstMatch(written)![0]!),
    );
    final DrawingChartRead read = readDrawingChartSpace(
      retitled,
      themeColors: theme,
    );
    expect(read.issues, isEmpty);
    final DrawingChartSpace? typed = read.typed;
    expect(typed, isNotNull);
    expect(
      xmlDifference(
        writeDrawingChartSpace(typed!, ChartTheme.office).bytes,
        retitled,
      ),
      isNull,
    );
    expect(typed.language, 'tr-TR');
    expect(typed.chart.dataLabels.minShare, closeTo(0.12, 1e-12));
    expect(typed.ids.series, <String>[
      '{00000000-C900-0143-99E7-19FEC13FB48A}',
    ]);
  });
}
