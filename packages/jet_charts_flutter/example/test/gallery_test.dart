import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_charts_gallery/dashboard.dart';
import 'package:jet_charts_gallery/gallery.dart';
import 'package:jet_charts_gallery/main.dart';
import 'package:jet_core/jet_core.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the gallery holds the 14 J3 core charts, one_series, '
      'turkish_amounts, the 14 J4 core charts, the two J5 core charts, '
      'pie_threshold and scatter_labels, with unique names', () {
    final List<String> names = <String>[
      for (final GalleryEntry e in galleryEntries()) e.name,
    ];
    expect(names, <String>[
      'column_clustered',
      'column_stacked',
      'column_percent',
      'bar_clustered',
      'line_gap',
      'area_stacked',
      'column_negative',
      'column_eight_series',
      'column_long_labels',
      'column_data_labels',
      'legend_top',
      'legend_left',
      'legend_right',
      'tile',
      'one_series',
      'turkish_amounts',
      'line_smooth',
      'area_translucent',
      'pie_basic',
      'pie_small_slices',
      'pie_negative',
      'donut_center',
      'donut_two_series',
      'sparkline_line',
      'sparkline_area',
      'scatter_basic',
      'scatter_dates',
      'combo_column_line',
      'combo_area_column_line',
      'line_secondary',
      'column_rounded',
      'bar_rounded_stacked',
      'pie_threshold',
      'scatter_labels',
    ]);
  });

  test('scatter_labels is scatter_basic with its values labelled', () {
    final Chart basic = galleryEntries()
        .singleWhere((GalleryEntry e) => e.name == 'scatter_basic')
        .chart;
    final Chart labelled = galleryEntries()
        .singleWhere((GalleryEntry e) => e.name == 'scatter_labels')
        .chart;
    expect(labelled.series, basic.series);
    expect(labelled.dataLabels.visible, isTrue);
    expect(labelled.dataLabels.showValue, isTrue);
  });

  test('a sparkline is 120 by 40 points, every other entry 360 by 216', () {
    for (final GalleryEntry entry in galleryEntries()) {
      expect(
        entry.size,
        entry.chart.kind == ChartKind.sparkline
            ? const ChartSize(120, 40)
            : gallerySize,
        reason: entry.name,
      );
    }
  });

  test('only area_translucent, sparkline_area and the two rounded charts '
      'change the Office theme, and only its area opacity and line or its '
      'bar corner radius', () {
    for (final GalleryEntry entry in galleryEntries()) {
      final ChartTheme expected = switch (entry.name) {
        'area_translucent' => ChartTheme.office.copyWith(
          areaOpacity: 0.25,
          areaLine: true,
        ),
        'sparkline_area' => ChartTheme.office.copyWith(areaOpacity: 0.1),
        'column_rounded' => ChartTheme.office.copyWith(barCornerRadius: 4),
        'bar_rounded_stacked' => ChartTheme.office.copyWith(barCornerRadius: 6),
        _ => ChartTheme.office,
      };
      expect(entry.theme, expected, reason: entry.name);
    }
  });

  test('the dashboard themes share one font family and no rounded ends, '
      'light and dark, and the page holds its 14 tiles', () {
    expect(dashboardLightTheme.axisLabels.fontFamily, dashboardFontFamily);
    expect(dashboardDarkTheme.axisLabels.fontFamily, dashboardFontFamily);
    expect(
      dashboardLightTheme.background,
      isNot(dashboardDarkTheme.background),
    );
    expect(dashboardLightTheme.barCornerRadius, 0);
    expect(dashboardDarkTheme.barCornerRadius, 0);
    expect(dashboardTiles().map((DashboardTile t) => t.name), <String>[
      'donut_channels',
      'donut_invoices',
      'sparkline',
      'smooth_area',
      'smooth_areas',
      'column_clustered',
      'bar_stacked',
      'column_secondary',
      'scatter',
      'combination',
      'pie_labels',
      'line_365_days',
      'column_rounded',
      'pie_threshold',
    ]);
  });

  test('only column_rounded rounds its bars, on its own theme; '
      'pie_threshold leaves slices under 10 % unlabelled', () {
    for (final DashboardTile tile in dashboardTiles()) {
      final ChartTheme theme = tile.themeIn(dashboardLightTheme);
      if (tile.name == 'column_rounded') {
        expect(theme.barCornerRadius, 6);
        expect(tile.ownTheme, isTrue);
      } else {
        expect(theme, dashboardLightTheme, reason: tile.name);
        expect(tile.ownTheme, isFalse, reason: tile.name);
      }
    }
    final DashboardTile pie = dashboardTiles().singleWhere(
      (DashboardTile t) => t.name == 'pie_threshold',
    );
    expect(pie.chart.kind, ChartKind.pie);
    expect(pie.chart.dataLabels.minShare, 0.1);
  });

  test("pie_threshold is the owner's J5 reference pie: Batı and Merkez "
      'under 10 % go unlabelled', () {
    final GalleryEntry pie = galleryEntries().singleWhere(
      (GalleryEntry e) => e.name == 'pie_threshold',
    );
    expect(pie.chart.kind, ChartKind.pie);
    expect(pie.chart.title?.text, 'Pasta eşik');
    expect(pie.chart.dataLabels.minShare, 0.1);
    expect(pie.chart.series.single.categories.values, <Object?>[
      'Kuzey',
      'Güney',
      'Doğu',
      'Batı',
      'Merkez',
    ]);
    expect(pie.chart.series.single.values.values, <double?>[50, 30, 12, 5, 3]);
  });

  testWidgets('every entry lays out at its size without overlap', (
    WidgetTester tester,
  ) async {
    final FlutterTextMeasurer measurer = FlutterTextMeasurer();
    addTearDown(measurer.dispose);
    for (final FormatLocale locale in <FormatLocale>[
      FormatLocale.enUS,
      FormatLocale.trTR,
    ]) {
      for (final GalleryEntry entry in galleryEntries()) {
        final ChartLayout layout = layoutChart(
          entry.chart,
          theme: entry.theme,
          size: entry.size,
          measurer: measurer,
          locale: locale,
        );
        expect(
          findOverlaps(layout.primitives, layout.size),
          isEmpty,
          reason: entry.name,
        );
      }
    }
  });

  testWidgets('the first screen pumps without exceptions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GalleryApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('column_clustered'), findsOneWidget);
    expect(find.textContaining('Aptos Narrow'), findsOneWidget);
    final Size frame = tester.getSize(find.byType(JetChart).first);
    expect(frame, const Size(360, 216));
    expect(find.textContaining('overlaps: 0'), findsWidgets);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dashboard page shows its tiles light and dark under '
      'JetChartDefaults and names the font it got', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GalleryApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(dashboardFontFamily), findsOneWidget);
    expect(find.byType(JetChartDefaults), findsNWidgets(2));
    for (final String look in <String>['light', 'dark']) {
      final Finder scope = find.byWidgetPredicate(
        (Widget w) =>
            w is JetChartDefaults &&
            w.theme ==
                (look == 'light' ? dashboardLightTheme : dashboardDarkTheme),
      );
      expect(scope, findsOneWidget, reason: look);
      for (final DashboardTile tile in dashboardTiles()) {
        final Finder caption = find.text('${tile.name} ($look)');
        await tester.scrollUntilVisible(caption, 200);
        expect(caption, findsOneWidget);
      }
    }
    expect(find.textContaining('overlaps: 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every dashboard tile lays out without overlap, light and '
      'dark', (WidgetTester tester) async {
    final FlutterTextMeasurer measurer = FlutterTextMeasurer();
    addTearDown(measurer.dispose);
    for (final ChartTheme theme in <ChartTheme>[
      dashboardLightTheme,
      dashboardDarkTheme,
    ]) {
      for (final DashboardTile tile in dashboardTiles()) {
        final ChartLayout layout = layoutChart(
          tile.chart,
          theme: tile.themeIn(theme),
          size: dashboardTileSize,
          measurer: measurer,
          locale: FormatLocale.trTR,
        );
        expect(
          findOverlaps(layout.primitives, layout.size),
          isEmpty,
          reason: tile.name,
        );
      }
    }
  });
}
