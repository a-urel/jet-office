/// The dashboard page's tiles and themes: the 12 tiles of the J5 dashboard
/// benchmark (`packages/jet_charts_flutter/benchmark/
/// dashboard_benchmark_test.dart`, the same charts), a column chart with
/// rounded ends and a pie whose small slices go unlabelled, in an app theme
/// of `ChartTheme.fromColors`, light and dark, to look at on screen only
/// (Excel has no such theme, so the workbook does not hold them).
///
/// The data is fictional and the palette this library's own (the one of
/// `docs/app-themes.md`).
///
/// Pure Dart, no Flutter.
library;

import 'package:jet_charts_core/jet_charts_core.dart';

/// The font family of the dashboard themes. The app bundles no font, so it
/// is drawn only when installed; the page says whether it was found.
const String dashboardFontFamily = 'Inter';

/// The size of every tile, in points.
const ChartSize dashboardTileSize = ChartSize(320, 200);

/// The series colours of the light theme.
final List<ChartColor> _lightPalette = <ChartColor>[
  ChartColor.rgb(0x2563EB),
  ChartColor.rgb(0x10B981),
  ChartColor.rgb(0xF59E0B),
  ChartColor.rgb(0xEF4444),
  ChartColor.rgb(0x8B5CF6),
];

/// The series colours of the dark theme: the light ones, brighter.
final List<ChartColor> _darkPalette = <ChartColor>[
  ChartColor.rgb(0x60A5FA),
  ChartColor.rgb(0x34D399),
  ChartColor.rgb(0xFBBF24),
  ChartColor.rgb(0xF87171),
  ChartColor.rgb(0xA78BFA),
];

/// The light dashboard theme: dark grey text on white,
/// [dashboardFontFamily], translucent areas with an edge line.
final ChartTheme dashboardLightTheme = ChartTheme.fromColors(
  palette: _lightPalette,
  fontFamily: dashboardFontFamily,
  text: ChartColor.rgb(0x1F2937),
  background: ChartColor.rgb(0xFFFFFF),
).copyWith(areaOpacity: 0.3, areaLine: true);

/// The dark dashboard theme: light grey text on near black,
/// [dashboardFontFamily], translucent areas with an edge line.
final ChartTheme dashboardDarkTheme = ChartTheme.fromColors(
  palette: _darkPalette,
  fontFamily: dashboardFontFamily,
  text: ChartColor.rgb(0xE5E7EB),
  background: ChartColor.rgb(0x111827),
).copyWith(areaOpacity: 0.3, areaLine: true);

/// One tile of the dashboard.
final class DashboardTile {
  /// Creates a tile named [name] of [chart]; [cornerRadius] above 0 rounds
  /// its bars' ends with a theme of its own.
  const DashboardTile(this.name, this.chart, {this.cornerRadius = 0});

  /// The name, the tile's caption.
  final String name;

  /// The chart.
  final Chart chart;

  /// The bar corner radius of the tile's own theme, or 0 when the tile takes
  /// the page's theme as it is.
  final double cornerRadius;

  /// Whether the tile sets its own theme, so it does not take the
  /// `JetChartDefaults` theme as it is.
  bool get ownTheme => cornerRadius > 0;

  /// The theme the tile is drawn in on a page of [scope]: [scope] itself, or
  /// [scope] with the tile's [cornerRadius].
  ChartTheme themeIn(ChartTheme scope) =>
      ownTheme ? scope.copyWith(barCornerRadius: cornerRadius) : scope;

  @override
  String toString() => 'DashboardTile($name)';
}

const List<String> _months = <String>[
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

const List<String> _stores = <String>['Mağaza', 'Online', 'Bayi', 'Diğer'];

const List<String> _regions = <String>[
  'Kuzey',
  'Güney',
  'Doğu',
  'Batı',
  'Merkez',
];

ChartSeries _series(
  String name,
  List<Object> categories,
  List<double?> values, {
  ChartKind? kind,
}) => ChartSeries(
  name: ChartData<String>(values: <String?>[name]),
  categories: ChartData<Object>(values: categories),
  values: ChartData<double>(values: values),
  kind: kind,
);

/// [count] values of a wave around [base], shifted by [phase], as the
/// benchmark makes them.
List<double?> _wave(int count, double base, double phase) => <double?>[
  for (int i = 0; i < count; i++)
    base + 30 * ((i * 7 + phase * 13) % 17) / 17 + (i % 11) * 2 + phase,
];

/// The dashboard's tiles, in the page's order: the benchmark's 12 (two
/// donuts with totals, a sparkline, two smooth trends with translucent
/// areas, a clustered column, a stacked bar, a column with a secondary
/// axis, a scatter chart, a combination, a pie with labels and a line of
/// 365 days), then `column_rounded` (rounded ends of 6 pt, its own theme)
/// and `pie_threshold` (labels under 10 % left out, `minShare` 0.1).
List<DashboardTile> dashboardTiles() {
  final List<Object> days = <Object>[
    for (int i = 0; i < 365; i++) DateTime(2026, 1, 1).add(Duration(days: i)),
  ];
  return <DashboardTile>[
    DashboardTile(
      'donut_channels',
      Chart(
        kind: ChartKind.donut,
        title: const ChartTitle(text: 'Satış kanalları'),
        series: <ChartSeries>[
          _series('Satış', _stores, <double?>[42, 31, 18, 9]),
        ],
        holeSizePercent: 60,
        centerText: 'Toplam 100',
        dataLabels: const ChartDataLabels(
          visible: true,
          showValue: false,
          showPercent: true,
          minShare: 0.1,
        ),
      ),
    ),
    DashboardTile(
      'donut_invoices',
      Chart(
        kind: ChartKind.donut,
        title: const ChartTitle(text: 'Fatura durumu'),
        series: <ChartSeries>[
          _series(
            'Fatura',
            const <Object>['Ödendi', 'Bekliyor', 'Gecikti'],
            <double?>[64, 25, 11],
          ),
        ],
        holeSizePercent: 60,
        centerText: '1250 ₺',
        dataLabels: const ChartDataLabels(
          visible: true,
          showValue: false,
          showPercent: true,
          minShare: 0.1,
        ),
      ),
    ),
    DashboardTile(
      'sparkline',
      Chart(
        kind: ChartKind.sparkline,
        series: <ChartSeries>[
          _series('İade', const <Object>[], _wave(30, 10, 1)),
        ],
        valueAxis: const ChartAxis(min: 0),
      ),
    ),
    DashboardTile(
      'smooth_area',
      Chart(
        kind: ChartKind.area,
        title: const ChartTitle(text: 'Gelir'),
        series: <ChartSeries>[
          _series('Gelir', _months, _wave(12, 50, 0)).copyWith(smooth: true),
        ],
      ),
    ),
    DashboardTile(
      'smooth_areas',
      Chart(
        kind: ChartKind.area,
        title: const ChartTitle(text: 'Gider'),
        series: <ChartSeries>[
          _series('Gider', _months, _wave(12, 40, 2)).copyWith(smooth: true),
          _series('Vergi', _months, _wave(12, 10, 3)).copyWith(smooth: true),
        ],
      ),
    ),
    DashboardTile(
      'column_clustered',
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Çeyrekler'),
        series: <ChartSeries>[
          for (int s = 0; s < 3; s++)
            _series('${2024 + s}', const <Object>[
              'Ç1',
              'Ç2',
              'Ç3',
              'Ç4',
            ], _wave(4, 40, s.toDouble())),
        ],
      ),
    ),
    DashboardTile(
      'bar_stacked',
      Chart(
        kind: ChartKind.bar,
        grouping: ChartGrouping.stacked,
        title: const ChartTitle(text: 'Stok'),
        series: <ChartSeries>[
          for (int s = 0; s < 3; s++)
            _series(
              const <String>['Depo', 'Yolda', 'Rezerve'][s],
              _stores,
              _wave(4, 20, s.toDouble()),
            ),
        ],
      ),
    ),
    DashboardTile(
      'column_secondary',
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Satış ve adet'),
        series: <ChartSeries>[
          _series('Satış', _months.sublist(0, 6), _wave(6, 50, 0)),
          _series(
            'Adet',
            _months.sublist(0, 6),
            _wave(6, 500, 1),
          ).copyWith(axis: ChartAxisBinding.secondary),
        ],
        secondaryValueAxis: const ChartAxis(),
      ),
    ),
    DashboardTile(
      'scatter',
      Chart(
        kind: ChartKind.scatter,
        title: const ChartTitle(text: 'Fiyat ve adet'),
        series: <ChartSeries>[
          _series('Ürünler', <Object>[
            for (int i = 0; i < 40; i++) (i * 37 % 100).toDouble(),
          ], _wave(40, 20, 4)),
        ],
      ),
    ),
    DashboardTile(
      'combination',
      Chart(
        kind: ChartKind.combination,
        title: const ChartTitle(text: 'Hedef'),
        series: <ChartSeries>[
          _series('Gerçek', _months, _wave(12, 40, 1), kind: ChartKind.column),
          _series('Hedef', _months, _wave(12, 45, 5), kind: ChartKind.line),
        ],
      ),
    ),
    DashboardTile(
      'pie_labels',
      Chart(
        kind: ChartKind.pie,
        title: const ChartTitle(text: 'Bölgeler'),
        series: <ChartSeries>[
          _series('Bölge', _regions, <double?>[30, 25, 20, 15, 10]),
        ],
        dataLabels: const ChartDataLabels(visible: true, showPercent: true),
      ),
    ),
    DashboardTile(
      'line_365_days',
      Chart(
        kind: ChartKind.line,
        title: const ChartTitle(text: 'Günlük ziyaret'),
        series: <ChartSeries>[_series('Ziyaret', days, _wave(365, 80, 0))],
        categoryAxis: const ChartAxis(formatCode: 'd mmm'),
      ),
    ),
    DashboardTile(
      'column_rounded',
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Kanal'),
        valueAxis: const ChartAxis(gridLines: true),
        series: <ChartSeries>[
          _series(
            'Mağaza',
            const <Object>['Ç1', 'Ç2', 'Ç3', 'Ç4'],
            <double?>[120, 135.5, 150, 142],
          ),
          _series(
            'Online',
            const <Object>['Ç1', 'Ç2', 'Ç3', 'Ç4'],
            <double?>[80, 96, 110.25, 131],
          ),
        ],
      ),
      cornerRadius: 6,
    ),
    DashboardTile(
      'pie_threshold',
      Chart(
        kind: ChartKind.pie,
        title: const ChartTitle(text: 'Pasta eşik'),
        series: <ChartSeries>[
          _series('Satış', _regions, <double?>[50, 30, 12, 5, 3]),
        ],
        dataLabels: const ChartDataLabels(visible: true, minShare: 0.1),
      ),
    ),
  ];
}
