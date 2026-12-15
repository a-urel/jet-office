# Changelog

## Unreleased

- Category labels are cut only when they are tried: a column chart of 1,000
  long category labels takes about 2,200 measure calls, not 37,000, and a bar
  chart about 8,900, not 31,000. No layout changes.
- `ClipPrimitive`'s documentation says that `layoutChart` never nests clips.
- The documentation no longer calls an estimate what the owner's Excel files
  have confirmed: a negative slice, a pie's colours, start and direction, a
  donut's hole and ring order, pie leader lines, a scatter chart's text x
  values and the secondary axis.
- A scatter chart's data label sits right of its marker, centred on it up and
  down, as Excel draws it (the owner's J5 check E4), not above it, at the new
  `ChartSpacing.scatterLabelGap` (5.5 pt) from the marker's edge. Where the
  right side has no room it goes above, then left, then below, and is hidden
  and listed when none is free. Labels of every other kind are unchanged. The
  gallery and goldens gain `scatter_labels`.
- J5: `AGENTS.md`'s open list is "Open after J5": a bar chart's secondary
  axis and Excel's other scatter styles move to J6 (decision 0029); the
  negative slice and a two-series donut's ring order are confirmed.
- J5: `sliceShares` is public (decision 0029, point 4): the share of the
  whole each slice of a pie or donut takes, the value `minShare` compares, so
  that `jet_office` writes a file whose deleted labels are the slices the
  screen leaves without a label. `ChartDataLabels.minShare` is no longer
  screen only; `docs/parity.md` says so.
- J5: rounded bar ends, on screen only (decision 0029, point 5):
  `ChartTheme.barCornerRadius` (0 by default and in the Office theme; taken
  by `copyWith` and `fromColors`; finite and not negative), `ChartCorners`
  (`topLeft`, `topRight`, `bottomRight`, `bottomLeft`), and
  `RectPrimitive.cornerRadius` and `RectPrimitive.corners`. The layout
  rounds each bar's far end; in a stack only the last segment of positive
  length per side of zero. `RectPrimitive`'s `==` and `hashCode` now
  include `cornerRadius` and `corners`. The gallery and goldens gain
  `column_rounded` and `bar_rounded_stacked`; `docs/parity.md` gains
  "Rounded corners, screen only". The layout fuzz draws `barCornerRadius`
  from a third `Random`, so no J2 or J4 case moved; its fingerprint is new.

- J4: pie, donut, sparkline, scatter and combination charts are laid out
  (`layoutChart`), with `ChartSeries.kind` and `axis`,
  `Chart.secondaryValueAxis` (column, line, area and combination charts), smooth
  lines (`ChartSeries.smooth`) and `ChartSeries.pointColors`.
  `docs/parity.md` says which of their values Excel has confirmed and which
  are estimates.
- J4: `ChartDataLabels.showValue`, `showPercent` and `minShare` (screen only),
  `Chart.holeSizePercent` and `centerText`, `PathPrimitive.fillOpacity`.
- J4: `ChartTheme.areaOpacity`, `areaLine`, `sliceBorderWidth`, `centerText`
  (and `centerTextStyle`), `sparklineWidth`, and `ChartTheme.fromColors`, an
  app's theme from its palette, font and colours.
- J4: element ids and hit testing for slices, leader lines, the centre text
  and scatter markers; tooltips and `ChartSummary` (`shares`, `centerText`,
  `xValues`) for the new kinds.
- J4: the layout fuzz covers the new kinds and fields.
- J4, after the owner's E1 file (`chart_reference_j4.xlsx`): the slice
  outline is 1.5 pt (`ChartTheme.sliceBorderWidth`'s default, was 0.75);
  `ChartTheme.leaderLine` (pie leader lines; `axisLine` when not given, the
  Office theme's `A6A6A6`); `combinationLineMarkers` (off: a combination
  chart's lines have no markers, as Excel's) and `lineMarkersOf`;
  `combinationGapWidthPercent` (150, with no overlap, for a clustered
  combination's columns); `scatterAxisLine` (the Office theme's `BFBFBF`:
  a scatter chart draws both axis lines in it); `sliceLabelContrast` (on by
  default; the Office theme turns it off, so a label inside a slice is
  `404040`, as Excel writes it).
- J4 (for an app's dashboards): `ChartSeries.pointColorKeys`, a `ChartTheme.semantic`
  colour per point, resolved by `ChartTheme.pointColorOf` (a point colour
  wins); `ChartTooltip.series` and `category`.

- C1: `ChartTheme.stackedGapWidthPercent` (150), `barGapWidthPercent` (182),
  `ChartSpacing.barOverlapPercent` (0), `ChartTheme.gapWidthPercentOf` and
  `overlapPercentOf`: Excel's gap width and overlap per bar kind and grouping,
  confirmed by the owner's `chart_reference.xlsx`; the layout uses them, so
  clustered bars and stacked columns and bars are wider than before.
- C1: the Office theme's data labels are `404040` (`tx1` with `lumMod` 0.75
  and `lumOff` 0.25), as Excel writes them.
- J3: the Office theme has the chart border and no value axis line
  (`ChartTheme.border`, `borderWidth`, `valueAxisLine`).
- J3: `ChartElementId`, `ChartElementKind`, `ChartAxisRole` and
  `hitTestLayout`: hit testing of a layout by element id.
- J3: `ChartLayout.categoryBands`.
- J3: `chartTooltipAt`, `chartTooltipFor`, `ChartTooltip`, `ChartTooltipRow`,
  `ChartTooltipStyle` and `ChartTheme.tooltip`.
- J3: `summarizeChart` and `ChartSummary`, the text a screen reader reads.

## 0.1.0-dev.3

- J2: `autoValueScale`, `ValueScale` and `dataExtent`, the value axis as Excel
  for Mac chooses it, fitted on the owner's full axis oracle.
- J2: `layoutChart`, `ChartLayout` and `ChartHiddenLabel`: column, bar, line
  and area charts of every grouping laid out as drawing primitives, with
  titles, legend, data labels, and category labels that turn, skip or cut.
- J2: `findOverlaps`, `ChartOverlap` and `ChartOverlapKind`.
- A layout fuzz test and `tool/fuzz_layout.dart`, golden layouts, an SVG
  gallery (`tool/write_gallery.dart`) and `docs/parity.md`.
- Fixed the dartdoc of `excelMaxIntervals` for a font size of 0 on a vertical
  axis.

## 0.1.0-dev.2

- Set up the package: `jet_core` as the only dependency, architecture
  guards, quality gate.
- J1: the chart model, the theme (with the Office theme), the drawing
  primitives and geometry, and the text measurer, all exported by
  `package:jet_charts_core/jet_charts_core.dart` with explicit `show` lists.
  The first Excel axis oracle is committed; its results await the owner's run.
  Scales and layout follow in J2.
- `ChartData.==` compares `ChartData` of any type argument symmetrically.
