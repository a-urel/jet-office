// JetChart and fonts: a font that arrives after the first frame lays the
// chart out again with a new measurer, and the fallback list reaches it.
//
// Loading a font registers it with the engine for the whole test isolate,
// so each test names a family of its own; it reads `test/fonts/` with
// `dart:io`, so the file runs on the VM only (decision 0029, point 6).
@TestOn('vm')
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_charts_flutter/src/jet_chart.dart' show JetChartState;
import 'package:jet_charts_flutter/src/text_measurer.dart'
    show debugLivePainterCount;

import 'support/charts.dart';
import 'support/fonts.dart';

Chart _chart(String name) => goldenCharts()
    .firstWhere(((String, Chart, ChartSize) g) => g.$1 == name)
    .$2;

Chart _changed(Chart chart) => Chart(
  kind: chart.kind,
  grouping: chart.grouping,
  title: chart.title,
  legend: chart.legend,
  series: <ChartSeries>[
    for (final ChartSeries s in chart.series)
      ChartSeries(
        name: s.name,
        categories: s.categories,
        values: ChartData<double>(
          values: <double?>[
            for (final double? v in s.values.values) v == null ? null : v * 2,
          ],
        ),
      ),
  ],
);

/// [ChartTheme.office] with every chart text in [family].
ChartTheme _themeIn(String family) {
  final ChartTheme office = ChartTheme.office;
  return office.copyWith(
    titleText: office.titleText.copyWith(fontFamily: family),
    axisLabels: office.axisLabels.copyWith(fontFamily: family),
    legendText: office.legendText.copyWith(fontFamily: family),
    dataLabels: office.dataLabels.copyWith(fontFamily: family),
  );
}

Widget _app(Widget child) => MediaQuery(
  data: const MediaQueryData(),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: SizedBox(width: 480, height: 300, child: child)),
  ),
);

JetChartState _state(WidgetTester tester) =>
    tester.state<JetChartState>(find.byType(JetChart));

TextPrimitive _title(ChartLayout layout) => layout.primitives
    .whereType<TextPrimitive>()
    .firstWhere((TextPrimitive t) => t.id == 'title');

void main() {
  testWidgets('a family that loads later lays the chart out again', (
    WidgetTester tester,
  ) async {
    final Chart chart = _chart('column_clustered');
    final ChartTheme theme = _themeIn('JetFontLater');
    await tester.pumpWidget(_app(JetChart(chart: chart, theme: theme)));
    final JetChartState state = _state(tester);
    final ChartLayout before = state.currentLayout!;
    final FlutterTextMeasurer measurerBefore = state.measurer!;
    final double widthBefore = _title(before).rect.width;
    final int countBefore = state.layoutCount;

    await tester.runAsync(() => loadTestFontAs('JetFontLater'));
    await tester.pump();

    final ChartLayout after = state.currentLayout!;
    expect(state.layoutCount, countBefore + 1);
    expect(identical(state.measurer, measurerBefore), isFalse);
    expect(_title(after).rect.width, isNot(closeTo(widthBefore, 0.5)));
    // No animation: a font change snaps, as a theme change does.
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a font change during an animation ends it', (
    WidgetTester tester,
  ) async {
    final Chart chart = _chart('column_clustered');
    final ChartTheme theme = _themeIn('JetFontDuring');
    await tester.pumpWidget(_app(JetChart(chart: chart, theme: theme)));
    await tester.pumpWidget(
      _app(JetChart(chart: _changed(chart), theme: theme)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.runAsync(() => loadTestFontAs('JetFontDuring'));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the old measurer is disposed and the painter repaints', (
    WidgetTester tester,
  ) async {
    final ChartTheme theme = _themeIn('JetFontRepaint');
    await tester.pumpWidget(
      _app(JetChart(chart: _chart('column_clustered'), theme: theme)),
    );
    final JetChartState state = _state(tester);
    final FlutterTextMeasurer old = state.measurer!;
    final int live = debugLivePainterCount;
    expect(live, greaterThan(0));
    final ChartLayoutPainter painterBefore =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(JetChart),
                    matching: find.byWidgetPredicate(
                      (Widget w) =>
                          w is CustomPaint && w.painter is ChartLayoutPainter,
                    ),
                  ),
                )
                .painter!
            as ChartLayoutPainter;
    expect(identical(painterBefore.measurer, old), isTrue);

    await tester.runAsync(() => loadTestFontAs('JetFontRepaint'));
    await tester.pump();

    final ChartLayoutPainter painterAfter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(JetChart),
                    matching: find.byWidgetPredicate(
                      (Widget w) =>
                          w is CustomPaint && w.painter is ChartLayoutPainter,
                    ),
                  ),
                )
                .painter!
            as ChartLayoutPainter;
    expect(identical(painterAfter.measurer, state.measurer), isTrue);
    expect(painterAfter.shouldRepaint(painterBefore), isTrue);
    // The old measurer's painters are gone: only the new one's are alive.
    expect(debugLivePainterCount, live);
  });

  testWidgets('a font change after the chart left does nothing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        JetChart(
          chart: _chart('column_clustered'),
          theme: _themeIn('JetFontGone'),
        ),
      ),
    );
    await tester.pumpWidget(_app(const SizedBox()));
    await tester.runAsync(() => loadTestFontAs('JetFontGone'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('fontFamilyFallback reaches the measurer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        JetChart(
          chart: _chart('column_clustered'),
          fontFamilyFallback: const <String>['Noto Sans', 'Roboto'],
        ),
      ),
    );
    final JetChartState state = _state(tester);
    final FlutterTextMeasurer first = state.measurer!;
    final TextPainter painter = first.textPainter(
      'x',
      ChartTheme.office.titleText,
    );
    expect(painter.text!.style!.fontFamilyFallback, <String>[
      'Noto Sans',
      'Roboto',
    ]);

    // The same list again keeps the measurer; another list replaces it.
    await tester.pumpWidget(
      _app(
        JetChart(
          chart: _chart('column_clustered'),
          fontFamilyFallback: const <String>['Noto Sans', 'Roboto'],
        ),
      ),
    );
    expect(identical(state.measurer, first), isTrue);
    await tester.pumpWidget(
      _app(
        JetChart(
          chart: _chart('column_clustered'),
          fontFamilyFallback: const <String>['Roboto'],
        ),
      ),
    );
    expect(identical(state.measurer, first), isFalse);
    expect(
      state.measurer!
          .textPainter('x', ChartTheme.office.titleText)
          .text!
          .style!
          .fontFamilyFallback,
      <String>['Roboto'],
    );
    expect(tester.hasRunningAnimations, isFalse);
  });
}
