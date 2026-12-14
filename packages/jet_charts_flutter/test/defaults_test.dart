// JetChartDefaults: the theme, locale, strings and font fallback a scope
// gives the charts under it, which a chart's own values override (decision
// 0029, point 7). The scope carries values only: the dashboard benchmark
// found no gain in a shared measurer (docs/benchmark.md, "Dashboard").
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_flutter/jet_charts_flutter.dart';
import 'package:jet_charts_flutter/src/jet_chart.dart' show JetChartState;
import 'package:jet_core/jet_core.dart';

import 'support/charts.dart';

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
      s.copyWith(
        values: s.values.copyWith(
          values: <double?>[
            for (final double? v in s.values.values) v == null ? null : v * 2,
          ],
        ),
      ),
  ],
);

final ChartTheme _appTheme = ChartTheme.fromColors(
  palette: <ChartColor>[ChartColor.rgb(0x2563EB), ChartColor.rgb(0x10B981)],
  fontFamily: 'Inter',
  text: ChartColor.rgb(0x1F2937),
  background: ChartColor.rgb(0xFFFFFF),
);

final ChartTheme _darkTheme = ChartTheme.fromColors(
  palette: <ChartColor>[ChartColor.rgb(0x60A5FA), ChartColor.rgb(0x34D399)],
  fontFamily: 'Inter',
  text: ChartColor.rgb(0xE5E7EB),
  background: ChartColor.rgb(0x111827),
);

Widget _app(Widget child) => MediaQuery(
  data: const MediaQueryData(),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

Widget _tile(Widget chart) => SizedBox(width: 400, height: 240, child: chart);

List<JetChartState> _states(WidgetTester tester) => tester
    .stateList<JetChartState>(find.byType(JetChart))
    .toList(growable: false);

void main() {
  testWidgets(
    'a chart takes the scope\'s theme, locale, strings and fallback',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _app(
          JetChartDefaults(
            theme: _appTheme,
            locale: FormatLocale.trTR,
            strings: JetChartStrings.tr,
            fontFamilyFallback: const <String>['Noto Sans'],
            child: _tile(JetChart(chart: _chart('column_clustered'))),
          ),
        ),
      );
      final JetChartState state = _states(tester).single;
      expect(state.theme, _appTheme);
      expect(state.locale, FormatLocale.trTR);
      expect(state.strings, JetChartStrings.tr);
      expect(
        state.measurer!
            .textPainter('x', _appTheme.titleText)
            .text!
            .style!
            .fontFamilyFallback,
        <String>['Noto Sans'],
      );
      // The description is Turkish: the scope's strings and locale reach it.
      final String description = JetChartStrings.tr
          .sentences(
            summarizeChart(
              _chart('column_clustered'),
              locale: FormatLocale.trTR,
            ),
          )
          .join(' ');
      expect(find.bySemanticsLabel(description), findsOneWidget);
    },
  );

  testWidgets('without a scope a chart keeps today\'s defaults', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(_tile(JetChart(chart: _chart('column_clustered')))),
    );
    final JetChartState state = _states(tester).single;
    expect(state.theme, ChartTheme.office);
    expect(state.locale, FormatLocale.enUS);
    expect(state.strings, JetChartStrings.en);
    expect(
      state.measurer!
          .textPainter('x', ChartTheme.office.titleText)
          .text!
          .style!
          .fontFamilyFallback,
      isNull,
    );
  });

  testWidgets('a chart\'s own values win, enUS and en included', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        JetChartDefaults(
          theme: _appTheme,
          locale: FormatLocale.trTR,
          strings: JetChartStrings.tr,
          fontFamilyFallback: const <String>['Noto Sans'],
          child: _tile(
            JetChart(
              chart: _chart('column_clustered'),
              theme: ChartTheme.office,
              locale: FormatLocale.enUS,
              strings: JetChartStrings.en,
              fontFamilyFallback: const <String>['Roboto'],
            ),
          ),
        ),
      ),
    );
    final JetChartState state = _states(tester).single;
    expect(state.theme, ChartTheme.office);
    expect(state.locale, FormatLocale.enUS);
    expect(state.strings, JetChartStrings.en);
    expect(
      state.measurer!
          .textPainter('x', ChartTheme.office.titleText)
          .text!
          .style!
          .fontFamilyFallback,
      <String>['Roboto'],
    );
  });

  testWidgets('an inner scope\'s unset values take the outer scope\'s', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        JetChartDefaults(
          theme: _appTheme,
          locale: FormatLocale.trTR,
          strings: JetChartStrings.tr,
          child: JetChartDefaults(
            theme: _darkTheme,
            child: _tile(JetChart(chart: _chart('column_clustered'))),
          ),
        ),
      ),
    );
    final JetChartState state = _states(tester).single;
    expect(state.theme, _darkTheme);
    expect(state.locale, FormatLocale.trTR);
    expect(state.strings, JetChartStrings.tr);
  });

  testWidgets('a scope theme change snaps the charts under it', (
    WidgetTester tester,
  ) async {
    final Chart a = _chart('column_clustered');
    final Chart b = _chart('line_gap');
    Widget page(ChartTheme theme, Chart first, Chart second) => _app(
      JetChartDefaults(
        theme: theme,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _tile(JetChart(chart: first)),
            _tile(JetChart(chart: second)),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page(_appTheme, a, b));
    // A data change starts an animation in both charts.
    await tester.pumpWidget(page(_appTheme, _changed(a), _changed(b)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(page(_darkTheme, _changed(a), _changed(b)));
    expect(tester.hasRunningAnimations, isFalse);
    for (final JetChartState state in _states(tester)) {
      expect(state.theme, _darkTheme);
      expect(state.currentLayout, isNotNull);
    }
  });

  testWidgets('a scope change rebuilds only what depends on it', (
    WidgetTester tester,
  ) async {
    Widget page(FormatLocale locale) => _app(
      JetChartDefaults(
        locale: locale,
        child: _tile(JetChart(chart: _chart('column_clustered'))),
      ),
    );
    await tester.pumpWidget(page(FormatLocale.enUS));
    final JetChartState state = _states(tester).single;
    final int count = state.layoutCount;
    await tester.pumpWidget(page(FormatLocale.enUS));
    expect(state.layoutCount, count);
    await tester.pumpWidget(page(FormatLocale.trTR));
    expect(state.layoutCount, count + 1);
    expect(state.locale, FormatLocale.trTR);
  });
}
