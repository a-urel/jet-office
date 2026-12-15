# Changelog

## 0.1.0

First release.

- The chart model: `Chart`, `ChartSeries`, `ChartData`, `ChartAxis`, titles,
  legend and data labels, for column, bar, line, area, pie, donut, sparkline,
  scatter and combination charts, with a secondary value axis.
- `layoutChart`, which lays a chart out as drawing primitives (`RectPrimitive`,
  `PathPrimitive`, `ArcPrimitive`, `TextPrimitive`, `ClipPrimitive`) in which no
  text overlaps another, and `findOverlaps`, which checks that.
- `autoValueScale`, the value axis as Excel for Mac chooses it.
- `ChartTheme`, with Excel's default look (`ChartTheme.office`) and an app's own
  theme (`ChartTheme.fromColors`), rounded bar ends and translucent areas.
- `ChartElementId`, `hitTestLayout`, `chartTooltipAt`, `chartTooltipFor` and
  `summarizeChart`, for a backend on screen.
- `TextMeasurer`, which a backend implements, and `FixedWidthTextMeasurer` for
  tests.

Not there yet: a bar chart's secondary axis, scatter charts with lines, a
time-scale date axis, gradient fills, and Excel's other kinds (bubble, radar,
stock, surface, 3D, trendlines and error bars). Where the layout differs from
Excel, and which values are estimates, is in
[parity.md](https://github.com/a-urel/jet-office/blob/main/packages/jet_charts_core/docs/parity.md).
