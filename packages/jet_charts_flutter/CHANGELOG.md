# Changelog

## Unreleased

- **Breaking for an app's pubspec:** this package names `jet_core` and
  `jet_charts_core` by version, so an app no longer lists them by git alone:
  by version from pub.dev, or, while a commit needs an unreleased core, by git
  with both overridden (decision 0031; `docs/migrating.md`, "Depending on it").
- A scatter chart's data labels are drawn right of their markers, as Excel
  draws them (the core's layout change). A golden `scatter_labels.png`.
- J5: `JetChart.fontFamilyFallback`, the fonts a chart's text falls back to;
  a font that loads after a chart's first frame lays the chart out again with
  a new text measurer, at once (decision 0029, point 6).
- J5: `JetChartDefaults`, a widget whose theme, locale, strings and font
  fallback the charts under it take unless they set their own (decision
  0029, point 7). It carries values only: each chart keeps its own text
  measurer, as a shared one saved no memory on a page of 12 charts
  (`docs/benchmark.md`, "Dashboard").
- **Breaking:** `JetChart.locale` and `JetChart.strings` are nullable and
  default to `null`, which takes the nearest `JetChartDefaults`' value, and
  `FormatLocale.enUS` and `JetChartStrings.en` without one. Code that passes
  them is unchanged; code that reads them from a `JetChart` gets `null` where
  it got the default.
- J5: `docs/migrating.md`, how an app moves its charts here from another
  Flutter chart library (depending on the packages,
  themes and fonts, a table of ideas, states, accessibility and export, and
  what is not there yet); its code is `test/migrating_doc_test.dart`.
- J5: the gallery's `column_rounded`, `bar_rounded_stacked`,
  `pie_threshold` and `scatter_labels` charts (32 in the Excel gallery), its
  Dashboard page of 14 tiles under `JetChartDefaults`
  (`example/lib/dashboard.dart`), the owner's J5 steps
  (`example/TALIMATLAR_J5.md`), and the dashboard benchmark of 14 tiles.
- J5: `paintChartPrimitives` draws a `RectPrimitive`'s rounded corners as an
  `RRect` (radius at most half the rectangle; none when not above 0 or not
  finite), its fill and its stroke; `lerpChartPrimitives` moves the corner
  radius and takes the target's corners. A golden `column_rounded.png`; the
  measurer fuzz generator copied again with the core's J5 change.
- J4: painting of pies, donuts, sparklines, scatter and combination charts,
  smooth lines and translucent areas; the loading and animation of arcs and
  opacity; the keyboard (arrows, Home, End) and a screen reader node per
  category, slice or scatter point (`JetChartStrings.maxPointNodes`).
- J4: `docs/app-themes.md`, the gallery app's J4 charts and the Excel
  gallery's, and benchmark cases for a 10,000-point scatter chart and a pie of
  60 slices.
- J4, after the owner's E1 file: the goldens of the pies, donuts,
  combination and scatter charts follow the core's new Office values (1.5 pt
  slice outlines, `A6A6A6` leader lines, `404040` slice labels, combination lines without markers
  and columns at gap 150, both scatter axis lines and grid lines); the Excel
  gallery writes Excel's style parts 251, 240 and 322, the combination's gap
  150, the scatter axes' lines and grid lines and the pie's leader lines.
- J4 (for an app's dashboards): `JetChart.tooltipLines` (`JetChartTooltipLines`), the
  app's own lines under a tooltip's rows, in the box and the screen reader
  nodes.

## 0.1.0-dev.1

- J3: the package, in the repository's workspace (decision 0016).
- J3: `FlutterTextMeasurer`, a `TextMeasurer` that measures with a cached
  `TextPainter` and returns that painter for drawing.
- J3: `paintChartPrimitives`, `ChartLayoutPainter` and the widget `JetChart`
  with its state builders and `JetChartStrings` (en, tr, de), screen reader
  semantics, hover and touch tooltips (`JetChartHit`, `onHover`, `onTap`),
  animation of marks on a data change, and reduced motion.
- J3: golden images (macOS), the measurer fuzz, a layout and paint benchmark,
  and the gallery app with the Excel gallery workbook writer.
