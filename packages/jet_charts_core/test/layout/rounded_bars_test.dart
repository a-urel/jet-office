// J5, P1: rounded bar ends, on screen only (decision 0029, point 5).
import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_charts_core/src/layout/chart_ids.dart' as ids;
import 'package:test/test.dart';

import '../support/gallery.dart';
import 'marks_test.dart' show bar, byId, flat, has, lay, series, theme;

const ChartCorners top = ChartCorners(topLeft: true, topRight: true);
const ChartCorners bottom = ChartCorners(bottomLeft: true, bottomRight: true);
const ChartCorners right = ChartCorners(topRight: true, bottomRight: true);
const ChartCorners left = ChartCorners(topLeft: true, bottomLeft: true);
const ChartCorners none = ChartCorners();

final ChartTheme rounded = theme.copyWith(barCornerRadius: 4);

RectPrimitive rectOf(ChartLayout l, int s, int c) =>
    byId<RectPrimitive>(l, ids.seriesBarId(s, c));

/// The radius the ruling gives a rounded bar: at most the theme's, half the
/// thickness and the length.
double clamp(ChartRect r, {required bool horizontal}) {
  final double thickness = horizontal ? r.height : r.width;
  final double length = horizontal ? r.width : r.height;
  final double half = thickness / 2;
  double out = 4;
  if (half < out) out = half;
  if (length < out) out = length;
  return out;
}

void main() {
  test('a clustered column rounds its top end, a negative one its bottom', () {
    final ChartLayout l = lay(<List<double?>>[
      <double?>[5, -3, 8],
      <double?>[2, 4, -6],
    ], withTheme: rounded);
    for (final (int s, int c, ChartCorners corners)
        in <(int, int, ChartCorners)>[
          (0, 0, top),
          (0, 1, bottom),
          (0, 2, top),
          (1, 0, top),
          (1, 1, top),
          (1, 2, bottom),
        ]) {
      final RectPrimitive p = rectOf(l, s, c);
      expect(p.corners, corners, reason: '$s $c');
      expect(p.cornerRadius, 4, reason: '$s $c');
    }
  });

  test('a bar chart rounds its right end, a negative one its left', () {
    final ChartLayout l = lay(
      <List<double?>>[
        <double?>[5, -3],
      ],
      kind: ChartKind.bar,
      withTheme: rounded,
    );
    expect(rectOf(l, 0, 0).corners, right);
    expect(rectOf(l, 0, 1).corners, left);
    expect(rectOf(l, 0, 0).cornerRadius, 4);
  });

  test('a stack rounds its last segment of positive length per side', () {
    final ChartLayout l = lay(
      <List<double?>>[
        <double?>[5, 5, -2, 3],
        <double?>[3, -4, -2, 4],
        <double?>[0, 2, 0, null],
      ],
      grouping: ChartGrouping.stacked,
      withTheme: rounded,
    );
    // Category A: the top segment is 0, so series 1 is the last up.
    expect(rectOf(l, 0, 0).corners, none);
    expect(rectOf(l, 1, 0).corners, top);
    expect(rectOf(l, 2, 0).cornerRadius, 0);
    expect(rectOf(l, 2, 0).corners, none);
    // Category B: series 2 tops the positive side, series 1 is alone below.
    expect(rectOf(l, 0, 1).corners, none);
    expect(rectOf(l, 2, 1).corners, top);
    expect(rectOf(l, 1, 1).corners, bottom);
    // Category C: two negatives, the last is rounded.
    expect(rectOf(l, 0, 2).corners, none);
    expect(rectOf(l, 1, 2).corners, bottom);
    // Category D: a null does not take the end from series 1.
    expect(rectOf(l, 0, 3).corners, none);
    expect(rectOf(l, 1, 3).corners, top);
    expect(has(l, ids.seriesBarId(2, 3)), isFalse);
  });

  test('a stacked bar chart rounds its right and left ends', () {
    final ChartLayout l = lay(
      <List<double?>>[
        <double?>[5, -3],
        <double?>[2, -1],
      ],
      kind: ChartKind.bar,
      grouping: ChartGrouping.stacked,
      withTheme: rounded,
    );
    expect(rectOf(l, 0, 0).corners, none);
    expect(rectOf(l, 1, 0).corners, right);
    expect(rectOf(l, 0, 1).corners, none);
    expect(rectOf(l, 1, 1).corners, left);
  });

  test('a percent stack rounds as a stack does', () {
    final ChartLayout l = lay(
      <List<double?>>[
        <double?>[5, 5],
        <double?>[3, 0],
      ],
      grouping: ChartGrouping.percentStacked,
      withTheme: rounded,
    );
    expect(rectOf(l, 1, 0).corners, top);
    expect(rectOf(l, 0, 0).corners, none);
    expect(rectOf(l, 0, 1).corners, top);
  });

  test('the radius is at most half the thickness and the length', () {
    // A long and a short bar; with many categories a thin one.
    final ChartLayout l = lay(<List<double?>>[
      <double?>[1000, 1, 500],
    ], withTheme: rounded);
    final RectPrimitive short = rectOf(l, 0, 1);
    expect(short.rect.height, lessThan(4));
    expect(short.rect.height, greaterThan(0));
    expect(short.cornerRadius, short.rect.height);
    expect(short.corners, top);
    for (int c = 0; c < 3; c++) {
      final RectPrimitive p = rectOf(l, 0, c);
      expect(p.cornerRadius, clamp(p.rect, horizontal: false));
    }
    final ChartLayout thin = layoutChart(
      Chart(
        kind: ChartKind.column,
        legend: const ChartLegend(visible: false),
        series: <ChartSeries>[
          ChartSeries(
            name: ChartData<String>(values: <String?>['S']),
            categories: ChartData<Object>(
              values: <Object>[for (int c = 0; c < 60; c++) 'c$c'],
            ),
            values: ChartData<double>(
              values: <double>[for (int c = 0; c < 60; c++) 10.0 + c],
            ),
          ),
        ],
      ),
      theme: rounded.copyWith(barCornerRadius: 50),
      size: const ChartSize(400, 300),
      measurer: const FixedWidthTextMeasurer(),
    );
    final RectPrimitive p = rectOf(thin, 0, 0);
    expect(p.rect.width, lessThan(100));
    expect(p.cornerRadius, closeTo(p.rect.width / 2, 1e-9));
  });

  test('the clamp gives 1 pt for a 10 pt thick bar 1 pt long', () {
    // A 400 pt plot of 40 categories at gap 0 makes 10 pt bars; an axis of
    // 0 to the plot's height in points makes a value of 1 one point long.
    final ChartLayout probe = lay(<List<double?>>[
      <double?>[1],
    ], withTheme: rounded);
    final double height = probe.plotArea!.height;
    final ChartLayout l = lay(
      <List<double?>>[
        <double?>[1],
      ],
      valueAxis: ChartAxis(min: 0, max: height),
      withTheme: rounded.copyWith(barCornerRadius: 4),
    );
    final RectPrimitive p = rectOf(l, 0, 0);
    expect(p.rect.height, closeTo(1, 1e-9));
    expect(p.rect.width, greaterThan(2));
    expect(p.cornerRadius, closeTo(1, 1e-9));
  });

  test('a combination chart rounds its columns', () {
    final ChartLayout l = layoutChart(
      Chart(
        kind: ChartKind.combination,
        legend: const ChartLegend(visible: false),
        series: <ChartSeries>[
          series('Col', <double?>[4, -2]).copyWith(kind: ChartKind.column),
          series('Line', <double?>[3, 5]).copyWith(kind: ChartKind.line),
        ],
      ),
      theme: rounded,
      size: const ChartSize(400, 300),
      measurer: const FixedWidthTextMeasurer(),
    );
    expect(rectOf(l, 0, 0).corners, top);
    expect(rectOf(l, 0, 1).corners, bottom);
    expect(rectOf(l, 0, 0).cornerRadius, 4);
  });

  test('a radius of 0 rounds nothing and leaves the layout as it was', () {
    for (final GalleryChart g in galleryCharts()) {
      if ((g.theme ?? ChartTheme.office).barCornerRadius > 0) continue;
      final ChartLayout plain = g.layout(goldenSize);
      for (final ChartPrimitive p in flat(plain.primitives)) {
        if (p is RectPrimitive) {
          expect(p.cornerRadius, 0, reason: '${g.name} ${p.id}');
          expect(p.corners, none, reason: '${g.name} ${p.id}');
        }
      }
    }
    final List<List<double?>> data = <List<double?>>[
      <double?>[5, -3, 8],
      <double?>[2, 4, -6],
    ];
    final ChartLayout off = lay(data, withTheme: theme);
    final ChartLayout on = lay(data, withTheme: rounded);
    // Only the bars' corners differ: same ids, same rectangles.
    final List<ChartPrimitive> a = flat(off.primitives).toList();
    final List<ChartPrimitive> b = flat(on.primitives).toList();
    expect(b.length, a.length);
    for (int i = 0; i < a.length; i++) {
      expect(b[i].id, a[i].id);
      if (a[i] is RectPrimitive) {
        expect((b[i] as RectPrimitive).rect, (a[i] as RectPrimitive).rect);
      } else if (a[i] is! ClipPrimitive) {
        expect(b[i], a[i]);
      }
    }
  });

  test('an inside label keeps clear of the rounded end, with no overlap', () {
    // Tall bars: the label goes inside the end; with a large radius it sits
    // below the rounding.
    final ChartTheme big = rounded.copyWith(barCornerRadius: 12);
    final ChartLayout l = layoutChart(
      Chart(
        kind: ChartKind.column,
        grouping: ChartGrouping.stacked,
        legend: const ChartLegend(visible: false),
        dataLabels: const ChartDataLabels(visible: true),
        series: <ChartSeries>[
          series('A', <double?>[40, 30, 35]),
          series('B', <double?>[40, 30, 35]),
        ],
      ),
      theme: big,
      size: const ChartSize(400, 300),
      measurer: const FixedWidthTextMeasurer(),
    );
    expect(findOverlaps(l.primitives, l.size), isEmpty);
    int checked = 0;
    for (int c = 0; c < 3; c++) {
      final RectPrimitive b = rectOf(l, 1, c);
      expect(b.corners, top);
      final String id = ids.dataLabelId(1, c);
      if (!has(l, id)) continue;
      final TextPrimitive t = byId<TextPrimitive>(l, id);
      expect(t.rect.top, greaterThanOrEqualTo(b.rect.top + b.cornerRadius));
      expect(b.rect.contains(t.rect), isTrue);
      checked++;
    }
    expect(checked, greaterThan(0));
    expect(bar(l, 0, 0).height, greaterThan(0));
  });

  test('every rounded gallery chart lays out without an overlap', () {
    for (final GalleryChart g in galleryCharts()) {
      final ChartLayout l = layoutChart(
        g.chart,
        theme: (g.theme ?? ChartTheme.office).copyWith(barCornerRadius: 6),
        size: goldenSize,
        measurer: const FixedWidthTextMeasurer(),
      );
      expect(findOverlaps(l.primitives, l.size), isEmpty, reason: g.name);
    }
  });
}
