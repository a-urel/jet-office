# jet_charts_core

A chart core in pure Dart. It turns a chart (its series, axes, title and
legend), a theme and a size into drawing primitives: rectangles, paths, arcs,
texts and clips, each with its place, colour and id. It draws nothing itself; a
backend draws the primitives on a Flutter canvas, a PDF page or as SVG. There is
no Flutter and no `dart:io` in it, so it runs on the web, desktop, mobile and
server alike, and it depends on `jet_core` only.

```
dart pub add jet_charts_core
```

```dart
import 'package:jet_charts_core/jet_charts_core.dart';

void main() {
  final Chart chart = Chart(
    kind: ChartKind.column,
    title: const ChartTitle(text: 'Sales by quarter'),
    series: <ChartSeries>[
      ChartSeries(
        name: ChartData<String>(values: <String?>['Sales']),
        categories: ChartData<Object>(
          values: <Object?>['Q1', 'Q2', 'Q3', 'Q4'],
        ),
        values: ChartData<double>(values: <double?>[120, 150, 90, 180]),
      ),
    ],
  );

  // A real backend measures with the fonts it draws with. This measurer gives
  // every character the same width.
  final ChartLayout layout = layoutChart(
    chart,
    theme: ChartTheme.office,
    size: const ChartSize(360, 216),
    measurer: const FixedWidthTextMeasurer(),
  );

  int rectangles = 0, paths = 0, arcs = 0, texts = 0, clips = 0;

  // A backend draws here, in this order, where the example counts.
  void draw(List<ChartPrimitive> primitives) {
    for (final ChartPrimitive primitive in primitives) {
      switch (primitive) {
        case RectPrimitive():
          rectangles++;
        case PathPrimitive():
          paths++;
        case ArcPrimitive():
          arcs++;
        case TextPrimitive():
          texts++;
        case ClipPrimitive():
          clips++;
          draw(primitive.children); // drawn inside primitive.rect only
      }
    }
  }

  draw(layout.primitives);
  print('rectangles: $rectangles');
  print('paths: $paths');
  print('arcs: $arcs');
  print('texts: $texts');
  print('clips: $clips');
}
```

It prints 8 rectangles (the background, the plot, the legend and its key, four
columns), 12 paths (the grid and the axis line), no arcs, 17 texts and 1 clip.

## What it does

- **Kinds:** column, bar, line and area charts, clustered, stacked and percent
  stacked; pie, donut, sparkline and scatter charts; and combinations of
  columns, lines and areas, with a secondary value axis.
- **Axes as Excel for Mac chooses them:** `autoValueScale` gives the minimum,
  the maximum and the major unit, fitted on Excel's own output.
- **No overlaps:** a label that does not fit is wrapped, turned, skipped, cut or
  hidden. `ChartLayout.hidden` lists what was left out, and `findOverlaps` checks
  a layout.
- **Themes:** `ChartTheme.office` follows Excel's default look;
  `ChartTheme.fromColors` makes an app's light or dark theme from its palette,
  font and colours.
- **Number formats and locales** of the labels, by `jet_core`.
- **For a backend on screen:** stable ids, hit testing (`hitTestLayout`),
  tooltips (`chartTooltipAt`) and the chart's data as text for a screen reader
  (`summarizeChart`).

A backend gives its own `TextMeasurer`, so that a text is measured with the font
it is drawn in.

[parity.md](https://github.com/a-urel/jet-office/blob/main/packages/jet_charts_core/docs/parity.md)
compares the layout with Excel: what Excel has confirmed, what is an estimate,
and every deliberate difference.

## Versions

Below 1.0.0 the second number is the one that may break: it goes up when the
same chart, theme, size, measurer and locale give another layout, tooltip or
summary (a fix of a wrong one too), when the public API breaks and when the
lowest Dart SDK goes up. A patch does none of that, so with `^0.1.0` no label
on a printed page moves.

## The family

| Package | Holds | Depends on |
|---|---|---|
| `jet_core` | the number format engine | pure Dart only |
| `jet_charts_core` | model, theme, scales, layout, primitives | `jet_core` |
| `jet_charts_flutter` | the Flutter widget, renderer and text measurer | both, and Flutter |
| `jet_office` | writes and reads the model as a chart in XLSX and DOCX | both, and `archive` |

`jet_charts_flutter` and `jet_office` are in
[the same repository](https://github.com/a-urel/jet-office) and are taken from
it by git;
[migrating.md](https://github.com/a-urel/jet-office/blob/main/packages/jet_charts_flutter/docs/migrating.md)
shows how. `jet_print`, a report engine, will convert the primitives into its
own report pages.

Apache License 2.0, see [LICENSE](LICENSE).
