import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/office_charts/embedded_workbook.dart';
import 'package:test/test.dart';

ChartSeries _series(
  String? name,
  List<Object?> categories,
  List<double?> values, {
  String? formatCode,
}) => ChartSeries(
  name: ChartData<String>(
    values: name == null ? const <String?>[] : <String?>[name],
  ),
  categories: ChartData<Object>(values: categories),
  values: ChartData<double>(values: values),
  formatCode: formatCode,
);

/// A column chart of two series, North and South, over three categories.
Chart _columns() => Chart(
  kind: ChartKind.column,
  series: <ChartSeries>[
    _series('North', const <Object?>['a', 'b', 'c'], const <double?>[1, 2, 3]),
    _series('South', const <Object?>['a', 'b', 'c'], const <double?>[4, 5, 6]),
  ],
);

/// The value of the cell at ([row], [column]) of the one sheet of [bytes].
Object? _cell(Uint8List bytes, int row, int column) =>
    XlsxWorkbook.open(bytes).sheets.single.cellAt(row, column)?.value;

Object? _number(Object? value) =>
    value is XlsxDecimal ? double.parse(value.digits) : value;

void main() {
  group('embeddedChartWorkbook', () {
    test('one sheet: names in row 1 from B, categories in A from row 2, '
        'a column of values per series', () {
      final (:Chart chart, :Uint8List bytes) = embeddedChartWorkbook(
        _columns(),
      );
      final XlsxWorkbook book = XlsxWorkbook.open(bytes);
      expect(book.sheets.map((XlsxSheet s) => s.name), <String>['Sheet1']);
      expect(book.date1904, isFalse);
      // The corner looks empty: a space, the table's first column name.
      expect(_cell(bytes, 0, 0), ' ');
      expect(_cell(bytes, 0, 1), 'North');
      expect(_cell(bytes, 0, 2), 'South');
      expect(
        <Object?>[for (int r = 1; r <= 3; r++) _cell(bytes, r, 0)],
        <Object?>['a', 'b', 'c'],
      );
      expect(
        <Object?>[for (int r = 1; r <= 3; r++) _number(_cell(bytes, r, 1))],
        <Object?>[1.0, 2.0, 3.0],
      );
      expect(
        <Object?>[for (int r = 1; r <= 3; r++) _number(_cell(bytes, r, 2))],
        <Object?>[4.0, 5.0, 6.0],
      );
      // The bound chart names that sheet's cells, values as given.
      expect(chart.series[0].name.reference, r'Sheet1!$B$1');
      expect(chart.series[0].categories.reference, r'Sheet1!$A$2:$A$4');
      expect(chart.series[0].values.reference, r'Sheet1!$B$2:$B$4');
      expect(chart.series[1].name.reference, r'Sheet1!$C$1');
      expect(chart.series[1].values.reference, r'Sheet1!$C$2:$C$4');
      expect(chart.series[1].values.values, const <double?>[4, 5, 6]);
      expect(chart.kind, ChartKind.column);
    });

    test('a table Table1 covers the block, as Word writes one: no filter '
        'buttons, no table style (chart_reference.docx)', () {
      final (chart: _, :Uint8List bytes) = embeddedChartWorkbook(_columns());
      final XlsxTable table = XlsxWorkbook.open(
        bytes,
      ).sheets.single.tables.single;
      expect(table.name, 'Table1');
      expect(table.range.ref, 'A1:C4');
      expect(table.columns.map((XlsxTableColumn c) => c.name), <String>[
        ' ',
        'North',
        'South',
      ]);
      expect(table.headerRow, isTrue);
      expect(table.totalsRow, isFalse);
      expect(table.autoFilter, isFalse);
      expect(table.style, isNull);
    });

    test('names a table cannot take leave the table out, not the data', () {
      for (final List<String?> names in <List<String?>>[
        <String?>['Same', 'same'],
        <String?>['Column1', 'Line\nbreak'],
        <String?>['A' * 256, 'B'],
      ]) {
        final Chart chart = Chart(
          kind: ChartKind.line,
          series: <ChartSeries>[
            for (final String? name in names)
              _series(name, const <Object?>['x'], const <double?>[1]),
          ],
        );
        final (chart: Chart bound, :Uint8List bytes) = embeddedChartWorkbook(
          chart,
        );
        expect(XlsxWorkbook.open(bytes).sheets.single.tables, isEmpty);
        expect(_cell(bytes, 0, 1), names[0]);
        expect(bound.series[1].name.reference, r'Sheet1!$C$1');
      }
      // A header the series leave empty takes a free generated name.
      final (chart: _, bytes: Uint8List unnamed) = embeddedChartWorkbook(
        Chart(
          kind: ChartKind.column,
          series: <ChartSeries>[
            _series('Column1', const <Object?>['x'], const <double?>[1]),
            _series(null, const <Object?>['x'], const <double?>[2]),
          ],
        ),
      );
      expect(
        XlsxWorkbook.open(unnamed).sheets.single.tables.single.columns.map(
          (XlsxTableColumn c) => c.name,
        ),
        <String>[' ', 'Column1', 'Column2'],
      );
    });

    test('a scatter series is an x and a y column, its name over y', () {
      // The x columns' headers take generated names (an estimate).
      final Chart scatter = Chart(
        kind: ChartKind.scatter,
        series: <ChartSeries>[
          _series('P', const <Object?>[1.0, 2.0], const <double?>[10, 20]),
          _series('Q', const <Object?>[3.0, 4.0], const <double?>[30, 40]),
        ],
      );
      final (:Chart chart, :Uint8List bytes) = embeddedChartWorkbook(scatter);
      expect(_cell(bytes, 0, 1), 'P');
      expect(_cell(bytes, 0, 3), 'Q');
      expect(_number(_cell(bytes, 1, 0)), 1.0);
      expect(_number(_cell(bytes, 2, 1)), 20.0);
      expect(_number(_cell(bytes, 2, 2)), 4.0);
      expect(_number(_cell(bytes, 1, 3)), 30.0);
      expect(chart.series[1].categories.reference, r'Sheet1!$C$2:$C$3');
      expect(chart.series[1].values.reference, r'Sheet1!$D$2:$D$3');
      expect(chart.series[1].name.reference, r'Sheet1!$D$1');
      expect(
        XlsxWorkbook.open(bytes).sheets.single.tables.single.columns.map(
          (XlsxTableColumn c) => c.name,
        ),
        <String>['Column1', 'P', 'Column2', 'Q'],
      );
    });

    test('dates are date cells, in the 1900 system', () {
      final Chart dated = Chart(
        kind: ChartKind.line,
        series: <ChartSeries>[
          _series(
            'S',
            <Object?>[DateTime(2026, 1, 1), DateTime(2026, 2, 1)],
            const <double?>[1, 2],
          ),
        ],
      );
      final (chart: _, :Uint8List bytes) = embeddedChartWorkbook(dated);
      final XlsxReadCell cell = XlsxWorkbook.open(
        bytes,
      ).sheets.single.cellAt(1, 0)!;
      expect(cell.isDate, isTrue);
      expect(cell.value, DateTime.utc(2026, 1, 1));
      expect(XlsxWorkbook.open(bytes).date1904, isFalse);
    });

    test('a value that is not finite leaves its cell empty', () {
      final (:Chart chart, :Uint8List bytes) = embeddedChartWorkbook(
        Chart(
          kind: ChartKind.column,
          series: <ChartSeries>[
            _series(
              'S',
              const <Object?>['a', 'b', 'c'],
              const <double?>[1, double.nan, double.infinity],
            ),
          ],
        ),
      );
      expect(_number(_cell(bytes, 1, 1)), 1.0);
      expect(_cell(bytes, 2, 1), isNull);
      expect(_cell(bytes, 3, 1), isNull);
      expect(chart.series.single.values.reference, r'Sheet1!$B$2:$B$4');
    });

    test('the same chart gives the same bytes', () {
      expect(
        embeddedChartWorkbook(_columns()).bytes,
        embeddedChartWorkbook(_columns()).bytes,
      );
    });

    test('a sheet name of another language, quoted when it needs it', () {
      final (:Chart chart, :Uint8List bytes) = embeddedChartWorkbook(
        _columns(),
        sheetName: 'Sayfa 1',
      );
      expect(XlsxWorkbook.open(bytes).sheets.single.name, 'Sayfa 1');
      expect(chart.series[0].name.reference, r"'Sayfa 1'!$B$1");
    });

    test('a kind the writer refuses is its ArgumentError, before anything', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.sparkline,
        ChartKind.unsupported,
      ]) {
        expect(
          () => embeddedChartWorkbook(
            Chart(kind: kind, series: _columns().series),
          ),
          throwsArgumentError,
          reason: kind.name,
        );
      }
    });

    test('categories that are not the start of the longest list throw', () {
      expect(
        () => embeddedChartWorkbook(
          Chart(
            kind: ChartKind.column,
            series: <ChartSeries>[
              _series('A', const <Object?>['a', 'b'], const <double?>[1, 2]),
              _series('B', const <Object?>['x'], const <double?>[3]),
            ],
          ),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.name,
            'name',
            'chart.series[1].categories',
          ),
        ),
      );
    });

    test('a chart of no series is one empty sheet and no table', () {
      final (:Chart chart, :Uint8List bytes) = embeddedChartWorkbook(
        Chart(kind: ChartKind.column, series: const <ChartSeries>[]),
      );
      expect(chart.series, isEmpty);
      final XlsxWorkbook book = XlsxWorkbook.open(bytes);
      expect(book.sheets.single.name, 'Sheet1');
      expect(book.sheets.single.tables, isEmpty);
    });
  });
}
