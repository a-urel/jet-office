// The code of docs/migrating.md, mirrored: every block the page marks
// `flutter` or `model` is copied here exactly, the charts are laid out
// without an overlap and pumped, and a test fails when a block of the page
// is not found here word for word (the root's
// test/docs/migrating_export_doc_test.dart holds the `export` blocks). It
// reads the page from disk, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_core/jet_core.dart';

import 'support/doc_blocks.dart';

// --- docs/migrating.md: Themes (model) ---------------------------------

final ChartTheme appTheme = ChartTheme.fromColors(
  palette: <ChartColor>[
    ChartColor.rgb(0x2563EB),
    ChartColor.rgb(0x10B981),
    ChartColor.rgb(0xF59E0B),
  ],
  fontFamily: 'Inter', // the family the app registered in its pubspec
  text: ChartColor.rgb(0x1F2937),
  background: ChartColor.rgb(0xFFFFFF),
  barCornerRadius: 4,
);

// --- docs/migrating.md: Themes (flutter) -------------------------------

Widget defaults(Widget dashboard) => JetChartDefaults(
  theme: appTheme,
  locale: FormatLocale.trTR,
  strings: JetChartStrings.tr,
  fontFamilyFallback: const <String>['Noto Sans'],
  child: dashboard,
);

// --- docs/migrating.md: The ideas, mapped (model) ----------------------

ChartSeries series(String name, List<Object?> categories, List<double?> v) =>
    ChartSeries(
      name: ChartData<String>(values: <String?>[name]),
      categories: ChartData<Object>(values: categories),
      values: ChartData<double>(values: v),
    );

const List<Object?> months = <Object?>['Oca', 'Şub', 'Mar', 'Nis'];

/// Revenue as columns and the number of sales as a smooth line on a second
/// axis, amounts in millions.
final Chart revenue = Chart(
  kind: ChartKind.combination,
  title: const ChartTitle(text: 'Ciro ve adet'),
  series: <ChartSeries>[
    series('Ciro', months, <double?>[
      1200000,
      1850000,
      1500000,
      2300000,
    ]).copyWith(kind: ChartKind.column, formatCode: '#,##0.0,," Mn"'),
    series('Adet', months, <double?>[310, 402, 365, 451]).copyWith(
      kind: ChartKind.line,
      axis: ChartAxisBinding.secondary,
      smooth: true,
    ),
  ],
  valueAxis: const ChartAxis(formatCode: '#,##0.0,," Mn"'),
  secondaryValueAxis: const ChartAxis(min: 0),
);

/// Shares by channel: a donut, its small slices unlabelled.
final Chart channels = Chart(
  kind: ChartKind.donut,
  title: const ChartTitle(text: 'Kanallar'),
  holeSizePercent: 60,
  dataLabels: const ChartDataLabels(
    visible: true,
    showValue: false,
    showPercent: true,
    minShare: 0.05,
  ),
  series: <ChartSeries>[
    series(
      'Kanal',
      <Object?>['Mağaza', 'Online', 'Toptan', 'Diğer'],
      <double?>[5200000, 3100000, 1500000, 200000],
    ),
  ],
);

/// On screen, the total in the hole; a file cannot carry it.
final Chart channelsWithTotal = channels.copyWith(centerText: '10,0 Mn');

/// The theme's look: translucent areas with a top line, no dots on lines,
/// wider bars and a wider gap between slices.
final ChartTheme dashboardTheme = appTheme.copyWith(
  areaOpacity: 0.25,
  areaLine: true,
  lineMarkers: false,
  gapWidthPercent: 80,
  sliceBorderWidth: 2,
);

// --- docs/migrating.md: The ideas, mapped (flutter) --------------------

final List<Object?> opened = <Object?>[];
void openMonth(Object? category) => opened.add(category);
final ValueNotifier<String?> highlighted = ValueNotifier<String?>(null);

Widget touch() => JetChart(
  chart: revenue,
  theme: dashboardTheme,
  onTap: (JetChartHit hit) => openMonth(hit.tooltip?.category),
  onHover: (JetChartHit? hit) => highlighted.value = hit?.id,
  tooltipLines: (ChartTooltip tooltip) => <String>['Hedef: 2,0 Mn'],
);

// -----------------------------------------------------------------------

void main() {
  test('every flutter and model block of the page is in this file', () {
    final String page = File('docs/migrating.md').readAsStringSync();
    final String here = File('test/migrating_doc_test.dart').readAsStringSync();
    final List<String> blocks = markedDartBlocks(page, <String>{
      'flutter',
      'model',
    });
    expect(blocks, hasLength(4), reason: 'two model and two flutter blocks');
    for (final String block in blocks) {
      expect(
        squashed(here),
        contains(squashed(block)),
        reason: 'copy this block of docs/migrating.md here:\n$block',
      );
    }
  });

  test('the charts lay out without an overlap in the page\'s themes', () {
    final FlutterTextMeasurer measurer = FlutterTextMeasurer();
    addTearDown(measurer.dispose);
    for (final ChartTheme theme in <ChartTheme>[appTheme, dashboardTheme]) {
      for (final Chart chart in <Chart>[revenue, channelsWithTotal]) {
        const ChartSize size = ChartSize(360, 216);
        final ChartLayout layout = layoutChart(
          chart,
          theme: theme,
          size: size,
          measurer: measurer,
          locale: FormatLocale.trTR,
        );
        expect(findOverlaps(layout.primitives, size), isEmpty);
      }
    }
  });

  testWidgets('the defaults and the touch chart pump', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: defaults(
            SizedBox(
              width: 360,
              height: 216,
              child: Column(
                children: <Widget>[
                  Expanded(child: touch()),
                  Expanded(child: JetChart(chart: channelsWithTotal)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JetChart), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
