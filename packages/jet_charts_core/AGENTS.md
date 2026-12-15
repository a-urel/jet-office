# Working in jet_charts_core

`jet_charts_core` is the pure-Dart core of the jet_ chart family: the chart
model, the theme, axis scales, layout and drawing primitives. It draws nothing,
reads and writes no file format, and has no Flutter. Backends draw what it
lays out; `jet_office` writes and reads the model as a chart in XLSX and DOCX.
The record of the design is the repository root's
`docs/decisions/0014-chart-phase-and-drawingml-layer.md`.

Milestones J1, J2, J3 and J4 are done; J4's Excel checks (E1, the owner's
`chart_reference_j4.xlsx`, and E2, the J4 gallery side by side) are recorded
and followed (`docs/excel-checks.md`, "J4 values"; E3, the secondary axis
and a numeric scatter, is recorded there too, from the root's C2 owner
check), and the owner's full axis oracle run is
recorded (`docs/axis-scaling.md`, "Findings"). The package exports the model,
the theme, the drawing primitives and the text measurer (J1), the value scale
(`autoValueScale`), the layout (`layoutChart`) and the overlap check
(`findOverlaps`) (J2). J3 added element ids and `hitTestLayout`,
`ChartLayout.categoryBands`, the tooltip (`chartTooltipAt`, `chartTooltipFor`,
`ChartTooltipStyle`), `summarizeChart`, and the Office border and no value axis
line; the renderer is `jet_charts_flutter`. J4 added pies, donuts, sparklines,
scatter and combination charts, per-series kind, the secondary value axis,
smooth lines, point colours and point colour keys (`pointColorKeys`, through
`ChartTheme.pointColorOf`), translucent areas with an edge line, pie data
labels with `minShare`, `ChartTheme.fromColors`, `ChartTooltip`'s `series` and
`category`, and `ChartSummary`'s shares, centre text and x values;
`docs/parity.md` lists their deliberate differences.

Milestone J5 (decision 0029) is built; its Excel check E4 is recorded
(2026-12-15, `docs/excel-checks.md`, "J5 values"; the owner's steps are
`packages/jet_charts_flutter/example/TALIMATLAR_J5.md`).
J5 added rounded bar ends on screen only (`ChartTheme.barCornerRadius`,
`ChartCorners`, `RectPrimitive.cornerRadius` and `corners`) and made
`sliceShares` public, so `jet_office` writes a pie's `minShare` as deleted
labels and reads it back as the smallest labelled share.

## The packages

This repository is a pub workspace (decision 0013). The chart family:

| Package | Holds | Depends on |
|---|---|---|
| `jet_core` | number format engine, locale, what else two families share | pure Dart only |
| `jet_charts_core` | model, theme, scales, layout, primitives | `jet_core` |
| `jet_charts_flutter` | `CustomPainter` renderer, widget, text measurer, interaction | core, Flutter |
| `jet_office` (repository root) | `c:chartSpace` read and write, host adapters for XLSX, DOCX | `jet_core`, `jet_charts_core` (from C1, decision 0014) |
| `jet_print` | converts the primitives into its report frame, with the report's own text measurer | core |

`jet_office` depends on this package from C1: its DrawingML layer writes and
reads `c:chartSpace` for a `Chart` (`docs/drawingml-charts.md` at the root).
C1 is done; C2, the XLSX host, is done (its owner's Excel check is recorded,
the root's `docs/excel-checks.md`, "C2"); C3 adds the DOCX host. `lumMod` and
`lumOff` on scheme colours are in `ChartColor` (done in C1).

`jet_charts_core` must not depend on `jet_office`, or the two form a cycle.
What both need goes in `jet_core`. `jet_charts_flutter` is
`packages/jet_charts_flutter` (decision 0016), with its own `AGENTS.md`.

## The quality gate

Run from this package's folder, `packages/jet_charts_core`, except the first
two, which the repository's gate also runs from its root. A clean checkout
must pass all four:

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart test -p chrome
```

The Chrome leg runs every test that is not marked `@TestOn('vm')` in a
browser, which proves the library is web-safe at run time and not only by its
imports. It needs a local Chrome.

Never report work as done without running these and reading the output.

## The Excel oracle

Excel's automatic axis is read from Excel for Mac, not LibreOffice, and only the
owner's run counts as a result. The results are committed under
`test/fixtures/owner/axis/`; the README there describes them, `TALIMATLAR.md`
is the owner's steps, and `docs/axis-scaling.md` holds the question and the
findings.

- `test/axis_oracle_test.dart` (in the gate, VM only) checks each region's CSV
  against the case list; a region without a manifest entry prints `unverified`
  and passes. Never edit a committed CSV or `manifest.json` there without the
  owner.
- `tool/write_axis_oracle.dart <dir>` writes the workbook from `cases.json`, with
  a small writer in `tool/src/axis_oracle.dart`, using `archive` (a dev
  dependency): this package may not depend on `jet_office`. The Open XML SDK must
  report no error on it (`dotnet run --project tool/ooxml_validate -- <dir>` from
  the repository root).
- `tool/axis_oracle/run_excel.applescript <workbook> <csv>` reads the axes from
  Excel.
- `tool/analyze_axis_oracle.dart [folder]` prints what differs across height and
  font, and the answer.
- The full oracle (J2, case list version 2) lives in `test/fixtures/owner/axis_full/`
  with its own README and `TALIMATLAR.md`: `write_axis_oracle.dart --full`, the
  script's third argument `full`, and `analyze_axis_oracle.dart --full`. Its
  code is the part `tool/src/axis_oracle_full.dart`. The script's `full`
  argument runs it; Excel may refuse to open the workbook through its
  dictionary, and the script then falls back to `open -a 'Microsoft Excel'`. `test/axis_oracle_test.dart`
  checks it as it checks the first; the first oracle's files stay as committed.

`docs/excel-checks.md` lists the Office theme values Excel's default charts
confirmed and those still unconfirmed; `docs/parity.md` compares layout with
Excel and lists every deliberate difference.

## The scale

`autoValueScale` (`lib/src/scale/value_scale.dart`) is Excel's rule for the
value axis: the minimum and maximum from the data extent (`dataExtent`), the
major unit from the axis length, through `excelMaxIntervals` (rounded down,
kept between 1 and 10). The rule was fitted on, and is tested against, the
owner's oracle runs in `test/fixtures/owner/` (`axis_oracle_test.dart`); a
change to it must keep every verified region passing. `docs/axis-scaling.md`
states the rule and the findings.

## The layout

`layoutChart` (`lib/src/layout/`) turns a chart, a theme, a size and a
`TextMeasurer` into a `ChartLayout`: `primitives` in paint order and `hidden`,
the labels it left out (`ChartHiddenLabel`). Column, bar, line and area charts
of every grouping are laid out; the frame comes first (`frame.dart`), the axes
and category labels (`axis_layout.dart`), marks, data labels, legend. Pie and
donut charts are laid out on the polar frame (`polar.dart`, clock angles from
twelve o'clock, meant for later polar kinds too) by `pie_layout.dart`, their
labels by `pie_labels.dart` (inside the slice, else outside a pie with a
leader line, else hidden; `ChartDataLabels.minShare` leaves small slices
unlabelled) and a donut's centre text in the hole.

- Collision rules: category labels wrap at spaces (level, at most three
  lines), turn (0, -45, -90 degrees), skip every `N`th or are cut with an
  ellipsis; a legend that does not fit shrinks to fewer entries or moves;
  data labels give way to text, the legend, bars, markers and lines other
  than their own bar (not to area fills), and each other (a column or bar
  label outside its bar's end may leave the plot, one inside a bar must fit
  in it and reads against the bar: the lighter or darker of the label colour
  and the background, `insideLabelStyle`), and those that cannot be placed go to
  `hidden` (`degradation.dart` orders what goes first). A line marks every
  point only when its category step is at least `markerSize` plus 2 pt, else
  only its lone points (`lineMarkersFit`; Excel marks them all, `parity.md`).
  `findOverlaps` must find nothing in any layout.
- Ids: every primitive has an id (`chart_ids.dart`), stable across layouts of
  the same chart, for hit testing and tests. The scheme is documented in
  `ChartLayout.primitives`; `ChartElementId` parses it and `hitTestLayout`
  finds the element at a point (a closed path is hit on its outline and
  stroke as well as its fill).
- `findOverlaps` (`overlap.dart`) reports texts that overlap each other, the
  legend, the chart's edge or a bar, marker or line other than a data
  label's own bar (`ChartOverlapKind.textMark`; area fills do not count), as
  `ChartOverlap`s of a `ChartOverlapKind`. It is the fuzz test's check and
  may be used by backends.
- Goldens: `test/layout/golden_test.dart` compares the layout of each chart in
  `test/support/gallery.dart` with `test/goldens/*.txt`. After an intended
  change, rewrite them and review the diff:
  `UPDATE_GOLDENS=1 dart test test/layout/golden_test.dart`.
- Gallery: `dart run tool/write_gallery.dart build/gallery` writes
  `gallery.html`, every gallery chart as inline SVG, to look at in a browser.
- `docs/parity.md` compares the layout with Excel and lists every deliberate
  difference; change it with the layout.

## Fuzzing

`test/layout/fuzz_test.dart` lays out seeded random charts
(`test/layout/support/chart_fuzz.dart`: every kind, 0 to 12 series, 0 to 60
text, number or date categories, `NaN`, infinite and huge values, long titles
and line breaks in text, fixed bounds with a fixed major unit down to `5e-324`
or one to ignore, format codes on axes, series and data labels, tiny to large
sizes) and requires of each that `layoutChart` throws nothing,
every number is finite, `findOverlaps` finds nothing and every primitive lies
inside the size (marks inside a clip are checked for finiteness only). The J4
fields come from a second `Random`, so they never move the cases above: pie,
donut, sparkline, scatter and combination charts, series `kind`s of every
`ChartKind` and random `axis` bindings with and without `secondaryValueAxis`,
`smooth`, `pointColors` (null entries, shorter and longer than the data),
`holeSizePercent` 10 to 90, `centerText` (empty, long, with line breaks),
`showValue`, `showPercent` and `minShare`, and themes with `areaOpacity`,
`areaLine`, `sliceBorderWidth` and `sparklineWidth` from 0 to 1e4, and
`ChartTheme.fromColors` in light and dark. The gate
runs seeds 1 to 4 with 100 cases each, the same cases on the VM and in Chrome
(a fingerprint test proves it), and a test counts that those cases draw each
J4 kind, a secondary series, a donut's centre text and a `fromColors` theme;
longer runs by hand:

```bash
dart run tool/fuzz_layout.dart --seeds 1-200 --cases 1000
```

It prints each failure as `seed <s> case <i>: <problem>` and the chart, and
exits 1 on any, 2 on unusable arguments. A failure is a layout defect: pin it
as a unit test in the owning `test/layout/*_test.dart` with the input minimized
by hand, then fix it.

## The version promise

Within a minor below 1.0.0 no published layout moves (the repository root's
decision 0031, point 4). `test/layout/release_pin_test.dart` (VM) ties the
goldens to the minor: `test/goldens_release.txt` holds `<major>.<minor>
<digest>` of `test/goldens/*.txt`, and after any golden changes it fails, gives
the new digest and says when the minor must go up. Before a release,
`tool/release_compare.sh <last release>` at the root runs that release's own
charts (`tool/dump_output.dart`: fuzz cases, goldens and crowded category
labels) with its `lib/` and with HEAD's, and fails when a layout or the public
API changed and the minor did not; its header lists what it cannot see, and it
prints a note to read for public names that only tests with a `src/` import use.

## Hard rules

- **Pure Dart, web-safe.** Nothing under `lib/` imports `dart:io`, `dart:ui`,
  `dart:html` or any Flutter library. Enforced by
  `test/architecture/platform_imports_test.dart`.
- **One runtime dependency, `jet_core`.** `pubspec.yaml`'s `dependencies:` is
  exactly `jet_core` and nothing under `lib/` imports a `package:` other than
  `package:jet_charts_core/` and `package:jet_core/`. Enforced by
  `test/architecture/dependencies_test.dart`. `archive`, `xml`, `test` and
  `lints` are dev dependencies for tests and tools only.
- **The public API is exactly what `lib/jet_charts_core.dart` exports.**
  Everything under `lib/src/` is private.
- **No import of `jet_office`.** Format codes are strings; this package knows
  no file format.
- **Tests come first.** Write the failing test, watch it fail, then implement.
- **Decisions live in the repository root's `docs/decisions/`.** An accepted
  record is never edited; write a new one that supersedes it.
- **Excel is the oracle** for axis ranges and number formats, as for the rest
  of the repository. Never edit the owner's oracle results, and never invent
  an oracle value.
- Follow the surrounding code: explicit types, dartdoc on every public member,
  plain sentences.

## Open after J5

- J4's Excel check: the owner's E1 file and E2 gallery check are recorded
  (`docs/excel-checks.md`, "J4 values"), and what they showed is fixed: the
  1.5 pt slice outline, `ChartTheme.leaderLine`, a combination's lines
  without markers (`combinationLineMarkers`) and its columns' gap 150 with no
  overlap (`combinationGapWidthPercent`), a scatter chart's axis lines
  (`scatterAxisLine`) and its grid lines on both axes (the model's
  `categoryAxis.gridLines`; the galleries set it), and the gallery workbook's
  style parts, and pie labels in `404040` on every slice in the Office theme
  (`sliceLabelContrast` off; on by default for an app's themes,
  `docs/parity.md`). The negative slice and a two-series donut's ring order
  are confirmed (`docs/excel-checks.md`), the secondary axis and a numeric
  scatter's axes by E3, the smooth curve's look and the order of an area, a
  column and a line group by E4. The sparkline's line stays at 0.75 pt, the
  owner's ruling, though Excel draws it thicker.
- J6: Excel's other scatter styles (lines with or without markers, smooth)
  and a bar chart's secondary axis (decision 0029).
- Not done: gradient fills. Every other Excel chart kind
  (3D, `cx:` kinds, bubble, stock, radar, surface, trendlines, error bars) is
  covered eventually (decision 0017): J4 kept the model's enums open, the
  polar layout in its own module, and the axis roles and ids extensible by
  name.
- C2 writes pie, donut, scatter, combination and secondary-axis charts in
  DrawingML (the root's `docs/drawingml-charts.md`); the owner's C2 check
  and E3 settled them.
- Zooming and scrolling a chart on screen (decision 0023): covered in the
  end, nothing planned; every chart fits its size until then.
- Excel's time-scale date axis (owner decision O2; dates are categories, a
  scatter chart's dates are serials on a value axis).
- The en-US and de-DE oracle regions are unverified; so are fonts other than
  8, 10 and 18, and plot margins.
- The owner's J3 gallery check against Excel for Mac (decision O3) is done
  and recorded (`docs/excel-checks.md`, "Milestone checks"); its differences
  are fixed, but `column_negative` (kept, `docs/parity.md`; since the J4
  check the files write its labels `low`, so Excel matches). Still
  unconfirmed: what Excel's colour cycle does past its nine variations
  (series 55 on); the spacing constants in `docs/excel-checks.md`. Series 7
  and later follow Excel's colour cycle, `colors1.xml` of
  `chart_defaults.xlsx` (`ChartTheme.seriesColor`); series 7 and 8 checked by
  the owner against a new chart made in Excel (2026-11-09). The gap and
  overlap per bar kind are verified by the owner's `chart_reference.xlsx`.
- Whether a sandboxed macOS app sees Aptos Narrow (Flutter side).
- The tooltip box's spacing constants are not in `ChartTooltipStyle`, and
  `chartTooltipAt` resolves the chart again on each call (a caller that has
  hit tested passes `hits`, so the layout is not hit tested twice).
- Category labels: level labels wrap onto at most three lines before they
  turn (the owner's J3 gallery check, `column_long_labels`); where Excel breaks
  a line, how many lines it allows and when it turns instead are unknown.
- Layout cost on large series: a 10,000-point line about 250 ms on the VM and
  520 ms in Chrome, 3,650 categories of two series about 100 and 190 ms
  (`packages/jet_charts_flutter/docs/benchmark.md`). Data-label placement
  checks each place only against the texts, labels and marks filed in the
  cells of a 32 pt grid its box covers (`BoxGrid`), and within a mark only
  against the shapes whose boxes can reach it (a line's segments, sorted by
  box and found by binary search); a 10,000-point line with data labels lays
  out in about 255 ms on the VM. `data_labels_test.dart` counts those checks
  rather than timing them (`layoutCheckCounter` in `overlap.dart`, a test
  hook): about 420 per label on a dense 10,000-point line, where scanning
  every segment makes about 16,500, and about 3 per label on a large scatter
  chart of 10,000 placed labels, where scanning every marker or every placed
  label makes 5,000 to 10,000; it fails above 2,000 and 20 per label.
  Category labels are cut only when a try reads them, and a try stops at the
  first two neighbours too close together (`_Planner.cut` and `attempt` in
  `axis_layout.dart`): 1,000 labels "Category number i of the list" at 400 by
  250 points take 2,214 measure calls in a column, line or area chart (37,003
  when every label was cut at every angle) and 8,913 in a bar chart (31,017).
  `category_labels_test.dart` counts them.
- Known deferred defects: the value-position functions disagree beyond 2x the
  span (`valuePosition` clamps to [0, 1], marks to [-1, 2]); the stacked line
  or area extent with mixed signs is wider than needed; a side legend is
  dropped whole for one long name; near-equal huge values (relative spread
  about 1e-14) can put the data top above the axis; the "data labels first"
  degradation is nominal.
- Deferred J4 minors: `ChartDataLabels.toString` omits the new flags; a
  pie's 3 % label can be hidden behind a 4 % slice's leader line (no
  overlap; Excel shows both); percent
  stacked combination lines are drawn from raw values (Excel unchecked);
  `fromColors` takes the Office tooltip padding; a scatter `DateTime` becomes
  its serial through `jet_core`'s General text, as it exports no serial
  function; a line series' point colour with markers off draws and writes a
  lone circle marker (Excel unchecked); labels shown with `showValue: false`
  read back hidden (the chart reads untyped); the layout fuzz does not draw
  `pointColorKeys` (adding it to the J4 `Random` would move every J4 case).
- Minor: `public_api_test` asserts the exact formatted export text.
- Known difference F05 (fixed minimum = fixed maximum) in `docs/parity.md`.
- Unchecked in Excel: the gap Excel leaves between an area chart's last
  category label and its chart area's edge; this package keeps the padding
  there (`docs/parity.md`, "Areas"), and the owner's look settles it.
- Seen in the owner's C2 check (2026-11-13, the root's
  `docs/excel-checks.md`, "C2"), kept for later as minor: a pie or donut is
  about 25% larger than Excel's in the same chart area; the legend keys are
  larger than Excel's; Excel draws every data label of a donut of two
  series, overlapping, where the layout hides the ones that collide; Excel
  writes a pie's values smaller (about 9 pt) and nearer the outer edge (its
  best fit), where the layout writes them larger at the slice's middle.

## Reference

Consumers: an app's dashboards first, then `jet_print` and `jet_office`.
`jet_charts_core` knows none of them.
