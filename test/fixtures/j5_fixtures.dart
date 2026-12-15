/// The fixture of milestone J5's jet side (decision 0029): a pie's and a
/// donut's label threshold in a file, and an app theme's rounded bar ends,
/// which a file holds square.
///
/// New in jet_office. Made as the C2 fixtures are (`c2_fixtures.dart`): the
/// data written by `XlsxSheet.writeChartData`, the charts added by
/// `XlsxSheet.addChart`, bound to it. [j5Charts] gives the charts as the
/// parts must hold them, for `test/drawingml/chart/chart_fixtures_test.dart`.
library;

import 'package:jet_charts_core/jet_charts_core.dart' show sliceShares;
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/drawingml/chart/chart_space.dart';

import 'c1_fixtures.dart' show C1Chart;
import 'c2_fixtures.dart';
import 'fixture.dart';

/// The fixtures of J5.
List<Fixture> j5Fixtures() => <Fixture>[_charts()];

/// The charts of `j5_charts` as made, before the workbook binds them to
/// its data: what `tool/write_j5_check.dart` adds to a Word document.
List<MadeChart> j5MadeCharts() => _made();

/// The charts of the J5 fixture [name], in the order of their parts, as
/// they read back: a label threshold as the smallest share it labels, which
/// writes the same deletes (decision 0029, point 4).
List<C1Chart> j5Charts(String name) => switch (name) {
  'j5_charts' => <C1Chart>[
    for (final C1Chart c in madeCharts(_made()))
      (
        space: DrawingChartSpace(
          chart: _asRead(c.space.chart),
          language: c.space.language,
          ids: c.space.ids,
        ),
        theme: c.theme,
      ),
  ],
  _ => throw ArgumentError.value(name, 'name', 'is not a J5 fixture'),
};

/// [chart] with its labels' `minShare` above 0 replaced by the smallest
/// share of a slice it labels, the threshold its part reads with.
Chart _asRead(Chart chart) {
  final double minShare = chart.dataLabels.minShare;
  if (minShare == 0) {
    return chart;
  }
  double smallest = 1;
  for (final ChartSeries s in chart.series) {
    for (final double? share in sliceShares(s.values.values)) {
      if (share != null && share >= minShare && share < smallest) {
        smallest = share;
      }
    }
  }
  return chart.copyWith(
    dataLabels: chart.dataLabels.copyWith(minShare: smallest),
  );
}

/// The sheet of `j5_charts`.
const String _sheet = 'Veri';

/// An app's theme: its own palette, font and colours, with rounded bar
/// ends of 6 pt on screen.
final ChartTheme _app = ChartTheme.fromColors(
  palette: <ChartColor>[
    ChartColor.rgb(0x1F6FB2),
    ChartColor.rgb(0xE07A2E),
    ChartColor.rgb(0x3E9B5A),
  ],
  fontFamily: 'Aptos',
  text: ChartColor.rgb(0x2B2B2B),
  background: ChartColor.rgb(0xFFFFFF),
  barCornerRadius: 6,
);

ChartSeries _series(String name, List<Object> categories, List<double> v) =>
    ChartSeries(
      name: ChartData<String>(values: <String?>[name]),
      categories: ChartData<Object>(values: categories),
      values: ChartData<double>(values: v),
    );

const List<Object> _regions = <Object>[
  'Kuzey',
  'Güney',
  'Doğu',
  'Batı',
  'Merkez',
];

const ChartDataLabels _threshold = ChartDataLabels(
  visible: true,
  minShare: 0.1,
);

/// The charts of `j5_charts`, each beside its data in a block of seven
/// rows of columns A to C of `Veri`, the charts two across from column F.
List<MadeChart> _made() {
  final List<Chart> charts = <Chart>[
    // The owner's reference pie (chart_reference_j5.xlsx): the labels of
    // Batı (5) and Merkez (3) are under 10 % and deleted.
    Chart(
      kind: ChartKind.pie,
      title: const ChartTitle(text: 'Pasta eşik'),
      dataLabels: _threshold,
      series: <ChartSeries>[
        _series('Satış', _regions, <double>[50, 30, 12, 5, 3]),
      ],
    ),
    // A donut of two series: the labels of Batı (8 %) and Merkez (2 %) in
    // 2025 and of Doğu (9.5 %) and Merkez (3.4 %) in 2026 are deleted; it
    // reads back with the smallest share labelled, 2026's Batı (10.3 %).
    Chart(
      kind: ChartKind.donut,
      title: const ChartTitle(text: 'Halka eşik'),
      dataLabels: _threshold.copyWith(showPercent: true, showValue: false),
      series: <ChartSeries>[
        _series('2025', _regions, <double>[50, 30, 12, 8, 2]),
        _series('2026', _regions, <double>[60, 29, 11, 12, 4]),
      ],
    ),
  ];
  return <MadeChart>[
    for (final (int i, Chart chart) in charts.indexed)
      (
        chart: chart,
        dataSheet: _sheet,
        row: 7 * i,
        column: 0,
        anchor: madeChartAnchor(0, 5 + i * 8),
        theme: ChartTheme.office,
        language: 'tr-TR',
      ),
    // A clustered column in the app's theme: its bars are rounded on screen
    // and square in the file.
    (
      chart: Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Kanal'),
        valueAxis: const ChartAxis(gridLines: true),
        series: <ChartSeries>[
          _series('Mağaza', _quarters, <double>[120, 135.5, 150, 142]),
          _series('Online', _quarters, <double>[80, 96, 110.25, 131]),
        ],
      ),
      dataSheet: _sheet,
      row: 14,
      column: 0,
      anchor: madeChartAnchor(15, 5),
      theme: _app,
      language: 'tr-TR',
    ),
  ];
}

const List<Object> _quarters = <Object>['Ç1', 'Ç2', 'Ç3', 'Ç4'];

/// `j5_charts`: the sheet `Veri` with a pie and a donut of two series whose
/// data labels' `minShare` is 0.1, in the Office theme, and a clustered
/// column chart in an app theme with `barCornerRadius` 6, each beside its
/// data.
Fixture _charts() =>
    madeChartsFixture('j5_charts', <String>[_sheet], _sheet, _made());
