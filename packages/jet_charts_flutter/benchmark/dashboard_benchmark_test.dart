// The benchmark prints its table; `print` is its output, as in the
// repository's other benchmarks.
// ignore_for_file: avoid_print
// The live painter count is a test hook, and this file a test outside
// `test/`.
// ignore_for_file: invalid_use_of_visible_for_testing_member

/// A dashboard page of chart tiles at 320 by 200, in an app's theme
/// (`ChartTheme.fromColors`): the time of each tile's first frame and of a
/// data change, of the J5 page of 14 tiles (the 12 of P3 and, from P4, a
/// column chart with rounded ends and a pie with a label threshold), and, on
/// the VM, the memory the page of 12 takes over an empty page with each
/// chart's own text measurer and with one shared measurer (decision 0029,
/// point 7).
///
/// Records figures and fails on nothing (`docs/benchmark.md`). The gate does
/// not run it.
///
/// - `flutter test benchmark/dashboard_benchmark_test.dart` times the tiles
///   and the page.
/// - `benchmark/dashboard_memory.sh` measures memory: it runs this file's
///   memory probe once per process, five times per variant, as the resident
///   set size of a process only grows back slowly once it has grown, and
///   prints the medians. Without `--dart-define=JET_DASHBOARD_VARIANT=…` the
///   probe is skipped.
/// - Chrome, time only: copy this file to `test/zz_dashboard_benchmark_test.dart`
///   and `benchmark/src/` to `test/src/`, run `flutter test --platform chrome
///   test/zz_dashboard_benchmark_test.dart` and delete both copies.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_charts_flutter/src/text_measurer.dart'
    show debugLivePainterCount;

import 'src/rss_probe.dart';

const int _warmUp = 3;
const int _runs = 10;
const Size _tile = Size(320, 200);
const Size _page = Size(4 * 320, 4 * 200);

/// The tiles of P3's page, whose memory the probe measures (decision 0029,
/// point 7); the page of J5 adds two after them.
const int _p3Tiles = 12;

/// The memory probe's variant, from `--dart-define`; empty skips the probe.
const String _variant = String.fromEnvironment('JET_DASHBOARD_VARIANT');

/// An app's theme, from its own colours: fictional, this library's own.
final ChartTheme _theme = ChartTheme.fromColors(
  palette: <ChartColor>[
    ChartColor.rgb(0x2563EB),
    ChartColor.rgb(0x10B981),
    ChartColor.rgb(0xF59E0B),
    ChartColor.rgb(0xEF4444),
    ChartColor.rgb(0x8B5CF6),
  ],
  fontFamily: 'Inter',
  text: ChartColor.rgb(0x1F2937),
  background: ChartColor.rgb(0xFFFFFF),
).copyWith(areaOpacity: 0.3, areaLine: true);

/// [_theme] with rounded bar ends of 6 pt, the J5 column tile's own.
final ChartTheme _rounded = _theme.copyWith(barCornerRadius: 6);

/// The theme of tile [i]: [_rounded] for the rounded column, else [_theme].
ChartTheme _themeOf(int i) => _names[i] == 'rounded column' ? _rounded : _theme;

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

/// [count] values of a wave around [base], shifted by [phase].
List<double?> _wave(int count, double base, double phase) => <double?>[
  for (int i = 0; i < count; i++)
    base + 30 * ((i * 7 + phase * 13) % 17) / 17 + (i % 11) * 2 + phase,
];

/// The 14 tiles of the page; [factor] scales every value, for a data change.
/// The first [_p3Tiles] are P3's.
List<Chart> _tiles(double factor) {
  List<double?> scaled(List<double?> values) => <double?>[
    for (final double? v in values) v == null ? null : v * factor,
  ];
  final List<Object> days = <Object>[
    for (int i = 0; i < 365; i++) DateTime(2026, 1, 1).add(Duration(days: i)),
  ];
  return <Chart>[
    Chart(
      kind: ChartKind.donut,
      title: const ChartTitle(text: 'Satış kanalları'),
      series: <ChartSeries>[
        _series('Satış', _stores, scaled(<double?>[42, 31, 18, 9])),
      ],
      holeSizePercent: 60,
      centerText: 'Toplam ${(100 * factor).round()}',
      dataLabels: const ChartDataLabels(
        visible: true,
        showValue: false,
        showPercent: true,
        minShare: 0.1,
      ),
    ),
    Chart(
      kind: ChartKind.donut,
      title: const ChartTitle(text: 'Fatura durumu'),
      series: <ChartSeries>[
        _series('Fatura', const <Object>[
          'Ödendi',
          'Bekliyor',
          'Gecikti',
        ], scaled(<double?>[64, 25, 11])),
      ],
      holeSizePercent: 60,
      centerText: '${(1250 * factor).round()} ₺',
      dataLabels: const ChartDataLabels(
        visible: true,
        showValue: false,
        showPercent: true,
        minShare: 0.1,
      ),
    ),
    Chart(
      kind: ChartKind.sparkline,
      series: <ChartSeries>[
        _series('İade', const <Object>[], scaled(_wave(30, 10, 1))),
      ],
      valueAxis: const ChartAxis(min: 0),
    ),
    Chart(
      kind: ChartKind.area,
      title: const ChartTitle(text: 'Gelir'),
      series: <ChartSeries>[
        _series(
          'Gelir',
          _months,
          scaled(_wave(12, 50, 0)),
        ).copyWith(smooth: true),
      ],
    ),
    Chart(
      kind: ChartKind.area,
      title: const ChartTitle(text: 'Gider'),
      series: <ChartSeries>[
        _series(
          'Gider',
          _months,
          scaled(_wave(12, 40, 2)),
        ).copyWith(smooth: true),
        _series(
          'Vergi',
          _months,
          scaled(_wave(12, 10, 3)),
        ).copyWith(smooth: true),
      ],
    ),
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
          ], scaled(_wave(4, 40, s.toDouble()))),
      ],
    ),
    Chart(
      kind: ChartKind.bar,
      grouping: ChartGrouping.stacked,
      title: const ChartTitle(text: 'Stok'),
      series: <ChartSeries>[
        for (int s = 0; s < 3; s++)
          _series(
            const <String>['Depo', 'Yolda', 'Rezerve'][s],
            _stores,
            scaled(_wave(4, 20, s.toDouble())),
          ),
      ],
    ),
    Chart(
      kind: ChartKind.column,
      title: const ChartTitle(text: 'Satış ve adet'),
      series: <ChartSeries>[
        _series('Satış', _months.sublist(0, 6), scaled(_wave(6, 50, 0))),
        _series(
          'Adet',
          _months.sublist(0, 6),
          scaled(_wave(6, 500, 1)),
        ).copyWith(axis: ChartAxisBinding.secondary),
      ],
      secondaryValueAxis: const ChartAxis(),
    ),
    Chart(
      kind: ChartKind.scatter,
      title: const ChartTitle(text: 'Fiyat ve adet'),
      series: <ChartSeries>[
        _series('Ürünler', <Object>[
          for (int i = 0; i < 40; i++) (i * 37 % 100).toDouble(),
        ], scaled(_wave(40, 20, 4))),
      ],
    ),
    Chart(
      kind: ChartKind.combination,
      title: const ChartTitle(text: 'Hedef'),
      series: <ChartSeries>[
        _series(
          'Gerçek',
          _months,
          scaled(_wave(12, 40, 1)),
          kind: ChartKind.column,
        ),
        _series(
          'Hedef',
          _months,
          scaled(_wave(12, 45, 5)),
          kind: ChartKind.line,
        ),
      ],
    ),
    Chart(
      kind: ChartKind.pie,
      title: const ChartTitle(text: 'Bölgeler'),
      series: <ChartSeries>[
        _series('Bölge', const <Object>[
          'Kuzey',
          'Güney',
          'Doğu',
          'Batı',
          'Merkez',
        ], scaled(<double?>[30, 25, 20, 15, 10])),
      ],
      dataLabels: const ChartDataLabels(visible: true, showPercent: true),
    ),
    Chart(
      kind: ChartKind.line,
      title: const ChartTitle(text: 'Günlük ziyaret'),
      series: <ChartSeries>[
        _series('Ziyaret', days, scaled(_wave(365, 80, 0))),
      ],
      categoryAxis: const ChartAxis(formatCode: 'd mmm'),
    ),
    Chart(
      kind: ChartKind.column,
      title: const ChartTitle(text: 'Kanal'),
      valueAxis: const ChartAxis(gridLines: true),
      series: <ChartSeries>[
        _series('Mağaza', const <Object>[
          'Ç1',
          'Ç2',
          'Ç3',
          'Ç4',
        ], scaled(<double?>[120, 135.5, 150, 142])),
        _series('Online', const <Object>[
          'Ç1',
          'Ç2',
          'Ç3',
          'Ç4',
        ], scaled(<double?>[80, 96, 110.25, 131])),
      ],
    ),
    Chart(
      kind: ChartKind.pie,
      title: const ChartTitle(text: 'Pasta eşik'),
      series: <ChartSeries>[
        _series('Satış', const <Object>[
          'Kuzey',
          'Güney',
          'Doğu',
          'Batı',
          'Merkez',
        ], scaled(<double?>[50, 30, 12, 5, 3])),
      ],
      dataLabels: const ChartDataLabels(visible: true, minShare: 0.1),
    ),
  ];
}

/// The page: the tiles in a grid of 4 across, each built by [tile].
Widget _pageOf(List<Chart> charts, Widget Function(int i, Chart c) tile) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: _page,
            child: Wrap(
              children: <Widget>[
                for (int i = 0; i < charts.length; i++)
                  SizedBox.fromSize(
                    key: ValueKey<int>(i),
                    size: _tile,
                    child: tile(i, charts[i]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

/// A tile the benchmark lays out itself with [measurer], a test-only
/// stand-in for `JetChart` (no states, interaction or animation) that lets
/// one measurer serve every tile.
final class _MeasuredTile extends StatelessWidget {
  const _MeasuredTile(this.chart, this.measurer);

  final Chart chart;
  final FlutterTextMeasurer measurer;

  @override
  Widget build(BuildContext context) {
    final ChartLayout layout = layoutChart(
      chart,
      theme: _theme,
      size: ChartSize(_tile.width, _tile.height),
      measurer: measurer,
    );
    return CustomPaint(
      size: _tile,
      painter: ChartLayoutPainter(
        primitives: layout.primitives,
        measurer: measurer,
      ),
    );
  }
}

/// Pumps [widget] and returns the elapsed milliseconds.
Future<double> _timed(WidgetTester tester, Widget widget) async {
  final Stopwatch watch = Stopwatch()..start();
  await tester.pumpWidget(widget);
  watch.stop();
  return watch.elapsedMicroseconds / 1000;
}

double _median(List<double> values) {
  final List<double> sorted = List<double>.of(values)..sort();
  return sorted[sorted.length ~/ 2];
}

String _ms(double value) => value.toStringAsFixed(2).padLeft(8);

void _useViewOf(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const List<String> _names = <String>[
  'donut, total',
  'donut, total',
  'sparkline',
  'smooth area',
  'smooth areas',
  'clustered column',
  'stacked bar',
  'column, 2nd axis',
  'scatter',
  'combination',
  'pie, labels',
  'line, 365 days',
  'rounded column',
  'pie, threshold',
];

void main() {
  testWidgets('each tile: first frame and data change (ms)', (
    WidgetTester tester,
  ) async {
    _useViewOf(tester, _page);
    final List<Chart> before = _tiles(1);
    final List<Chart> after = _tiles(1.25);
    print('tile                first    change');
    for (int t = 0; t < before.length; t++) {
      final List<double> first = <double>[];
      final List<double> change = <double>[];
      for (int run = 0; run < _warmUp + _runs; run++) {
        await tester.pumpWidget(const SizedBox());
        final double f = await _timed(
          tester,
          _pageOf(<Chart>[before[t]], (int i, Chart c) {
            return JetChart(chart: c, theme: _themeOf(t));
          }),
        );
        final Stopwatch watch = Stopwatch()..start();
        await tester.pumpWidget(
          _pageOf(<Chart>[after[t]], (int i, Chart c) {
            return JetChart(chart: c, theme: _themeOf(t));
          }),
        );
        // The data change animates; its frames count too.
        await tester.pumpAndSettle();
        watch.stop();
        if (run >= _warmUp) {
          first.add(f);
          change.add(watch.elapsedMicroseconds / 1000);
        }
      }
      print(
        '${_names[t].padRight(17)}${_ms(_median(first))}${_ms(_median(change))}',
      );
    }
  });

  testWidgets('the page: first frame and data change (ms)', (
    WidgetTester tester,
  ) async {
    _useViewOf(tester, _page);
    final List<Chart> before = _tiles(1);
    final List<Chart> after = _tiles(1.25);
    final List<double> first = <double>[];
    final List<double> change = <double>[];
    for (int run = 0; run < _warmUp + _runs; run++) {
      await tester.pumpWidget(const SizedBox());
      final double f = await _timed(
        tester,
        _pageOf(
          before,
          (int i, Chart c) => JetChart(chart: c, theme: _themeOf(i)),
        ),
      );
      final Stopwatch watch = Stopwatch()..start();
      await tester.pumpWidget(
        _pageOf(
          after,
          (int i, Chart c) => JetChart(chart: c, theme: _themeOf(i)),
        ),
      );
      await tester.pumpAndSettle();
      watch.stop();
      if (run >= _warmUp) {
        first.add(f);
        change.add(watch.elapsedMicroseconds / 1000);
      }
    }
    print(
      'page of ${before.length} tiles: first ${_ms(_median(first))}, '
      'change ${_ms(_median(change))}',
    );
  });

  testWidgets(
    'memory probe: RSS over an empty page and live painters',
    (WidgetTester tester) async {
      _useViewOf(tester, _page);
      // P3's page of 12, so the figures of decision 0029, point 7, stay
      // comparable.
      final List<Chart> before = _tiles(1).sublist(0, _p3Tiles);
      final List<Chart> after = _tiles(1.25).sublist(0, _p3Tiles);
      // The empty page: the same grid of empty tiles, after one text laid
      // out in the theme's font, so the text engine's one-time cost is in
      // the baseline and the delta is the charts'.
      TextPainter(
          text: TextSpan(
            text: 'Satış',
            style: TextStyle(
              fontFamily: _theme.titleText.fontFamily,
              fontSize: 14,
            ),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..dispose();
      await tester.pumpWidget(
        _pageOf(before, (int i, Chart c) => const SizedBox.expand()),
      );
      await tester.pump();
      final int empty = currentRss()!;
      final int livesBefore = debugLivePainterCount;

      final FlutterTextMeasurer shared = FlutterTextMeasurer();
      final List<FlutterTextMeasurer> own = <FlutterTextMeasurer>[
        for (int i = 0; i < before.length; i++) FlutterTextMeasurer(),
      ];
      Widget page(List<Chart> charts) => switch (_variant) {
        'jetchart' => _pageOf(
          charts,
          (int i, Chart c) => JetChart(chart: c, theme: _theme),
        ),
        'own' => _pageOf(charts, (int i, Chart c) => _MeasuredTile(c, own[i])),
        'shared' => _pageOf(
          charts,
          (int i, Chart c) => _MeasuredTile(c, shared),
        ),
        _ => throw ArgumentError.value(_variant, 'JET_DASHBOARD_VARIANT'),
      };
      await tester.pumpWidget(page(before));
      await tester.pumpWidget(page(after));
      await tester.pumpAndSettle();
      final int full = currentRss()!;
      final int painters = debugLivePainterCount - livesBefore;
      print('RESULT $_variant rss ${full - empty} painters $painters');

      await tester.pumpWidget(const SizedBox());
      shared.dispose();
      for (final FlutterTextMeasurer m in own) {
        m.dispose();
      }
    },
    // Run by benchmark/dashboard_memory.sh, which sets the variant.
    skip: _variant.isEmpty,
  );
}
