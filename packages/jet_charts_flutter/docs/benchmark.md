# Benchmark

`benchmark/chart_benchmark_test.dart` times `layoutChart` and
`paintChartPrimitives`. The figures are records, not thresholds: nothing fails
when a later run is slower, and they are not a promise. The gate does not run
it.

## Run it

```bash
flutter test benchmark
```

Flutter's browser tests compile only files under `test/`, so for Chrome copy
the file there, run it and delete the copy:

```bash
cp benchmark/chart_benchmark_test.dart test/zz_chart_benchmark_test.dart
flutter test --platform chrome test/zz_chart_benchmark_test.dart
rm test/zz_chart_benchmark_test.dart
```

## Method

Three dashboard charts, each at 360 by 240, 640 by 400 and 1280 by 720: a
clustered column of 3 series by 12 categories, a line of 2 by 30 and a stacked
area of 4 by 12. Two large series at 1280 by 720: a line of 1 series by 10,000
points and a clustered column of 2 series by 3,650 categories. J4 added a
scatter chart of 1 series by 10,000 points at 1280 by 720 (a marker on each
point) and a pie of 60 slices at 360 by 240 and 1280 by 720, with percent data
labels. Every chart has a title and a legend; data labels are off, but for
the pie's. `ChartTheme.office`, default font.

Per case: 5 warm-up runs, then 20 timed runs; the table gives the median and
the worst, in milliseconds.

- **cold**: layout with a new `FlutterTextMeasurer` for each run (empty text
  cache).
- **warm**: layout with one measurer reused (cache filled).
- **paint**: `paintChartPrimitives` into a `ui.PictureRecorder`, then
  `endRecording()` and dispose of the picture. `flutter test` paints without
  a GPU, so this is the cost of recording, not of rasterising.

`prims` is the number of top-level primitives of the layout: the marks are
children of the plot's clip and the markers of the marker clip, so they are not
counted. The 10,000 point line is one polyline and no markers: the Office
theme has `lineMarkers` on, but its category step (about 0.12 pt) is under
`markerSize` plus 2, so the core draws a marker only on a point with no
neighbour, and it has none. The line of 2 by 30 keeps a marker on every point
at every size.

## Figures

Machine: Apple M3 Pro, macOS 27.2, Flutter 3.47.9 (stable, 2026-10-29), Dart
as bundled. Date: 2026-11-09, after the J3 gallery fixes (a marker on every
line point whose step fits it, line markers in a clip of their own); the
machine was under heavy load (load average 10 to 13), and the VM table is the
second of two runs, the first being up to 1.5 times slower throughout. Chrome timers resolve 0.1 ms, so
small figures there are coarse. The two J4 cases were added after that run:
they were timed on 2026-11-10 on the same machine (Flutter 3.47.9), the machine
not under load; their figures are in the same tables, and the rows above them
are the earlier run's, so the two groups are not strictly comparable.

### VM (`flutter test benchmark`)

```
case                      size         prims  cold med  cold max  warm med  warm max paint med paint max
column clustered 3x12     360x240         32     1.45      2.49      0.49      1.05      0.13      0.19
column clustered 3x12     640x400         38     1.70      4.03      0.36      0.87      0.10      0.15
column clustered 3x12     1280x720        38     0.65      1.34      0.19      0.24      0.09      0.35
line 2x30                 360x240         42     1.33      2.11      0.30      1.41      0.19      0.35
line 2x30                 640x400         57     1.25      3.25      0.15      0.36      0.17      0.32
line 2x30                 1280x720        57     1.83      3.08      0.31      0.42      0.12      1.15
area stacked 4x12         360x240         38     0.92      1.26      0.23      0.31      0.05      0.20
area stacked 4x12         640x400         44     0.74      2.86      0.17      0.21      0.05      0.17
area stacked 4x12         1280x720        44     0.50      0.94      0.13      0.50      0.05      0.07
line 1x10000              1280x720       135   293.84    419.78    274.87    342.41      0.41      5.07
column clustered 2x3650   1280x720       135   107.57    167.25    114.18    172.85      2.70      9.96
scatter 1x10000           1280x720        38    16.25     25.42     15.25     26.94     11.81     30.34
pie 60 slices             360x240         87     3.82     10.69      1.80      7.52      0.10      0.18
pie 60 slices             1280x720       247     3.64     13.36      2.43      9.65      0.27      6.83
```

### Chrome (`--platform chrome`)

```
case                      size         prims  cold med  cold max  warm med  warm max paint med paint max
column clustered 3x12     360x240         32     2.45     13.00      0.40      0.50      0.40      0.90
column clustered 3x12     640x400         38     1.60      2.10      0.40      1.10      0.30      0.50
column clustered 3x12     1280x720        38     1.10      1.20      0.20      0.70      0.30      0.60
line 2x30                 360x240         42     2.20      3.40      0.40      0.50      0.80      1.10
line 2x30                 640x400         57     2.00      3.10      0.35      0.50      0.90      1.10
line 2x30                 1280x720        57     5.30      6.70      1.30      1.60      0.80      0.90
area stacked 4x12         360x240         38     2.65      4.50      0.40      0.60      0.20      0.30
area stacked 4x12         640x400         44     1.80      3.00      0.40      0.50      0.30      0.40
area stacked 4x12         1280x720        44     1.20      1.40      0.30      0.30      0.30      0.30
line 1x10000              1280x720       135   532.55    538.90    548.60    565.70      4.00      5.90
column clustered 2x3650   1280x720       135   192.60    204.70    212.90    220.00     21.25     22.10
scatter 1x10000           1280x720        38    25.55     26.80     24.70     26.00     73.20     75.80
pie 60 slices             360x240         87     9.30     10.50      6.20      6.70      0.60      0.80
pie 60 slices             1280x720       247    12.50     12.90      9.80     10.20      1.10      1.20
```

## Reading the figures

- Dashboard charts lay out in about 1 to 5 ms cold and mostly under 1 ms
  warm, and record in under 1 ms (a line of 2 by 30 with its 60 markers
  about 0.2 ms on the VM and 0.9 ms in Chrome): far inside a 16 ms frame.
- The two large series are slow in layout (about 230 to 300 ms for the line
  and 90 to 110 ms for the column on the VM, the higher figures under load;
  about twice that in Chrome). The
  column is cheap to paint (2 ms on the VM, 20 ms in Chrome, as before). The
  text cache does not help them (warm is not faster than cold), so the cost
  is in the core's layout of many points and categories, not in text
  measurement. The widget lays out on a size or data change, not every frame,
  but a chart this large should be decimated by the caller.
- A marker on each of the 10,000 points made the line's paint much slower
  (15.7 ms on the VM, 77 ms in Chrome, against 0.42 and 3.7 ms without
  them), and the markers touched and hid the line. A line now gets markers
  only where its category step is at least `markerSize` plus 2 pt, so this
  line has none and records in 0.41 ms on the VM and 4 ms in Chrome again;
  its `prims` is one fewer, as the marker clip is left out. Excel's
  behaviour on dense lines was not checked (`jet_charts_core/docs/parity.md`).
- Data labels are off: the core's label placement is linear per obstacle and
  takes about 1 s at 3,650 categories by 2 series.
- J4 cases. The 10,000-point scatter chart lays out in about 16 ms on the VM and
  25 ms in Chrome, far cheaper than the line (its markers are children of the
  plot's clip, so `prims` is 38). Its cost is in painting: 10,000 markers record
  in about 12 ms on the VM and 73 ms in Chrome (30 and 76 ms worst), which is
  over a 16 ms frame in Chrome; a chart this large should be decimated by the
  caller. The pie of 60 slices, labels and leader lines included, lays out in
  about 2 to 4 ms on the VM and 6 to 12 ms in Chrome and records in under 1.2
  ms. The scatter and pie rows were run once and the VM's worst figures are
  one-off spikes, not a trend.

## Dashboard (J5)

`benchmark/dashboard_benchmark_test.dart` is a dashboard page: 14 tiles of 320
by 200 in a grid of 4 by 4 (12 in a grid of 4 by 3 until P4 of J5), in an
app's theme (`ChartTheme.fromColors`, fictional colours, `areaOpacity` 0.3
with `areaLine`; default test font): two
donuts with a total in the centre and a 10 % label threshold, a sparkline,
a smooth area and two smooth areas, a clustered column, a stacked bar, a
column with a secondary axis, a scatter chart, a column and line
combination, a pie with percent labels and a line of 365 days with date
categories; P4 of J5 added a clustered column with rounded bar ends
(`barCornerRadius` 6, its own theme) and a pie whose labels under 10 % are
hidden (`minShare`). It answers decision 0029, point 7: whether the charts
under `JetChartDefaults` should share one text measurer. The memory probe
measures the first 12 tiles only, so its figures stay those the decision was
taken on.

### Run it

```bash
flutter test benchmark/dashboard_benchmark_test.dart
bash benchmark/dashboard_memory.sh
```

The first times the tiles; the second measures memory, on the VM only. For
Chrome (time only) copy the file and its probe, run it and delete the copies:

```bash
cp benchmark/dashboard_benchmark_test.dart test/zz_dashboard_benchmark_test.dart
cp -r benchmark/src test/src
flutter test --platform chrome test/zz_dashboard_benchmark_test.dart
rm -r test/zz_dashboard_benchmark_test.dart test/src
```

### Method

- **Time.** Per tile, alone on the page: the first frame (`pumpWidget` of a
  `JetChart` where there was none) and a data change (every value times
  1.25, pumped until its animation has settled, every frame counted); then
  the same for the whole page (12 tiles, 14 since P4). 3 warm-up runs, then 10 timed; the
  median, in milliseconds.
- **Memory.** `dashboard_memory.sh` runs the file's memory probe in a
  `flutter test` process of its own per sample, as a process's resident set
  size does not shrink back once it has grown, so samples in one process
  would measure each other. The probe pumps the empty page (the same grid
  of empty tiles, after one text laid out in the theme's font, so the text
  engine's one-time cost is in the baseline), reads the RSS
  (`ProcessInfo.currentRss`, `benchmark/src/rss_probe.dart`, a copy of the
  root benchmark's probe with a web stub), pumps the page, then the data
  change until settled, and reads the RSS again: the growth is the
  difference. It also reads how many painters every `FlutterTextMeasurer`
  holds (`debugLivePainterCount`, a test hook). Three variants take turns,
  five samples each, and the script prints each one's median:
  - `jetchart`: 12 `JetChart`s, each with its own measurer, as today;
  - `own`: a test-only tile that lays out and paints with
    `ChartLayoutPainter` and no states, interaction or animation, each tile
    with its own measurer;
  - `shared`: the same tile, every tile sharing one measurer.

  `own` against `shared` isolates the measurer: they differ in nothing else.

### Figures

Machine: Apple M3 Pro, macOS 27.2.1, Flutter 3.50.1 (stable), Dart as
bundled. Date: 2026-12-14, the machine under moderate load (load average 5 to
8).

Memory (VM, median of 5 processes each):

```
variant    RSS growth  live painters  samples (bytes)
jetchart     56.6 MiB           1008  59326464 58982400 59195392 59932672 59785216
own          28.0 MiB           1008  30916608 28803072 29343744 29622272 29343744
shared       28.8 MiB            896  31047680 30556160 28819456 30244864 28770304
```

Time, VM (ms, median of 10):

```
tile                first    change
donut, total         6.43    7.32
donut, total         4.29    5.22
sparkline            6.24    8.66
smooth area          5.63    6.50
smooth areas         4.04    4.97
clustered column     2.50    2.94
stacked bar          2.28    2.73
column, 2nd axis     2.31    3.08
scatter              6.00    6.71
combination          2.79    2.86
pie, labels          1.98    2.14
line, 365 days      24.64   10.58
page of 12 tiles: first 40.11, change 26.23
```

Time, Chrome (ms, median of 10; timers resolve 0.1 ms):

```
tile                first    change
donut, total         7.10   10.10
donut, total         5.40    7.10
sparkline            6.70    8.90
smooth area          6.70    8.20
smooth areas         6.40    9.10
clustered column     4.20    6.70
stacked bar          3.80    5.80
column, 2nd axis     5.20    7.00
scatter             12.60   17.20
combination          5.50    7.20
pie, labels          4.10    5.60
line, 365 days      94.70   65.30
page of 12 tiles: first 133.70, change 110.10
```

Time with the J5 tiles (P4): Apple M3 Pro, macOS 27.2.1, Flutter 3.50.1.
Date: 2026-12-15, load average about 7 when timed. The page is now 14 tiles.
The memory probe, re-run the same day on its 12 tiles, gave 55.5, 28.0 and
28.6 MiB with 1008, 1008 and 896 painters: the figures above.

```
VM (ms, median of 10)            Chrome (ms, median of 10)
tile                first change  first change
donut, total         4.54   6.00   5.20   7.90
donut, total         3.40   4.57   3.80   5.90
sparkline            5.15   7.04   5.20   7.50
smooth area          4.72   5.42   5.70   7.30
smooth areas         4.92   6.61   5.00   7.40
clustered column     3.63   4.50   3.30   5.50
stacked bar          3.35   3.96   3.50   5.60
column, 2nd axis     3.05   3.83   4.30   6.00
scatter              7.15   8.48  11.30  15.00
combination          3.30   3.64   4.30   6.00
pie, labels          2.24   2.67   3.50   5.30
line, 365 days      25.70  11.63  93.70  65.80
rounded column       1.88   2.43   2.90   4.80
pie, threshold       1.92   2.27   2.70   4.40
page of 14 tiles: VM first 59.06, change 43.99; Chrome first 135.60, change 114.90
```

A first run that day, under a load average near 100, gave about twice these
VM times; these are from a quieter re-run.

### Reading the figures

- **The J5 tiles are cheap.** The rounded column and the pie with a
  threshold draw their first frame in about 2 ms on the VM and 3 ms in
  Chrome, among the cheapest tiles: a rounded bar is one path instead of a
  rectangle, and the hidden labels are fewer texts to place. The page of 14
  stays near the page of 12 in Chrome (136 against 134 ms).
- **The shared measurer is not built.** Decision 0029, point 7, builds it
  only if it cuts both the RSS growth and the live painters by at least
  20 %. Sharing cut the painters by 11 % (1008 to 896: only the texts that
  two tiles have in common, such as axis numbers and month names, are
  shared) and did not cut the RSS growth (28.8 MiB against 28.0, within the
  samples' spread). So each chart keeps its own measurer, and
  `JetChartDefaults` carries values only.
- A `JetChart` page grows about twice as much as the bare tiles with the
  same painters (56.6 against 28.0 MiB): the cost is in the widget's own
  layers (the data change's animation, the screen reader nodes, the tooltip
  overlay), not in the text cache. That is where a later saving lies, if a
  dashboard needs one.
- Every tile but one lays out and draws its first frame within a 16 ms frame
  on the VM, and all but the scatter chart and the long line in Chrome. The
  line of 365 days costs most (about 25 ms on the VM and 95 ms in Chrome):
  its category labels are measured to choose which to show. The whole page
  takes about 40 ms on the VM and 134 ms in Chrome for its first frame, once.
