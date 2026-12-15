# Moving an app's charts to jet_charts

How an app that draws its charts with another Flutter chart library moves
them onto `jet_charts_flutter`, and what it finds different. The page is for
the app's own developers; it names no app.

The code on this page is mirrored by two tests, so a change to the API that
breaks it fails a test, and so does a change to a block that is not copied
into its test:

- `test/migrating_doc_test.dart` (this package) holds every block marked
  `flutter` or `model` and lays the charts out without an overlap;
- the repository root's `test/docs/migrating_export_doc_test.dart` holds every
  block marked `model` or `export` and writes the files, as this package must
  not depend on `jet_office`.

## What you get

- **One model for screen and file.** A `Chart` (`jet_charts_core`) is drawn
  by `JetChart` and written by `jet_office` as Excel's and Word's own chart,
  bound to cells, so an exported dashboard opens as a chart a user can edit,
  not a picture.
- **Excel's look by default.** `ChartTheme.office` follows Excel for Mac,
  checked by the repository's owner against Excel's own files; an app's theme
  (`ChartTheme.fromColors`) is its own look.
- **No overlaps.** The layout never lets two texts, or a text and a mark,
  overlap: a label that does not fit is wrapped, turned, cut or hidden, and
  `findOverlaps` proves it in the tests.
- **States, accessibility and locales built in**: loading, empty and error
  looks, the keyboard, a screen reader node per point, tooltips, and English,
  Turkish and German texts with Excel's number formats.

## Depending on it

`jet_core` and `jet_charts_core` come from pub.dev by version.
`jet_charts_flutter` and `jet_office` are not published, so they come by git,
both at the same full 40-character commit sha (decision 0031, point 3):

```yaml
dependencies:
  jet_charts_flutter:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_charts_flutter
      ref: <the full 40-character sha of a release>
  jet_office: # only if the app exports files
    git:
      url: https://github.com/a-urel/jet-office.git
      path: .
      ref: <the same sha>
  jet_charts_core: ^0.1.0
  jet_core: ^0.1.0
```

List `jet_charts_core` and `jet_core` even when the app only imports
`jet_charts_flutter`: the app builds `Chart`s and `FormatLocale`s, so it
imports them. The commit of each release is in the repository's
`docs/publishing.md`. A tag `jet-YYYY-MM-DD` names it for people; it
is not the `ref:`, because a tag can move and a sha cannot. To move to a newer
release, change every `ref:` and both versions at once.

### Between two releases

A commit may need a core that is not on pub.dev yet. This is so until `0.1.0`
of both is there, and again whenever a core has changed since its last release.
Then all four come by git at one sha, and the two cores are overridden to the
same sha:

```yaml
dependencies:
  jet_charts_flutter:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_charts_flutter
      ref: <the full 40-character sha>
  jet_charts_core:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_charts_core
      ref: <the same sha>
  jet_core:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_core
      ref: <the same sha>
  jet_office: # only if the app exports files
    git:
      url: https://github.com/a-urel/jet-office.git
      path: .
      ref: <the same sha>

dependency_overrides:
  jet_charts_core:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_charts_core
      ref: <the same sha>
  jet_core:
    git:
      url: https://github.com/a-urel/jet-office.git
      path: packages/jet_core
      ref: <the same sha>
```

Take the overrides out when the app moves to a release. Two messages of
`pub get` say that the app has the wrong form for its sha:

- "... is forbidden" or "... is required": a core is still listed by git,
  without an override. List it by version.
- "... doesn't match any versions" or "could not find package": the commit
  needs a core that is not released. Add the overrides.

At the repository root `tool/consume_check.sh <sha>` proves in a throwaway app
that the second form works at a sha, and `tool/consume_check.sh --published
<sha>` the first, for the newest release.

## Themes

Build one theme per brightness with `ChartTheme.fromColors` from the app's
palette, font and colours; `docs/app-themes.md` says what each value does.
Put the theme, the locale and the texts once above the charts with
`JetChartDefaults`; a chart's own value wins over the scope's, and an inner
scope over an outer one.

<!-- mirrored: model -->
```dart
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
```

<!-- mirrored: flutter -->
```dart
JetChartDefaults(
  theme: appTheme,
  locale: FormatLocale.trTR,
  strings: JetChartStrings.tr,
  fontFamilyFallback: const <String>['Noto Sans'],
  child: dashboard,
)
```

**Fonts at run time.** A chart measures and draws its texts in the theme's
`fontFamily`. When the system's fonts change (a font the app loads with a
`FontLoader` after the first frame, or one the user installs), every
`JetChart` lays out again with a new text measurer, so a chart drawn in a
fallback font before its font arrived is drawn again in it.
`fontFamilyFallback` (on `JetChart` or `JetChartDefaults`) is the list of
families Flutter tries for a character the font lacks; the chart measures
with the same list, so a label in a fallback font still fits.

## The ideas, mapped

The left column is what another chart library usually calls it.

| Idea | In jet_charts |
|---|---|
| A curved line | `ChartSeries.smooth` (a Catmull-Rom curve through the points; an area's top too, on screen only) |
| A filled area under a line | `ChartKind.area` (a series or a whole chart), `ChartTheme.areaOpacity` for a translucent fill, `areaLine` for a line along its top |
| The gap between pie slices | `ChartTheme.sliceBorderWidth`, the slice outline in the background colour |
| The radius of a donut's centre | `Chart.holeSizePercent` (10 to 90), and `Chart.centerText` in the hole (screen only: export the chart without it) |
| Hiding small slices' labels | `ChartDataLabels.minShare` (a share from 0 to 1); a file written by `jet_office` deletes the same labels |
| Turning a line's dots off | `ChartTheme.lineMarkers` |
| Rounded bars | `ChartTheme.barCornerRadius` (screen only: a file's bars are square) |
| A bar's width | `ChartTheme.gapWidthPercent`, the gap between clusters as a percentage of a bar, as Excel has it |
| A callback that formats a label | A format code, as Excel's (`ChartSeries.formatCode`, `ChartAxis.formatCode`, `ChartDataLabels.formatCode`), shown in the chart's `FormatLocale`; the same code goes into the file |
| A touch callback | `JetChart.onTap` and `onHover`, which report a `JetChartHit` (its element and tooltip); `tooltipLines` adds the app's lines to a tooltip |
| A second y axis | `ChartSeries.axis: ChartAxisBinding.secondary`, in a column, line, area or combination chart, with `Chart.secondaryValueAxis` for its range and title |

Most of them in one place:

<!-- mirrored: model -->
```dart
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
```

<!-- mirrored: flutter -->
```dart
JetChart(
  chart: revenue,
  theme: dashboardTheme,
  onTap: (JetChartHit hit) => openMonth(hit.tooltip?.category),
  onHover: (JetChartHit? hit) => highlighted.value = hit?.id,
  tooltipLines: (ChartTooltip tooltip) => <String>['Hedef: 2,0 Mn'],
)
```

A tap on the chart is left to its parent (a dashboard tile that opens a
page) unless `onTap` is set.

## States, accessibility and export

- **States.** `loading: true` shows the loading look, `error:` the error
  look, and a chart with no values the empty look; `loadingBuilder`,
  `errorBuilder` and `emptyBuilder` replace them with the app's own.
  `JetChartStrings` holds their texts.
- **Accessibility.** The chart takes the keyboard's focus and walks its
  points with the arrows, Home and End; a screen reader reads a summary and
  a node per point; `semanticsLabel` names the chart. Nothing to wire.
- **Animation.** A change of data moves the marks over `animationDuration`;
  reduced motion turns it off. A test under
  `MediaQuery(disableAnimations: true)` can `pumpAndSettle`.
- **Export.** `jet_office` writes the same `Chart` into a workbook, bound to
  cells it writes, or into a Word document with its embedded workbook. Give
  it the theme the screen uses: an app's theme is written with fixed colours.
  A donut's centre text is screen only and the writer refuses it, so build
  the chart without it and add it for the screen with `copyWith`, as
  `channelsWithTotal` above does.

<!-- mirrored: export -->
```dart
final XlsxWorkbook book = XlsxWorkbook();
final XlsxSheet data = book.addSheet('Veri');
final XlsxSheet board = book.addSheet('Pano');
board.addChart(
  XlsxChart(
    data.writeChartData(channels, 0, 0),
    const XlsxTwoCellAnchor(XlsxAnchorPoint(0, 0), XlsxAnchorPoint(15, 8)),
    name: 'Kanallar',
    theme: appTheme,
    language: 'tr-TR',
  ),
);
final Uint8List workbook = book.save().bytes;

final DocxDocument document = DocxDocument();
document.body.addParagraph().addChart(
  DocxChart(channels, theme: appTheme, language: 'tr-TR'),
);
final Uint8List word = document.save().bytes;
```

## Deliberate differences

Where the screen differs from Excel on purpose, and why, is in
`packages/jet_charts_core/docs/parity.md`, "Deliberate differences": among
them a line marks every point only when the points are far enough apart,
category labels are turned or cut rather than overlapped, labels that would
collide are hidden, a donut's centre text and translucent areas are an app's
look, and rounded bar ends are screen only.

## Not there yet

Each has a way round until it comes; each gets its own decision record when
a screen needs it.

- **Gradient fills.** Use a solid colour per series, or point colours
  (`ChartSeries.pointColors`, `pointColorKeys`) to tell bars apart.
- **Zooming and scrolling a chart** (decision 0023). Show a window of the
  data (the last 30 days, say) and let the app's own controls move it; every
  chart fits its size.
- **A time axis.** Dates are categories, evenly spaced, formatted by the axis'
  format code (`d mmm`). For uneven dates on a true scale, use a scatter
  chart, whose x values may be dates.
- **The other Excel kinds** (decision 0017: 3D, bubble, stock, radar,
  surface, trend lines, error bars and the `cx:` kinds such as waterfall and
  funnel). Use the nearest kind there is: a stacked column for a waterfall's
  steps, a bar chart sorted by value for a funnel.
- **Lines in a scatter chart** (J6). A scatter chart draws markers only. For
  points joined in x order, use a line chart over the sorted x values as
  categories.
- **A bar chart's secondary axis** (J6). Use a column chart, a line or a
  combination chart, which have one; or two bar charts side by side.
