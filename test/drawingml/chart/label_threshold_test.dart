/// A pie's or donut's label threshold in a chart part (J5, decision 0029,
/// point 4): the labels `ChartDataLabels.minShare` leaves out on screen are
/// written as deleted point labels, in the form Excel writes for a label
/// deleted by hand (`excel_reference_j5_test.dart`), and read back as the
/// smallest labelled share.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_office/src/drawingml/chart/chart_reader.dart';
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/drawingml/chart/chart_writer.dart';
import 'package:jet_office/src/xml/xml_equivalence.dart';
import 'package:test/test.dart';

import '../../fixtures/c1_fixtures.dart';
import '../../fixtures/c2_fixtures.dart';
import '../../fixtures/j5_fixtures.dart';
import 'support/excel_charts_j4.dart';
import 'support/word_charts.dart';

final ChartTheme _office = ChartTheme.office;

const ChartDataLabels _labels = ChartDataLabels(visible: true);

ChartSeries _series(List<double?> values, {String name = 'S'}) => ChartSeries(
  name: ChartData<String>(values: <String?>[name]),
  categories: ChartData<Object>(
    values: <Object?>[for (int i = 0; i < values.length; i++) 'C$i'],
  ),
  values: ChartData<double>(values: values),
);

Chart _pie(
  List<List<double?>> values, {
  ChartKind kind = ChartKind.pie,
  ChartDataLabels labels = _labels,
  double minShare = 0.1,
}) => Chart(
  kind: kind,
  series: <ChartSeries>[
    for (final (int i, List<double?> v) in values.indexed)
      _series(v, name: 'S$i'),
  ],
  dataLabels: labels.copyWith(minShare: minShare),
);

/// Two series ids as the model gives them (`xlsxChartPartIds`), and Excel's
/// form, one counter in the first group over a shared rest.
const List<String> _modelIds = <String>[
  '{00000000-00C1-0000-0001-000000000000}',
  '{00000000-00C1-0000-0001-000000000001}',
];

Uint8List _write(Chart chart, {List<String> ids = _modelIds}) =>
    writeDrawingChartSpace(
      DrawingChartSpace(
        chart: chart,
        ids: DrawingChartIds(series: ids.take(chart.series.length).toList()),
      ),
      _office,
    ).bytes;

/// The indexes of the deleted labels of each series of [xml], in order.
List<List<int>> _deletes(String xml) => <List<int>>[
  for (final RegExpMatch ser in RegExp('<c:ser>.*?</c:ser>').allMatches(xml))
    <int>[
      for (final RegExpMatch m in RegExp(
        r'<c:dLbl><c:idx val="(\d+)"/><c:delete val="1"/>',
      ).allMatches(ser[0]!))
        int.parse(m[1]!),
    ],
];

/// The slices of the drawn series of [chart] that have no label primitive
/// in its layout on [size], less the labels the layout hid (by collision),
/// and those hidden ones, each as `label/<s>/<c>`.
({Set<String> unlabelled, Set<String> hidden}) _screen(
  Chart chart,
  ChartSize size,
) {
  final ChartLayout layout = layoutChart(
    chart,
    theme: _office,
    size: size,
    measurer: const FixedWidthTextMeasurer(),
  );
  final Set<String> labelled = <String>{
    for (final ChartPrimitive p in layout.primitives)
      if (p is TextPrimitive && p.id.startsWith('label/')) p.id,
  };
  final Set<String> hidden = <String>{
    for (final ChartHiddenLabel h in layout.hidden)
      if (h.id.startsWith('label/')) h.id,
  };
  final int drawn = chart.kind == ChartKind.donut ? chart.series.length : 1;
  return (
    unlabelled: <String>{
      for (int s = 0; s < drawn; s++)
        for (int c = 0; c < chart.series[s].values.values.length; c++)
          if (!labelled.contains('label/$s/$c') &&
              !hidden.contains('label/$s/$c'))
            'label/$s/$c',
    },
    hidden: hidden,
  );
}

void main() {
  group('label threshold', () {
    group('writing', () {
      test('a pie and a two-series donut delete exactly the labels the '
          'layout leaves out, and keep those it hides by collision', () {
        final List<Chart> charts = <Chart>[
          _pie(<List<double?>>[
            <double?>[50, 30, 12, 5, 3],
          ]),
          _pie(<List<double?>>[
            <double?>[50, 30, 12, 8, null],
            <double?>[60, 29, 11, 0, 4],
          ], kind: ChartKind.donut),
          _pie(
            <List<double?>>[
              <double?>[40, 20, 9, 9, 8, 7, 4, 3],
              <double?>[1, 1, 1, 1, 1, 1, 1, 13],
            ],
            kind: ChartKind.donut,
            minShare: 0.05,
          ),
          for (final C1Chart c in j5Charts('j5_charts'))
            if (c.space.chart.dataLabels.minShare > 0) c.space.chart,
        ];
        bool collided = false;
        for (final Chart chart in charts) {
          final List<List<int>> deletes = _deletes(utf8.decode(_write(chart)));
          final Set<String> written = <String>{
            for (final (int s, List<int> indexes) in deletes.indexed)
              for (final int c in indexes) 'label/$s/$c',
          };
          for (final ChartSize size in const <ChartSize>[
            ChartSize(480, 300),
            ChartSize(200, 140),
            ChartSize(90, 70),
          ]) {
            final (:Set<String> unlabelled, :Set<String> hidden) = _screen(
              chart,
              size,
            );
            collided = collided || hidden.isNotEmpty;
            expect(written, unlabelled, reason: '${chart.kind} $size');
            expect(written.intersection(hidden), isEmpty);
          }
        }
        expect(collided, isTrue, reason: 'a size hides a label by collision');
      });

      test('null and zero shares are deleted, as the screen draws no label '
          'for them; a negative value is labelled by its absolute share', () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[50, -30, 0, null, 20, 1],
            ]),
          ),
        );
        expect(_deletes(xml), <List<int>>[
          <int>[2, 3, 5],
        ]);
      });

      test('hidden labels, or labels that show nothing, write no delete', () {
        for (final ChartDataLabels labels in const <ChartDataLabels>[
          ChartDataLabels(),
          ChartDataLabels(visible: true, showValue: false),
        ]) {
          final String xml = utf8.decode(
            _write(
              _pie(<List<double?>>[
                <double?>[50, 30, 12, 5, 3],
              ], labels: labels),
            ),
          );
          expect(xml, isNot(contains('<c:dLbl>')), reason: '$labels');
          expect(
            xml,
            isNot(
              contains(
                '<c:dPt><c:idx val="4"/><c:bubble3D '
                'val="0"/><c:spPr><a:solidFill><a:schemeClr val="accent5"/>'
                '</a:solidFill><a:ln w="19050"><a:solidFill><a:schemeClr '
                'val="lt1"/></a:solidFill></a:ln><a:effectLst/></c:spPr>'
                '<c:extLst>',
              ),
            ),
          );
        }
      });

      test('minShare 0 writes no delete, even for a zero or missing value', () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[50, 0, null, 1],
            ], minShare: 0),
          ),
        );
        expect(xml, isNot(contains('<c:dLbl>')));
        expect(xml, isNot(contains('</c:spPr><c:extLst>')));
      });

      test("a deleted label's point gets the next id of the chart's counter: "
          "its series' id with the series count plus its rank in front", () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[50, 30, 12, 8],
              <double?>[60, 29, 5, 6],
            ], kind: ChartKind.donut),
          ),
        );
        expect(_deletes(xml), <List<int>>[
          <int>[3],
          <int>[2, 3],
        ]);
        for (final (int index, String id) in <(int, String)>[
          (3, '{00000002-00C1-0000-0001-000000000000}'),
          (2, '{00000003-00C1-0000-0001-000000000001}'),
          (3, '{00000004-00C1-0000-0001-000000000001}'),
        ]) {
          final String ext =
              '<c:ext uri="{C3380CC4-5D6E-409C-BE32-E72D297353CC}" '
              'xmlns:c16="http://schemas.microsoft.com/office/drawing/2014/'
              'chart"><c16:uniqueId val="$id"/></c:ext></c:extLst>';
          expect(
            xml,
            contains(
              '<c:dLbl><c:idx val="$index"/><c:delete val="1"/><c:extLst>'
              '<c:ext uri="{CE6537A1-D6FC-4f65-9D91-7224C49458BB}" '
              'xmlns:c15="http://schemas.microsoft.com/office/drawing/2012/'
              'chart"/>$ext</c:dLbl>',
            ),
          );
          expect(xml, contains('</c:spPr><c:extLst>$ext</c:dPt>'));
        }
      });

      test('a series without an id writes its deletes without one', () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[50, 30, 12, 5, 3],
            ]),
            ids: const <String>[],
          ),
        );
        expect(
          xml,
          contains(
            '<c:dLbls><c:dLbl><c:idx val="3"/><c:delete val="1"/><c:extLst>'
            '<c:ext uri="{CE6537A1-D6FC-4f65-9D91-7224C49458BB}" '
            'xmlns:c15="http://schemas.microsoft.com/office/drawing/2012/'
            'chart"/></c:extLst></c:dLbl><c:dLbl><c:idx val="4"/>',
          ),
        );
        expect(xml, isNot(contains('</c:spPr><c:extLst>')));
      });
    });

    group('reading', () {
      DrawingChartRead read(Uint8List bytes) =>
          readDrawingChartSpace(bytes, theme: _office);

      void expectRoundTrip(Uint8List bytes, double minShare) {
        final DrawingChartRead r = read(bytes);
        expect(r.issues, isEmpty);
        expect(r.typed, isNotNull);
        expect(r.chart!.dataLabels.minShare, closeTo(minShare, 1e-12));
        expect(
          xmlDifference(writeDrawingChartSpace(r.typed!, _office).bytes, bytes),
          isNull,
        );
      }

      test('the donut A .50/.30/.12/.08, B .60/.29/.11 written at 0.1 '
          'reads typed at .11 and writes the same bytes', () {
        final Uint8List bytes = _write(
          _pie(<List<double?>>[
            <double?>[50, 30, 12, 8],
            <double?>[60, 29, 11],
          ], kind: ChartKind.donut),
        );
        expect(_deletes(utf8.decode(bytes)), <List<int>>[
          <int>[3],
          <int>[],
        ]);
        expectRoundTrip(bytes, 0.11);
      });

      test("a pie's threshold reads as the smallest labelled share", () {
        expectRoundTrip(
          _write(
            _pie(<List<double?>>[
              <double?>[50, 30, 12, 5, 3],
            ]),
          ),
          0.12,
        );
        expectRoundTrip(
          _write(
            _pie(<List<double?>>[
              <double?>[50, -30, 0, null, 20, 1],
            ]),
          ),
          20 / 101,
        );
      });

      test('parts with no delete read minShare 0', () {
        final List<Uint8List> parts = <Uint8List>[
          for (final String part in excelJ4Charts) utf8.encode(part),
          for (final String part in wordCharts) utf8.encode(part),
          for (final C1Chart chart in c2Charts('c2_kinds'))
            writeDrawingChartSpace(chart.space, chart.theme).bytes,
          _write(
            _pie(<List<double?>>[
              <double?>[50, 30, 12],
            ]),
          ),
        ];
        for (final Uint8List bytes in parts) {
          expect(read(bytes).chart!.dataLabels.minShare, 0);
        }
      });

      test(
        'every label deleted reads minShare 1 when that writes the same',
        () {
          expectRoundTrip(
            _write(
              _pie(<List<double?>>[
                <double?>[1, 2],
              ], minShare: 1),
            ),
            1,
          );
          expectRoundTrip(
            _write(
              _pie(<List<double?>>[
                <double?>[0, null, 0],
              ], minShare: 0.5),
            ),
            1,
          );
        },
      );

      test('every label deleted, in another form, reads as a view', () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[1, 2],
            ], minShare: 1),
          ),
        );
        // The first deleted label loses its point's id.
        final String edited = xml.replaceFirstMapped(
          RegExp(
            r'(<c:dLbl><c:idx val="0"/><c:delete val="1"/><c:extLst>'
            '<c:ext [^>]*/>)<c:ext .*?</c:ext>',
          ),
          (Match m) => m[1]!,
        );
        expect(edited, isNot(xml));
        final DrawingChartRead r = read(utf8.encode(edited));
        expect(r.typed, isNull);
        expect(r.chart!.dataLabels.visible, isTrue);
        expect(r.chart!.dataLabels.minShare, 1);
      });

      test('unexplained deletes read as a view with minShare 0', () {
        final String xml = utf8.decode(
          _write(
            _pie(<List<double?>>[
              <double?>[50, 30, 12, 5, 3],
            ]),
          ),
        );
        // The label of 30 deleted in place of that of 5: a larger share
        // deleted than one labelled.
        final String edited = xml.replaceFirst(
          '<c:dLbl><c:idx val="3"/>',
          '<c:dLbl><c:idx val="1"/>',
        );
        expect(edited, isNot(xml));
        final DrawingChartRead r = read(utf8.encode(edited));
        expect(r.typed, isNull);
        expect(r.chart!.dataLabels.visible, isTrue);
        expect(r.chart!.dataLabels.minShare, 0);
      });
    });
  });
}
