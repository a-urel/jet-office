# Benchmark

The benchmark writes one sheet of 100,000 data rows and a header row, 12 mixed
columns (text, integers, doubles, `XlsxDecimal`, `DateTime`, `XlsxDate`,
booleans, formulas, empty cells and a styled cell), with column widths and
money and date formats. The workload is `benchmark/src/workload.dart`.
Two benchmarks use it: `benchmark/xlsx_benchmark_test.dart` times the two
writers, and `benchmark/xlsx_read_benchmark_test.dart` times `XlsxReader`
reading the file the workload makes ("Read figures" below). A third,
`benchmark/xlsx_read_worst_case_test.dart`, reads the largest sheet the
reader's default limits let through ("Worst case" below). A fourth,
`benchmark/xlsx_format_benchmark_test.dart`, times `NumberFormatter.formatCell`
on every cell of the read workload ("Format figures" below). A fifth,
`benchmark/xlsx_model_benchmark_test.dart`, opens that file with
`XlsxWorkbook`, loads the sheet, reads every row, sets one cell and saves,
and measures the store of a formula-dense sheet ("Model figures" below). A
sixth, `benchmark/docx_benchmark_test.dart`, builds a table of 12 columns of
text, 2,500 and 10,000 rows, with `addTable` and `addRow`, saves it, opens it
and reads every cell
("DOCX table figures" below). A seventh,
`benchmark/docx_model_benchmark_test.dart`, scales the owner's `long.docx` to
about 40,000 paragraphs, opens it, changes one paragraph and saves ("DOCX
document figures" below). An eighth, `benchmark/xlsx_model_generate_benchmark_test.dart`,
generates the write workload with `XlsxWorkbook()` at 100,000 and 1,000,000
rows beside the two writers, and times links, rules and structural edits
("Model generation figures" below). A ninth,
`benchmark/docx_template_benchmark_test.dart`, fills T3's invoice template
with a 1,000-line invoice and fills it 10,000 times, one document per record
("DOCX template figures" below).

The figures below are records, not thresholds (spec section 5): nothing fails
when a later run is slower, and they are not a promise.

## Run it

```bash
dart test benchmark
dart test -p chrome benchmark
```

One of them alone:

```bash
dart test benchmark/xlsx_benchmark_test.dart
dart test -p chrome benchmark/xlsx_benchmark_test.dart
dart test benchmark/xlsx_read_benchmark_test.dart
dart test -p chrome benchmark/xlsx_read_benchmark_test.dart
dart test benchmark/xlsx_read_worst_case_test.dart
dart test -p chrome benchmark/xlsx_read_worst_case_test.dart
dart test benchmark/xlsx_format_benchmark_test.dart
dart test -p chrome benchmark/xlsx_format_benchmark_test.dart
dart test benchmark/xlsx_model_benchmark_test.dart
dart test -p chrome benchmark/xlsx_model_benchmark_test.dart
dart test benchmark/docx_benchmark_test.dart
dart test -p chrome benchmark/docx_benchmark_test.dart
dart test benchmark/docx_model_benchmark_test.dart
dart test -p chrome benchmark/docx_model_benchmark_test.dart
dart test benchmark/xlsx_model_generate_benchmark_test.dart
dart test -p chrome benchmark/xlsx_model_generate_benchmark_test.dart
dart test benchmark/docx_template_benchmark_test.dart
dart test -p chrome benchmark/docx_template_benchmark_test.dart
```

The quality gate does not run it. `dart_test.yaml` starts Chrome with
`--enable-precise-memory-info`, which makes `performance.memory` exact.

`dart test benchmark` runs several suites at once, so their times compete
for the processor and their memory shares one process: on 2026-11-14 the
writers came out 20 to 36% slower that way and the read's memory/N 8.94
instead of about 2. Figures to record come from `dart test -j 1 benchmark`
(one suite at a time) or from each file alone. Even with `-j 1` the suites
share one VM process, whose peak RSS never falls, so a "peak RSS" line
holds the peaks of the suites before it; the sampled "above baseline"
figures do not.

## Method

The write benchmark:

- Two cases: `XlsxWriter` (the file stays in memory) and `XlsxStreamWriter`
  (to a sink that counts bytes and keeps none).
- Each case runs one warm-up run, then three timed runs (`Stopwatch`, from the
  first sheet call to the end of `close()`). The median of the three is given.
- Memory is the maximum of samples taken every 10,000 rows and at `close()`.
  - VM: `ProcessInfo.maxRss`, the peak resident set of the whole process. It
    never falls, so it also holds everything the earlier runs used. The
    streaming case runs first so its figure is not lifted by the in-memory
    case.
  - Chrome: `performance.memory.usedJSHeapSize`, the used JavaScript heap at
    each sample. It falls when the collector runs, so it is a sampled peak.
- The in-memory file of the last run is checked with `checkXlsx` (no
  violations), so the measured file is a valid one.

## First figures

- Date: 2026-10-27.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM (38,654,705,664 bytes).
- OS: macOS 27.0.1 (26A434).
- Dart SDK 3.13.5 (stable); the VM runs the JIT, Chrome runs dart2js output
  (`dart test -p chrome` compiles with dart2js).
- Chrome 156.0.8078.48.

| Platform | Writer | Median (ms) | File (bytes) | Peak memory (bytes) |
|---|---|---|---|---|
| VM | `XlsxWriter` | 1449 | 6,958,087 | 363,462,656 (RSS) |
| VM | `XlsxStreamWriter` | 1445 | 6,958,087 | 350,224,384 (RSS) |
| Chrome | `XlsxWriter` | 3092 | 6,981,844 | 236,559,675 (heap) |
| Chrome | `XlsxStreamWriter` | 3119 | 6,981,844 | 199,444,733 (heap) |

Peak memory is the largest figure of the four runs of a case, warm-up
included for the VM (see above). The figures were taken again on 2026-10-27
after the change that spells doubles the same on both platforms; the VM file
shrank from 6,958,908 to 6,958,087 bytes because whole doubles lost their
`.0`, and the Chrome file is unchanged. Every run:

```text
vm | XlsxStreamWriter | warm-up | 1547 ms | 6958087 bytes | peak RSS 320061440 bytes
vm | XlsxStreamWriter | run 1 | 1451 ms | 6958087 bytes | peak RSS 324354048 bytes
vm | XlsxStreamWriter | run 2 | 1445 ms | 6958087 bytes | peak RSS 324354048 bytes
vm | XlsxStreamWriter | run 3 | 1442 ms | 6958087 bytes | peak RSS 350224384 bytes
vm | XlsxWriter | warm-up | 1446 ms | 6958087 bytes | peak RSS 350224384 bytes
vm | XlsxWriter | run 1 | 1448 ms | 6958087 bytes | peak RSS 356270080 bytes
vm | XlsxWriter | run 2 | 1469 ms | 6958087 bytes | peak RSS 363298816 bytes
vm | XlsxWriter | run 3 | 1449 ms | 6958087 bytes | peak RSS 363462656 bytes
chrome | XlsxStreamWriter | warm-up | 3526 ms | 6981844 bytes | peak JS heap 131429007 bytes
chrome | XlsxStreamWriter | run 1 | 3524 ms | 6981844 bytes | peak JS heap 199444733 bytes
chrome | XlsxStreamWriter | run 2 | 3119 ms | 6981844 bytes | peak JS heap 113830386 bytes
chrome | XlsxStreamWriter | run 3 | 3095 ms | 6981844 bytes | peak JS heap 113465453 bytes
chrome | XlsxWriter | warm-up | 3099 ms | 6981844 bytes | peak JS heap 187600763 bytes
chrome | XlsxWriter | run 1 | 3093 ms | 6981844 bytes | peak JS heap 219208270 bytes
chrome | XlsxWriter | run 2 | 3092 ms | 6981844 bytes | peak JS heap 236559675 bytes
chrome | XlsxWriter | run 3 | 3083 ms | 6981844 bytes | peak JS heap 236140222 bytes
```

## Reading the figures

- The streaming writer holds the open sheet in memory until the sheet is
  finished, and this workload is one sheet, so streaming saves little here.
  It saves memory across sheets: a finished sheet goes to the sink at once.
- The VM and Chrome files still differ in size, by 23,757 bytes, but the
  XML inside them does not. The first run of this benchmark also exposed a
  real difference: the VM wrote an integer-valued `double` as `<v>5.0</v>` and
  the web as `<v>5</v>`, because `5.0 is int` is true in dart2js. The
  writer now has one spelling (`formatXmlDouble`; test
  `test/xlsx/cell_encoder_double_test.dart` on both platforms). Unzipping the
  VM and Chrome files of a 3,000-row run of this workload after the fix gives
  byte-identical parts. What remains is the deflate stream: `package:archive`
  compresses with the native zlib on the VM and with its own pure-Dart
  deflate in the browser, and the two give different (equally valid) bytes
  for the same input. Equal uncompressed parts, unequal ZIP bytes: decision
  [`0006`](decisions/0006-zip-bytes-may-differ-by-platform.md) accepts
  this, and `test/xlsx/cross_platform_parts_test.dart` proves the
  parts equal.
- The memory figures of the two platforms measure different things (process
  RSS against the used JS heap) and must not be compared with each other.
- The memory figures are lower bounds: the Chrome heap peak inside
  `close()` is not sampled, so a higher peak may have happened between two
  samples.

## Read figures

The read benchmark (`benchmark/xlsx_read_benchmark_test.dart`) reads the
file the workload above makes: one sheet, 100,000 data rows and a header,
1,166,679 cells (12 per row, but for the `Note` column, which is empty in
every third row and so not written).

### Method

- The file is written with `XlsxWriter` once, before anything is timed, and
  each platform reads its own bytes (decision
  [`0006`](decisions/0006-zip-bytes-may-differ-by-platform.md)): the ZIP
  bytes differ by platform, the parts do not. On the VM a child `dart`
  process writes it (`benchmark/src/workload_file.dart`), so the reader's
  process has never run the writer; a last test writes the workload in the
  process and asserts the bytes equal the child's. In Chrome the file is
  written in the page. Before the memory runs the benchmark reads only the
  ZIP directory (with `package:archive`, for the deflated entry and its
  size N); nothing inflates the sheet in the process until the warm-up.
- `XlsxReader reads 100000 rows`: one warm-up run, then three timed runs. A
  run opens a fresh `XlsxReader` and takes every row of the sheet and every
  cell's `value`; it is timed from the constructor to the last row. Each run
  asserts the cell count (1,166,679, computed from the workload's shape),
  the row count and the number of non-null values (the formulas have no
  cached value and read as `null`). The median of the three is given.
- Memory is sampled after the first row (the sheet part has just been
  inflated and decoded), every 10,000 rows and after the last; a baseline is
  taken just before `XlsxReader(bytes)`. The figure is the largest sampled
  peak above its baseline over the four runs. Samples are lower bounds: a
  peak between two samples is missed.
  - VM: `ProcessInfo.currentRss`. The VM also prints `ProcessInfo.maxRss`
    after each run. The benchmark reports whether `maxRss` rose during the
    warm-up; if it did, `maxRss` after it is the warm-up's own peak RSS, not
    sampled, and "`maxRss` above the warm-up's baseline" bounds the read's
    peak from above (it counts anything else the process allocated then).
  - Chrome: `performance.memory.usedJSHeapSize`, as for the writers.
- `phases`, the median of three each, after the memory runs: opening the
  reader; `ZipReader.read` of the sheet part alone, the package's pure-Dart
  `Inflate.stream`; `dart:io`'s `ZLibCodec(raw: true)` on the same deflated
  entry (VM only; its output is checked equal to `ZipReader.read`'s; the
  browser's `DecompressionStream` is asynchronous and cannot serve a
  synchronous reader, so Chrome records `n/a`); a first full rows pass on a
  fresh reader; a second rows pass on the same reader, with the shared
  strings already read; and `mergesAt(0)` on a reader whose rows were read,
  which is the second inflate and parse merges need. The phase figures
  import the private `ZipReader` (`lib/src/zip/archive_adapter.dart`), so
  the benchmark breaks on an internal rename.
- The `memory/N` line is the largest sampled peak above baseline divided by
  N, the sheet XML's uncompressed bytes: the figure spec §4.4 budgets at
  about 2 to 3. The VM adds a `memory/N (peak RSS)` line from `maxRss`.

### Figures

- Date: 2026-10-29.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM (38,654,705,664 bytes).
- OS: macOS 27.2 (26B123).
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 156.0.8078.48.

| Platform | Median (ms) | File (bytes) | Sheet XML N (bytes) | Sampled peak above baseline (bytes) | memory/N |
|---|---|---|---|---|---|
| VM | 2677 | 6,958,087 | 43,580,479 | 63,913,984 (RSS, warm-up) | 1.47 |
| Chrome | 3349 | 6,981,844 | 43,580,479 | 107,275,426 (heap, warm-up) | 2.46 |

Both memory figures come from the warm-up, the largest of the four runs.
On the VM, `maxRss` rose during the warm-up to 105,234,432 bytes above the
warm-up's baseline: 2.41 N.

| Phase (median of 3) | VM (ms) | Chrome (ms) |
|---|---|---|
| Open (`XlsxReader(bytes)`) | 0.4 | 0.4 |
| `ZipReader.read` of the sheet part (pure-Dart inflate) | 241.3 | 685.7 |
| Platform inflate of the same entry | 38.7 | n/a |
| First rows pass | 2683.8 | 3338.1 |
| Second rows pass (shared strings cached) | 2633.1 | 3291.0 |
| `mergesAt(0)` after the rows | 656.9 | 1618.4 |

The writers, run the same day on the same machine for comparison (the
"First figures" above are from 2026-10-27):

| Platform | Writer | Median (ms) | File (bytes) | Peak memory (bytes) |
|---|---|---|---|---|
| VM | `XlsxWriter` | 1466 | 6,958,087 | 363,020,288 (RSS) |
| VM | `XlsxStreamWriter` | 1465 | 6,958,087 | 352,288,768 (RSS) |
| Chrome | `XlsxWriter` | 3143 | 6,981,844 | 239,230,157 (heap) |
| Chrome | `XlsxStreamWriter` | 3150 | 6,981,844 | 200,257,501 (heap) |

Every read line:

```text
vm | input | 6958087 bytes | xl/worksheets/sheet1.xml 6688565 bytes deflated, 43580479 bytes XML
vm | XlsxReader | warm-up | 2800 ms | 6958087 bytes | RSS peak 257753088 bytes | baseline 193839104 bytes | above 63913984 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 299073536 bytes
vm | XlsxReader | run 1 | 2703 ms | 6958087 bytes | RSS peak 303955968 bytes | baseline 257720320 bytes | above 46235648 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 303955968 bytes
vm | XlsxReader | run 2 | 2677 ms | 6958087 bytes | RSS peak 303955968 bytes | baseline 260374528 bytes | above 43581440 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 303955968 bytes
vm | XlsxReader | run 3 | 2676 ms | 6958087 bytes | RSS peak 304480256 bytes | baseline 260358144 bytes | above 44122112 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 304480256 bytes
vm | XlsxReader | median 2677 ms
vm | phase | open | 0.4 ms
vm | phase | ZipReader.read (pure-Dart inflate) | 241.3 ms | N 43580479 bytes
vm | phase | platform inflate | 38.7 ms
vm | phase | first rows pass | 2683.8 ms
vm | phase | second rows pass (shared strings cached) | 2633.1 ms
vm | phase | mergesAt(0) after rows | 656.9 ms
vm | memory/N | 1.47 | largest sampled peak above baseline 63913984 bytes | N 43580479 bytes
vm | memory/N (peak RSS) | 2.41 | peak RSS after the warm-up above its baseline 105234432 bytes | reached in the warm-up: yes (before: 193822720 bytes)
vm | input | equals an in-process XlsxWriter write
chrome | input | 6981844 bytes | xl/worksheets/sheet1.xml 6712845 bytes deflated, 43580479 bytes XML
chrome | XlsxReader | warm-up | 3380 ms | 6981844 bytes | peak JS heap peak 258163162 bytes | baseline 150887736 bytes | above 107275426 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 1 | 3345 ms | 6981844 bytes | peak JS heap peak 145826335 bytes | baseline 252820599 bytes | above -106994264 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 2 | 3356 ms | 6981844 bytes | peak JS heap peak 146353927 bytes | baseline 145832595 bytes | above 521332 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 3 | 3349 ms | 6981844 bytes | peak JS heap peak 169740246 bytes | baseline 146362203 bytes | above 23378043 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | median 3349 ms
chrome | phase | open | 0.4 ms
chrome | phase | ZipReader.read (pure-Dart inflate) | 685.7 ms | N 43580479 bytes
chrome | phase | platform inflate | n/a
chrome | phase | first rows pass | 3338.1 ms
chrome | phase | second rows pass (shared strings cached) | 3291.0 ms
chrome | phase | mergesAt(0) after rows | 1618.4 ms
chrome | memory/N | 2.46 | largest sampled peak above baseline 107275426 bytes | N 43580479 bytes
```

Every write line of the same day:

```text
vm | XlsxStreamWriter | warm-up | 1562 ms | 6958087 bytes | peak RSS 322191360 bytes
vm | XlsxStreamWriter | run 1 | 1484 ms | 6958087 bytes | peak RSS 352288768 bytes
vm | XlsxStreamWriter | run 2 | 1465 ms | 6958087 bytes | peak RSS 352288768 bytes
vm | XlsxStreamWriter | run 3 | 1456 ms | 6958087 bytes | peak RSS 352288768 bytes
vm | XlsxStreamWriter | median 1465 ms
vm | XlsxWriter | warm-up | 1460 ms | 6958087 bytes | peak RSS 353189888 bytes
vm | XlsxWriter | run 1 | 1483 ms | 6958087 bytes | peak RSS 353189888 bytes
vm | XlsxWriter | run 2 | 1457 ms | 6958087 bytes | peak RSS 363020288 bytes
vm | XlsxWriter | run 3 | 1466 ms | 6958087 bytes | peak RSS 363020288 bytes
vm | XlsxWriter | median 1466 ms
chrome | XlsxStreamWriter | warm-up | 3571 ms | 6981844 bytes | peak JS heap 131521343 bytes
chrome | XlsxStreamWriter | run 1 | 3527 ms | 6981844 bytes | peak JS heap 200257501 bytes
chrome | XlsxStreamWriter | run 2 | 3150 ms | 6981844 bytes | peak JS heap 113316013 bytes
chrome | XlsxStreamWriter | run 3 | 3150 ms | 6981844 bytes | peak JS heap 181415930 bytes
chrome | XlsxStreamWriter | median 3150 ms
chrome | XlsxWriter | warm-up | 3131 ms | 6981844 bytes | peak JS heap 194212511 bytes
chrome | XlsxWriter | run 1 | 3139 ms | 6981844 bytes | peak JS heap 222396771 bytes
chrome | XlsxWriter | run 2 | 3143 ms | 6981844 bytes | peak JS heap 239230157 bytes
chrome | XlsxWriter | run 3 | 3146 ms | 6981844 bytes | peak JS heap 235826566 bytes
chrome | XlsxWriter | median 3143 ms
```

### Reading the figures

- **Reading is slower than writing on the VM, and about as fast in
  Chrome.** The read median is 2677 ms against the writers' 1466 ms on the
  VM (1.8 times), and 3349 ms against 3143 ms in Chrome (1.07 times). The
  spec's "reading should not be slower than writing the same file" (§4.4)
  does not hold on the VM. The benchmark records this and fails on nothing.
- **Inflate is a small share; the pure-Dart inflate costs about 200 ms on
  the VM.** `ZipReader.read` takes 241 ms against `dart:io`'s 39 ms on the
  same entry, 6.2 times slower, but that is 9 % of a 2677 ms read. The R1
  ruling (bounded pure-Dart `Inflate.stream` on every platform, for bomb
  safety) therefore costs about 0.2 s per 43 MB of sheet XML on the VM. In
  Chrome the inflate is 686 ms, 20 % of a read, with no platform figure to
  compare (`DecompressionStream` is asynchronous). `package:archive` itself
  already uses the native zlib on the VM, in `ZipFile.decompress` (through
  `ZLibDecoder`); the reader does not use that path, because it inflates
  the whole entry before any bound applies.
- **Parsing is the cost.** The first rows pass less the inflate is 2443 ms
  on the VM (91 % of the pass) and 2652 ms in Chrome (79 %): UTF-8
  decoding, the pull parser and the cell decoder together; the benchmark
  does not split them. The shared strings cost little here: the second
  pass, with them cached, is only 51 ms (VM) and 47 ms (Chrome) faster. So
  the parse share decides the deferred `_NsScope` allocation (R1 Task 2,
  plan ruling 10): parsing dominates, and a lazy namespace scope per start
  element is the first candidate for a later speed-up. Nothing changes in
  R4.
- **Merges cost a second inflate and parse.** `mergesAt(0)` after the rows
  takes 657 ms on the VM (24 % of a rows pass) and 1618 ms in Chrome
  (48.5 %), for a sheet with no merges: the second inflation and scan of
  the part that plan ruling 2 of R2 accepted. A consumer that needs merges
  pays this once per sheet.
- **Memory is within the budget.** The VM's unsampled peak, `maxRss` above
  the warm-up's baseline, is at most 2.41 N, inside the spec's "about two
  to three times": while the part is decoded the reader holds its inflated
  bytes (N) and the decoded string at once, and the VM keeps an ASCII
  string at one byte per character (about N, not the 2N of UTF-16). The
  sampled figure, 1.47 N, misses that moment. Chrome's sampled peak is
  2.46 N in the warm-up; the later runs read lower, because the collector
  ran at other points (one run's peak was below its baseline). Both sampled
  figures are lower bounds.
- **Why the VM's input comes from a child process.** A first version wrote
  the file in the benchmark's own process, as plan ruling 1 said. Its
  `currentRss` baseline was then about 280 MB, the writer's freed heap that
  the VM keeps mapped; the reader reused that heap, its RSS barely rose, and
  `memory/N` came out as 0.05 (one run's peak was below its baseline). A
  second version still inflated the sheet once in the process before the
  warm-up, to learn N, and the warm-up reused that freed heap in turn
  (`maxRss` showed 1.11 N). The child process writes the same bytes (the
  last test asserts it), and N now comes from the ZIP directory.

## Worst case

`benchmark/xlsx_read_worst_case_test.dart` reads the largest single sheet
the default `XlsxReadLimits` accept: one part of about 250 MiB of XML, under
`maxEntryBytes` (256 MiB), whose deflated entry stays under
`maxCompressionRatio` (1,000). It is a bound for one sheet, not for a
workbook ("What it means for an upload" below). It runs in its own file, so
that a browser tab running out of memory cannot hide the other read figures
(plan ruling 5 of R4); a crash would be a recorded figure, not a failure.

### Method

- The sheet (`benchmark/src/worst_case.dart`) is 1,372,481 rows of twelve
  `<c><v>1</v></c>` cells without `r`, as many as fit in 250 MiB with the
  worksheet's own elements: N = 262,143,983 bytes. The package around it is
  the minimal one the reader tests build
  (`test/xlsx/read/support/workbook_builder.dart`), deflated by
  `package:archive` at its default level (1, best speed).
- The plan said to vary every k-th row if the ratio reached 1,000. It does
  not: the ratio is 127.8 (VM, `dart:io` zlib) and 133.5 (Chrome, the
  pure-Dart deflate), so no row is varied and k is `n/a`. Even at level 9 a
  32 MiB sample of the same rows deflates only 257.7 to 1 (both deflates).
  That figure comes from a one-off calibration script, not committed: the
  sample (33,554,498 bytes) zipped with `package:archive`'s
  `ZipEncoder(level: 9)`, on the VM and in the pure-Dart deflate.
  Deflate's best case is about 1,032 to 1, a 258-byte match per two bits;
  these rows repeat every 191 bytes, a distance whose code carries six extra
  bits, which caps the ratio near 258. So for row-shaped XML
  `maxEntryBytes`, not the ratio, bounds the read.
- On the VM a child `dart` process builds the package
  (`benchmark/src/write_worst_case.dart`, through `worstCaseFile()` in
  `benchmark/src/workload_file.dart`), so the reader's process never held
  the XML. In Chrome the package is built in the page and the sheet's XML is
  dropped before the baseline; it is garbage the collector had not yet
  freed, so **Chrome's baseline includes that garbage** (about 1.3 GB), and
  its "above baseline" figure is only an estimate: a collection during the
  read could hide part of the reader's own heap.
- One run: a baseline, `XlsxReader(bytes)` with the default limits, every
  row and every cell's `value`; memory is sampled after the first row (the
  part has just been inflated and decoded), every 100,000 rows and after
  the last. The VM also reads `maxRss` before and after. The run asserts
  1,048,576 rows, 12 cells each, every one `XlsxDecimal('1')`, and the one
  warning below with its count.
- Rows past 1,048,576 follow the existing rule: the row is not yielded and
  each of its cells adds to one aggregated `cellOutsideSheet` warning.

### Figures

Same machine, SDK and Chrome as "Read figures", 2026-10-29. Two runs per
platform. The table gives the second VM run, from the committed code: the
first failed its value assertion before a fix in the test (its figures did
not depend on the fix and are within 0.4 % of the second's). For Chrome it
gives the first run.

| Platform | File (bytes) | Ratio | Read (ms) | Peak above baseline (bytes) | Per N | Absolute peak (bytes) |
|---|---|---|---|---|---|---|
| VM | 2,052,039 | 127.8 | 18,460 | 531,300,352 (RSS) | 2.03 | 713,736,192 (RSS) |
| Chrome | 1,965,092 | 133.5 | 19,269 | 994,413,675 (heap) | 3.79 | 2,328,197,079 (heap) |

Both platforms passed: 1,048,576 rows, 12,582,912 cells, one warning,
`cellOutsideSheet` with a count of 3,886,860 (the 323,905 rows past the
last, twelve cells each). On the VM the unsampled `maxRss` rose during the
read to 532,873,216 bytes above the baseline, also 2.03 N; the sampled peak
is about 1.6 MB below it and was already reached after the first row: the
inflated bytes and the decoded string held at once.

Every line:

```text
vm | input | built in 2130 ms | 2052039 bytes | xl/worksheets/sheet1.xml 2050864 bytes deflated, 262143983 bytes XML | ratio 127.8 | k n/a (no row varied) | rows 1372481
vm | XlsxReader | 18476 ms | 2052039 bytes | RSS peak 716029952 bytes | baseline 183484416 bytes | above 532545536 bytes (2.03 N) | after the first row above 532545536 bytes (2.03 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
vm | peak RSS | before 183484416 bytes | after 716029952 bytes | above the baseline 532545536 bytes (2.03 N) | rose during the read: yes
vm | input | built in 2199 ms | 2052039 bytes | xl/worksheets/sheet1.xml 2050864 bytes deflated, 262143983 bytes XML | ratio 127.8 | k n/a (no row varied) | rows 1372481
vm | XlsxReader | 18460 ms | 2052039 bytes | RSS peak 713736192 bytes | baseline 182435840 bytes | above 531300352 bytes (2.03 N) | after the first row above 531300352 bytes (2.03 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
vm | peak RSS | before 182435840 bytes | after 715309056 bytes | above the baseline 532873216 bytes (2.03 N) | rose during the read: yes
chrome | input | built in 2529 ms | 1965092 bytes | xl/worksheets/sheet1.xml 1963917 bytes deflated, 262143983 bytes XML | ratio 133.5 | k n/a (no row varied) | rows 1372481
chrome | XlsxReader | 19269 ms | 1965092 bytes | peak JS heap peak 2328197079 bytes | baseline 1333783404 bytes | above 994413675 bytes (3.79 N) | after the first row above 987389113 bytes (3.77 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
chrome | input | built in 2530 ms | 1965092 bytes | xl/worksheets/sheet1.xml 1963917 bytes deflated, 262143983 bytes XML | ratio 133.5 | k n/a (no row varied) | rows 1372481
chrome | XlsxReader | 19582 ms | 1965092 bytes | peak JS heap peak 2331909207 bytes | baseline 1334044348 bytes | above 997864859 bytes (3.81 N) | after the first row above 986942313 bytes (3.76 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
```

### What it means for an upload

- **A 2 MB upload can hold a browser tab for about 20 seconds and add about
  1 GB to its heap, for one sheet.** The default limits let a file of under
  2 MB expand to 250 MiB of XML in its largest single sheet; reading it
  took 19.3 s in Chrome, synchronously, on the thread that called the
  reader, and lifted the used JS heap by about 1 GB (3.8 N) to 2.3 GB in
  all (with the page's garbage). The tab did not crash on this machine; a
  device with less memory, or a tab already holding more, may. On the VM
  the same read took 18.5 s and 531 MB above its baseline (2.03 N).
- **A workbook can cost more than its largest sheet.** Under the default
  limits the shared strings part may also inflate to 256 MiB, and the
  reader holds its strings (a `List<String>`) while a sheet is read, so a
  sheet read can hold both at once. And a workbook of four sheets of about
  250 MiB each passes every limit, `maxTotalBytes` (1 GiB) included:
  reading every sheet then costs up to `maxTotalBytes` of XML, each sheet
  about as much as the one measured. Neither case was measured; the figures
  above are for one sheet without shared strings.
- **The size on the wire says little.** A file of 2 MB passes every limit;
  the bounds that hold are `maxEntryBytes` on each inflated part and
  `maxTotalBytes` on all of them. A consumer
  that accepts uploads in a browser should run the reader off the UI thread
  (a web worker) and, if it wants a smaller worst case, pass a lower
  `maxEntryBytes` and a lower `maxTotalBytes`: memory and time scale with
  the XML read.
- **A smaller file is possible.** Rows of this shape cap the ratio near
  258 (above), about 1 MB on the wire. Content with a shorter period (long
  runs of whitespace between elements, for instance) can approach the
  1,000 limit, about 256 KB for the same entry; memory follows N, not the
  file size, so the peak would be about the same.
- The default limits stay as they are (plan ruling 6); any proposal to
  change them is the owner's to rule on, with the measured 100,000 × 12
  sheet's N (43,580,479 bytes) times four, 174,321,916 bytes, as the floor.

## Format figures

The format benchmark (`benchmark/xlsx_format_benchmark_test.dart`) times
`NumberFormatter.formatCell` (en-US, 1900 date system) on every cell of the
read workload. Until decision 0012 it also timed three kinds of value alone;
that part moved with the engine to `jet_core`
(`benchmark/format_benchmark_test.dart` and `docs/benchmark.md` there, with
newer figures). The figures below are the run of 2026-10-30, before the move,
under the old names (`XlsxNumberFormatter`, `XlsxDecimal` as the input), kept
as history; its `formatCell` line is the one this benchmark still makes.

### Method

- Untimed: the workload file is made as for the read benchmark
  (`benchmark/src/workload_file.dart`), read with `XlsxReader`, and every
  `XlsxReadCell` of the sheet is collected into a list; the count is
  asserted (1,166,679).
- `formatCell on every cell of the workload`: one formatter calls
  `formatCell` on every cell. The cells are text, `General` numbers,
  `#,##0.00`, `yyyy-mm-dd hh:mm`, `yyyy-mm-dd`, booleans and the formulas'
  `null` values. The test asserts that no result carries a warning.
- `per kind`: 100,000 values each, made before the timing, formatted with
  `format(value, numberFormat: code)`:
  - number: `XlsxDecimal('$r.25')` with `#,##0.00`;
  - serial date: `XlsxDecimal('${46000 + r % 3000}.${r % 86400}')` with
    `yyyy-mm-dd hh:mm:ss`, which takes the `BigInt` serial rounding of
    `lib/src/xlsx/format/excel_date.dart`;
  - `DateTime(2026, 1, 1).add(Duration(seconds: r * 37))` with
    `yyyy-mm-dd hh:mm:ss`.

  One sample text per kind is asserted (`1,000.25`, `2025-12-10 02:24:00`,
  `2026-01-01 01:01:40`).
- Every case runs once as a warm-up (which also fills the formatter's code
  cache), then three timed runs (`Stopwatch`); the median is given. Each
  run sums the lengths of the texts it made, and the sum must equal the
  warm-up's, so the work is used. The ratio is a kind's median over the
  number run's.

### Figures

- Date: 2026-10-30.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM (38,654,705,664 bytes).
- OS: macOS 27.2 (26B123).
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 156.0.8078.74.

| Case (median of 3) | VM (ms) | VM (ns each) | Chrome (ms) | Chrome (ns each) |
|---|---|---|---|---|
| `formatCell`, every cell (1,166,679) | 1599.0 | 1371 | 2726.9 | 2337 |
| Number, `XlsxDecimal`, `#,##0.00` (100,000) | 145.4 | 1454 | 245.0 | 2450 |
| Serial date, `XlsxDecimal`, `yyyy-mm-dd hh:mm:ss` (100,000) | 312.5 | 3125 | 384.1 | 3841 |
| `DateTime`, `yyyy-mm-dd hh:mm:ss` (100,000) | 546.9 | 5469 | 901.9 | 9019 |

| Ratio to the number run | VM | Chrome |
|---|---|---|
| Serial date | 2.15 | 1.57 |
| `DateTime` | 3.76 | 3.68 |

Every line:

```text
vm | input | 6958087 bytes | 1166679 cells
vm | formatCell | median 1599.0 ms | 1166679 cells | 1371 ns/cell | warnings 0
vm | number | XlsxDecimal #,##0.00 | median 145.4 ms | 1454 ns/value | ratio 1.00
vm | serial date | XlsxDecimal yyyy-mm-dd hh:mm:ss | median 312.5 ms | 3125 ns/value | ratio 2.15
vm | DateTime | yyyy-mm-dd hh:mm:ss | median 546.9 ms | 5469 ns/value | ratio 3.76
chrome | input | 6981844 bytes | 1166679 cells
chrome | formatCell | median 2726.9 ms | 1166679 cells | 2337 ns/cell | warnings 0
chrome | number | XlsxDecimal #,##0.00 | median 245.0 ms | 2450 ns/value | ratio 1.00
chrome | serial date | XlsxDecimal yyyy-mm-dd hh:mm:ss | median 384.1 ms | 3841 ns/value | ratio 1.57
chrome | DateTime | yyyy-mm-dd hh:mm:ss | median 901.9 ms | 9019 ns/value | ratio 3.68
```

### Reading the figures

- **Formatting a sheet costs about 0.6 of reading it on the VM and 0.8
  in Chrome.** Formatting the 1,166,679 cells takes 1.6 s on the VM
  (1.4 µs a cell) and 2.7 s in Chrome (2.3 µs a cell), against a read of
  2.7 s and 3.3 s ("Read figures"). A consumer that shows every cell of a
  read pays roughly 1.6 times the read on the VM and 1.8 times in Chrome.
- **The `BigInt` serial rounding is cheap in Chrome.** A serial date given
  as an `XlsxDecimal` costs 2.15 times a number on the VM and 1.57 times
  in Chrome, well under 5 times, the point at which this page would report it.
  Nothing is recommended.
- **A `DateTime` costs more than a serial.** The same code on a `DateTime`
  costs 3.76 times a number on the VM and 3.68 times in Chrome, about 1.75
  and 2.35 times the serial date. The benchmark does not say why. It is
  the path a read takes: the reader gives a date-formatted cell as a
  `DateTime`, so the workload's two date columns are formatted this way.

## Model figures

The model benchmark (`benchmark/xlsx_model_benchmark_test.dart`) opens the
read workload's file (100,000 data rows and a header, 12 columns, 1,166,679
cells, 43,580,479 bytes of sheet XML, N below) with `XlsxWorkbook.open`, loads
its sheet, reads every row, sets one cell and saves. It also measures the store
of a formula-dense sheet.

### Method

- Untimed: the workload file is made as for the read benchmark
  (`benchmark/src/workload_file.dart`), so each platform opens its own bytes.
- Phases, each the median of three runs timed alone, the set-up of a run not
  timed:
  - `open`: `XlsxWorkbook.open(bytes)`. It reads the skeleton and inflates
    every entry once to check its size and CRC-32, then drops the bytes.
  - `load the sheet`: `cellAt(0, 0)` on a freshly opened workbook, which
    inflates and parses the whole sheet part into the store.
  - `read every row`: one pass of `rows` over the loaded sheet, every cell
    built as `XlsxReader` builds it.
  - `set one cell`: `setCell(50000, 3, 'edited')` on a loaded sheet.
  - `save (sheet loaded and edited)`: `save()` after that edit; the sheet is
    serialized from the store, and every unloaded part is inflated again and
    written.
  - `save (sheet never loaded)`: `save()` right after `open`; the sheet part
    is inflated again and copied.
  - `open, set one cell, save`: all of it in one run, the number a caller
    waits for.
  - The saved file is read back with `XlsxReader`; the edited cell must hold
    `edited`.
- Retained store bytes, the figure that is compared with N: the benchmark
  parses the sheet part into a `CellStore` as `XlsxSheet` does and reads
  `CellStore.retainedBytesEstimate`. It sums the `lengthInBytes` of the
  store's typed lists (spare capacity included: cells, formula references,
  formula entries and the formula text buffer), 2 bytes for each UTF-16 unit
  of the pooled strings, and a constant for each map entry and the object it
  holds: 96 bytes for each cell with extras and 48 for each pooled string,
  row with attributes or children, group master and textless formula entry;
  each formula template counts 96 bytes plus its `ref`, `si` and
  attributes. What the other entries point to (kept attributes, opaque XML)
  and the shared string table (which is outside the store) are not
  counted. It depends on the data and not
  on the platform, so the VM and Chrome give the same number; it is an
  estimate, not a measurement of the heap. The store's bytes are compared with
  N, the sheet part's XML bytes (the target of spec section 4.5).
- Process memory, a secondary figure and an upper bound: four runs (a warm-up
  and three), each taking a reading before `open`, after `open` and after the
  load, with the loaded workbook still referenced. VM:
  `ProcessInfo.currentRss`; Chrome: `performance.memory.usedJSHeapSize`. The
  figure is the reading after the load minus the reading before `open`, and
  the largest of the runs is given. It includes the sheet part's XML and
  decoded text, which are garbage once the load ends, and whatever the
  collector has not yet freed. The VM's RSS never falls, so runs that reuse
  heap the first run grew read differently, and Chrome's heap moves with the
  collector (runs from -31 MB to 182 MB). It cannot judge the target. On the
  VM the process's peak RSS (`maxRss`) above the baseline is also given.
- The formula-dense sheet: 50,000 rows of 12 formula cells with cached
  values, built as XML in the benchmark (32,377,917 bytes, its N). Columns A
  to F are shared formulas, one group per column with its master in row 1
  and followers below (`<f t="shared" si="0"/>`); columns G to L are normal
  formulas, each with its own text (`A7*6+B7`). It is parsed into a store as
  above and its `retainedBytesEstimate` read.

### Figures

- Date: 2026-11-02.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM (38,654,705,664 bytes).
- OS: macOS 27.2.
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 156.0.8078.79.

| Phase (median of 3) | VM (ms) | Chrome (ms) |
|---|---|---|
| `open` (verifies every entry) | 115.2 | 463.1 |
| Load the sheet | 1523.9 | 2333.0 |
| Read every row (`rows`) | 1069.4 | 841.1 |
| Set one cell | 0.1 | 0.1 |
| Save, sheet loaded and edited | 1285.4 | 2708.7 |
| Save, sheet never loaded | 502.1 | 2216.9 |
| Open, set one cell, save | 2915.5 | 5558.9 |

| Retained store (estimate) | VM | Chrome |
|---|---|---|
| Bytes | 33,868,294 | 33,868,294 |
| Per cell (1,166,679 cells) | 29.0 | 29.0 |
| Store bytes / N (43,580,479) | 0.777 | 0.777 |

| Retained store, formula-dense sheet (estimate) | VM | Chrome |
|---|---|---|
| Bytes | 23,736,316 | 23,736,316 |
| Per cell (600,000 formula cells) | 39.6 | 39.6 |
| Store bytes / N (32,377,917) | 0.733 | 0.733 |

| Process memory above the baseline (upper bound) | VM (RSS) | Chrome (heap) |
|---|---|---|
| Largest of the four runs (bytes) | 54,870,016 | 123,724,098 |
| memory/N | 1.26 | 2.84 |
| Other runs (bytes) | -55,558,144, 45,400,064, 40,976,384 | 12,873,206, 16,771,020, 40,633,500 |
| Peak RSS above the baseline (bytes) | 67,715,072 (1.55 N) | n/a |

The saved file is 6,995,589 bytes on the VM and 7,018,358 in Chrome; the input
is 6,958,168 and 6,981,925. For comparison, `XlsxReader` reading the same sheet
costs 1.47 N above its baseline on the VM and 2.46 N in Chrome ("Read
figures"), and it keeps no cells.

Every line:

```text
vm | input | 6958168 bytes | xl/worksheets/sheet1.xml 43580479 bytes XML | 1166679 cells
vm | retained store | 33868294 bytes | 29.0 bytes/cell | store/N 0.777 | N 43580479 bytes
vm | retained store, formulas | 50000 x 12 | 23736316 bytes | 39.6 bytes/cell | store/N 0.733 | N 32377917 bytes
vm | model | warm-up | RSS baseline 383631360 | after open 259801088 | after load 328073216 | above baseline -55558144 bytes | peak RSS 389758976 (was 383664128)
vm | model | run 1 | RSS baseline 328073216 | after open 289013760 | after load 373473280 | above baseline 45400064 bytes | peak RSS 393838592 (was 389758976)
vm | model | run 2 | RSS baseline 373473280 | after open 394051584 | after load 414449664 | above baseline 40976384 bytes | peak RSS 437190656 (was 393838592)
vm | model | run 3 | RSS baseline 414449664 | after open 438517760 | after load 469319680 | above baseline 54870016 bytes | peak RSS 482164736 (was 437190656)
vm | process | 54870016 bytes above baseline (largest of 4) | 47.0 bytes/cell | memory/N 1.26 | N 43580479 bytes
vm | process peak | peak RSS above baseline 67715072 bytes | memory/N 1.55
vm | phase | open (verifies every entry) | 115.2 ms
vm | phase | load the sheet (cellAt) | 1523.9 ms
vm | phase | read every row (rows, sheet loaded) | 1069.4 ms
vm | phase | set one cell (sheet loaded) | 0.1 ms
vm | phase | save (sheet loaded and edited) | 1285.4 ms | 6995589 bytes
vm | phase | save (sheet never loaded) | 502.1 ms
vm | phase | open, set one cell, save | 2915.5 ms
chrome | input | 6981925 bytes | xl/worksheets/sheet1.xml 43580479 bytes XML | 1166679 cells
chrome | retained store | 33868294 bytes | 29.0 bytes/cell | store/N 0.777 | N 43580479 bytes
chrome | retained store, formulas | 50000 x 12 | 23736316 bytes | 39.6 bytes/cell | store/N 0.733 | N 32377917 bytes
chrome | model | warm-up | peak JS heap baseline 141026243 | after open 203711291 | after load 153899449 | above baseline 12873206 bytes
chrome | model | run 1 | peak JS heap baseline 153900361 | after open 264338490 | after load 170671381 | above baseline 16771020 bytes
chrome | model | run 2 | peak JS heap baseline 170632613 | after open 268077164 | after load 294356711 | above baseline 123724098 bytes
chrome | model | run 3 | peak JS heap baseline 294360343 | after open 404759420 | after load 334993843 | above baseline 40633500 bytes
chrome | process | 123724098 bytes above baseline (largest of 4) | 106.0 bytes/cell | memory/N 2.84 | N 43580479 bytes
chrome | phase | open (verifies every entry) | 463.1 ms
chrome | phase | load the sheet (cellAt) | 2333.0 ms
chrome | phase | read every row (rows, sheet loaded) | 841.1 ms
chrome | phase | set one cell (sheet loaded) | 0.1 ms
chrome | phase | save (sheet loaded and edited) | 2708.7 ms | 7018358 bytes
chrome | phase | save (sheet never loaded) | 2216.9 ms
chrome | phase | open, set one cell, save | 5558.9 ms
```

### Reading the figures

- **Setting a cell costs nothing; loading and saving cost the sheet.** The
  edit is 0.1 ms. The whole open, edit and save takes 2.9 s on the VM and
  5.6 s in Chrome, against 2.7 s and 3.3 s for one read of the sheet and 1.5 s
  and 3.1 s to write it ("Read figures"): the model reads the sheet, then
  writes it.
- **`open` is not free.** It takes 0.12 s on the VM and 0.44 s in Chrome
  because it inflates every entry to verify it, which `XlsxReader`'s open (0.4
  ms) does not. The cost grows with the file, not with what the caller uses.
- **A part that was not loaded is inflated twice.** A workbook that is opened
  and saved without loading the sheet takes 0.52 s on the VM and 2.2 s in
  Chrome: the verification at `open` and the copy at `save` each inflate the
  sheet part, with the pure-Dart inflate in Chrome (0.69 s a time, "Read
  figures"). Saving does not use a compressed entry as it is.
- **Reading every row costs about a load.** One pass of `rows` over the
  loaded sheet takes 1.1 s on the VM and 0.84 s in Chrome: each cell is built
  and decoded as the reader does. A cell read without a problem leaves
  nothing behind; only a cell with a warning is remembered, so it is
  reported once.
- **The loaded store is smaller than the sheet's XML, with or without
  formulas.** The workload's store is an estimated 33,868,294 bytes, 0.777
  times its 43,580,479 bytes of XML (29 bytes a cell, the same on both
  platforms); its formula column is counted, text included. The
  formula-dense sheet's store is 23,736,316 bytes, 0.733 times its XML (39.6
  bytes a cell): a formula is an interned template plus its text in one
  buffer, a shared formula's followers share one entry, and a cell pays a
  4-byte reference. Before formulas were stored this way the same sheet's
  store was 67,603,932 bytes (2.09 N, formula objects and text not even
  counted). So the target of spec section 4.5 is met for both, and no cell
  limit (section 4.9) is added. The process figures are higher (1.3 N on
  the VM, up to 2.8 N in Chrome) because they include the XML and decoded
  text of the load and uncollected garbage; they are not the store. The
  estimate counts constants per map entry, not the heap, so it may be off
  by some tens of percent. Styled empty cells or kept attributes still cost
  an entry each; that case is not measured.

## Model generation figures

The generation benchmark (`benchmark/xlsx_model_generate_benchmark_test.dart`)
makes the write workload's workbook (a header and 100,000 data rows, 12 columns,
1,166,679 cells) from nothing with `XlsxWorkbook()`, and saves it. It runs the
same workload through `XlsxWriter` and `XlsxStreamWriter` beside it, times
links and conditional formats added to a fresh sheet, times structural edits on
the generated sheet, and generates 1,000,000 rows once.

### Method

- The workload is `benchmark/src/workload.dart` (`workloadRow`,
  `workloadColumns`, `workloadHeader`), the writers' own rows. The model gets
  it as `XlsxWorkbook()`, `addSheet('Data')`, `setColumn` for the 12 widths and
  column styles, `setCell` of every header text and `setStyle` of each with the
  bold style, then `setCell` of every non-null value of every data row (the
  `Money` column an `XlsxCell` with its style), then `save()`.
- Phases of the 100,000 case, each the median of three runs: `fill` (the
  `XlsxWorkbook()` to the last `setCell`), `save`, and their sum. The saved
  file is read back with `XlsxReader`; the last row must hold the workload's
  values (a correctness guard, not timed).
- Retained store bytes: `CellStore.retainedBytesEstimate` of the generated
  sheet's store, as "Model figures" gives it.
- Process memory (an upper bound, as in "Model figures"): four runs, each
  reading the process memory before the workbook exists, after the fill and
  after the save, the workbook still referenced; the largest reading above the
  baseline is given. VM: `ProcessInfo.currentRss`; Chrome:
  `performance.memory.usedJSHeapSize`.
- The writers: `XlsxWriter` and `XlsxStreamWriter` (to a sink that counts)
  write the workload, each the median of three runs, in the same process.
- Links and rules: on a fresh sheet, `setCell(i, 0, XlsxHyperlink.url(...))` for
  `i` below 1,000, 5,000 and 20,000, and `addConditionalFormat` of one
  `XlsxCellValueRule` on the one cell `A(i+1)` for the same counts; total time
  of the adds, the median of three runs, but **one run** for 20,000 (the rules
  take minutes).
- Structural edits: on one generated sheet (100,000 rows), `insertRows(1)`,
  its `undo`, `deleteColumns(0)` and its `undo`, each inside
  `transaction` (which gives the change set that `undo` takes), the median of
  three repetitions; the saved file after them must still hold the last row.
- 1,000,000 rows: the same generation, **one run**, in a test of its own with
  a 60-minute timeout. In Chrome, a failure for memory would be caught and
  printed as `chrome | 1m | failed: <error>`; none came. The saved file is
  read back with raised limits (`maxEntryBytes` 1 GiB, `maxTotalBytes` 2 GiB):
  its sheet is 468,436,661 bytes of XML (printed as `1m | sheet XML`), past the default 256 MiB for an
  entry, so `XlsxReader` and `XlsxWorkbook.open` refuse it with the default
  limits (`limitExceeded`).

### Figures

- Date: 2026-11-11.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM.
- OS: macOS 27.2.
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 157.0.8103.40.

| 100,000 x 12 (median of 3) | VM (ms) | Chrome (ms) |
|---|---|---|
| Model: fill (`setCell` of every cell) | 1989.5 | 3096.1 |
| Model: save | 1744.2 | 3659.9 |
| Model: fill and save | 3733.7 | 6759.1 |
| `XlsxWriter`, write and close | 1669.7 | 3911.4 |
| `XlsxStreamWriter`, write and close | 1666.1 | 3916.9 |

| File and memory | VM | Chrome |
|---|---|---|
| Model's file (bytes) | 6,995,545 | 7,018,313 |
| Writers' file (bytes) | 6,958,168 | 6,981,925 |
| Retained store (estimate, bytes) | 35,789,130 | 35,789,130 |
| Per cell (1,166,679 cells) | 30.7 | 30.7 |
| Process memory above the baseline, largest of 4 (bytes) | 65,306,624 | 67,768,565 |
| Other runs (bytes) | 48,775,168, 51,757,056, 51,068,928 | 56,512,528 (warm-up), 62,131,916, 40,012,841 |

| Links and rules on a fresh sheet (total ms) | VM | Chrome |
|---|---|---|
| 1,000 links | 66.4 | 146.3 |
| 5,000 links | 1,170.6 | 3,116.3 |
| 20,000 links (1 run) | 20,424.8 | 51,589.8 |
| 1,000 rules | 1,101.4 | 1,909.9 |
| 5,000 rules | 27,397.8 | 47,388.9 |
| 20,000 rules (1 run) | 445,624.6 | 772,172.0 |

| Structural edits on the generated sheet (median of 3, ms) | VM | Chrome |
|---|---|---|
| `insertRows(1)` | 4,301.2 | 5,110.5 |
| `undo` | 30.5 | 38.0 |
| `deleteColumns(0)` | 4,299.7 | 5,127.1 |
| `undo` | 145.9 | 199.7 |

| 1,000,000 x 12 (11,666,679 cells, 1 run) | VM | Chrome |
|---|---|---|
| Fill (ms) | 20,674.7 | 34,353.2 |
| Save (ms) | 17,919.5 | 37,737.7 |
| Fill and save (ms) | 38,594.2 | 72,090.9 |
| File (bytes) | 70,875,501 | 71,058,248 |
| Retained store (estimate, bytes) | 349,076,820 | 349,076,820 |

Every line:

```text
vm | generate | run 1 | fill 2170.0 ms | save 1768.9 ms | 6995545 bytes
vm | generate | run 2 | fill 1949.3 ms | save 1732.7 ms | 6995545 bytes
vm | generate | run 3 | fill 1989.5 ms | save 1744.2 ms | 6995545 bytes
vm | phase | generate: fill (setCell of every cell) | 1989.5 ms
vm | phase | generate: save | 1744.2 ms
vm | phase | generate: fill and save | 3733.7 ms | 6995545 bytes
vm | retained store | 35789130 bytes | 30.7 bytes/cell | 1166679 cells
vm | check | the saved file holds row 100000
vm | model | warm-up | RSS baseline 330563584 | after fill 274038784 | after save 395870208 | above baseline 65306624 bytes
vm | model | run 1 | RSS baseline 395870208 | after fill 326877184 | after save 444645376 | above baseline 48775168 bytes
vm | model | run 2 | RSS baseline 444645376 | after fill 378191872 | after save 496402432 | above baseline 51757056 bytes
vm | model | run 3 | RSS baseline 496402432 | after fill 425295872 | after save 547471360 | above baseline 51068928 bytes
vm | process | 65306624 bytes above baseline (largest of 4) | 56.0 bytes/cell
vm | phase | XlsxWriter, write and close | 1669.7 ms | 6958168 bytes
vm | phase | XlsxStreamWriter, write and close | 1666.1 ms | 6958168 bytes
vm | phase | 1000 links (setCell) | 66.4 ms
vm | phase | 1000 rules (addConditionalFormat) | 1101.4 ms
vm | phase | 5000 links (setCell) | 1170.6 ms
vm | phase | 5000 rules (addConditionalFormat) | 27397.8 ms
vm | phase | 20000 links (setCell) | 20424.8 ms (1 run)
vm | phase | 20000 rules (addConditionalFormat) | 445624.6 ms (1 run)
vm | phase | insertRows(1) | 4301.2 ms
vm | phase | undo of insertRows | 30.5 ms
vm | phase | deleteColumns(0) | 4299.7 ms
vm | phase | undo of deleteColumns | 145.9 ms
vm | check | after the undos the saved file holds row 100000
vm | 1m | fill 20674.7 ms | save 17919.5 ms | total 38594.2 ms | 70875501 bytes | retained store 349076820 bytes | 11666679 cells
vm | 1m | sheet XML | 468436661 bytes
vm | 1m | check | the saved file holds row 1000000
chrome | generate | run 1 | fill 3073.5 ms | save 4030.4 ms | 7018313 bytes
chrome | generate | run 2 | fill 3099.2 ms | save 3659.9 ms | 7018313 bytes
chrome | generate | run 3 | fill 3096.1 ms | save 3655.0 ms | 7018313 bytes
chrome | phase | generate: fill (setCell of every cell) | 3096.1 ms
chrome | phase | generate: save | 3659.9 ms
chrome | phase | generate: fill and save | 6759.1 ms | 7018313 bytes
chrome | retained store | 35789130 bytes | 30.7 bytes/cell | 1166679 cells
chrome | check | the saved file holds row 100000
chrome | model | warm-up | peak JS heap baseline 125938969 | after fill 89032524 | after save 182451497 | above baseline 56512528 bytes
chrome | model | run 1 | peak JS heap baseline 182464441 | after fill 157132182 | after save 250233006 | above baseline 67768565 bytes
chrome | model | run 2 | peak JS heap baseline 250239262 | after fill 280742568 | after save 312371178 | above baseline 62131916 bytes
chrome | model | run 3 | peak JS heap baseline 312375626 | after fill 332575130 | after save 352388467 | above baseline 40012841 bytes
chrome | process | 67768565 bytes above baseline (largest of 4) | 58.1 bytes/cell
chrome | phase | XlsxWriter, write and close | 3911.4 ms | 6981925 bytes
chrome | phase | XlsxStreamWriter, write and close | 3916.9 ms | 6981925 bytes
chrome | phase | 1000 links (setCell) | 146.3 ms
chrome | phase | 1000 rules (addConditionalFormat) | 1909.9 ms
chrome | phase | 5000 links (setCell) | 3116.3 ms
chrome | phase | 5000 rules (addConditionalFormat) | 47388.9 ms
chrome | phase | 20000 links (setCell) | 51589.8 ms (1 run)
chrome | phase | 20000 rules (addConditionalFormat) | 772172.0 ms (1 run)
chrome | phase | insertRows(1) | 5110.5 ms
chrome | phase | undo of insertRows | 38.0 ms
chrome | phase | deleteColumns(0) | 5127.1 ms
chrome | phase | undo of deleteColumns | 199.7 ms
chrome | check | after the undos the saved file holds row 100000
chrome | 1m | fill 34353.2 ms | save 37737.7 ms | total 72090.9 ms | 71058248 bytes | retained store 349076820 bytes | 11666679 cells
chrome | 1m | sheet XML | 468436661 bytes
chrome | 1m | check | the saved file holds row 1000000
```

The long loops give the event loop a turn about once a second with the
stopwatch stopped (`_pause`), so the figures are not changed by it: a rerun of
the 100,000 case in Chrome gave fill 3150 ms and save 3692 ms against 3096 and
3660. The save is one synchronous call and cannot breathe; at 1,000,000 rows it
holds Chrome's thread for about 40 s.

Run alone, as above, the 1,000,000 case finishes in Chrome. In
`dart test -p chrome benchmark`, where every suite shares one page and its heap
(the DOCX benchmarks leave about 1.8 GB of it in use), the case did not finish
in 60 minutes and the test timed out; every suite loaded and every other test
passed. Run the 1,000,000 case alone in Chrome.

### Reading the figures

- **Generating with the model costs about 2.2 times the writers' time on the
  VM and 1.7 times in Chrome.** Fill and save take 3.7 s on the VM against 1.67 s for
  either writer, and 6.8 s in Chrome against 3.9 s: the model keeps every cell
  in a store and then serializes it, where the writers encode each row as it
  comes. The model's file is larger than the writers': 37,377 bytes (0.5 %) on the
  VM and 36,388 in Chrome. The cause is the `spans="1:12"` the model writes on
  every row (`<row r="3" spans="1:12">`) and the writers write on none: 13
  characters on each of 100,000 rows is 1.3 MB of XML before compression.
- **The two writers still cost the same as each other** (1.67 s, 3.9 s), as
  "First figures" found.
- **The store of a generated sheet is 30.7 bytes a cell**, 35.8 MB for the
  workload, the same on both platforms; the opened file's store, of the same
  cells, is 29.0 ("Model figures"), a difference this benchmark does not
  explain. The process figures (65 MB on the VM, 68 MB in
  Chrome above the baseline) are upper bounds, with the garbage of the fill
  and the file's bytes.
- **The cost scales linearly with the cells up to 1,000,000 rows.** 11.7
  million cells fill in 20.7 s and save in 17.9 s on the VM (10.4 and 10.3
  times the 100,000 case's phases), and in 34.4 s and 37.7 s in Chrome (11.1
  and 10.3 times), a file of 71 MB. The VM held 11.7 million cells (a store of
  349 MB estimated) and Chrome did too, with no failure for memory. The
  sheet's XML is 468,436,661 bytes (a line of the 1,000,000 case prints it),
  which the reader's default limits refuse: a caller
  who reads such a file back must raise `maxEntryBytes`.
- **Links and rules are quadratic, as the known-costs table says.** Each add
  copies the group's list. Five times the links cost 17.6 times the time and
  four times more cost 17.4 times again (VM); the rules, 24.9 and 16.3 times.
  20,000 links take 20 s on the VM and 52 s in Chrome; 20,000 rules take
  7.4 minutes and 12.9 minutes. A sheet with a few hundred of either is not
  affected (1,000 links: 66 ms; 1,000 rules: 1.1 s), but a generator that
  wants thousands of conditional formats should merge their ranges into few
  formats, as Excel does, rather than add one a cell. At 20,000 adds a rule takes 22 times as long as a link. The links are capped at 65,530 a sheet.
- **A structural edit costs a pass over the sheet, and its undo almost
  nothing.** Inserting a row above the last 100,000 takes 4.3 s on the VM and
  5.1 s in Chrome (a deleted column the same), against 30 ms and 146 ms for
  the undos.

## DOCX table figures

`benchmark/docx_benchmark_test.dart` builds one table of 12 columns of text
with `DocxBody.addTable` and `DocxTable.addRow`, at 2,500 and at 10,000 data
rows (and a header row each), saves it, opens the bytes with
`DocxDocument.open`, loads the body, and reads the `text` of every cell.
Each phase runs once, not as a median: the work is deterministic and none of
it takes more than 1.6 s. Memory is the process memory (VM:
`ProcessInfo.currentRss`; Chrome: used JS heap) read before and after a
phase, so the difference includes garbage not yet freed and is an upper bound
on what a phase keeps. The 10,000-row test runs after the 2,500-row one in
the same process, so its VM baseline is higher (the RSS never falls). The
test asserts the row and cell counts and the text of three cells, and fails
on no time.

### The text

The text is built not to repeat the way deflate likes. Each cell is one to
eight words drawn by a hash of its row and column from 4,096 made-up words of
8 to 12 letters, about one cell in three also ends in a token unique to the
cell (`#` and its number in base 36), and about one in 25 is empty. A cell is
8 to about 109 characters, 43 on average (5,145,557 characters in 120,012
cells). 109,337 of the 120,012 cells (91 %) hold a text no other cell holds
(2,500 rows: 28,232 of 30,012, 94 %). It is still not real text: the
vocabulary is small, so the words repeat across cells, and the XML around the
text (`w:tc`, `w:p`, `w:r` and the table properties) is the same for every
cell. The file therefore deflates to 1,882,753 bytes on the VM for 10,000
rows, against 204,824 bytes for an earlier version of this benchmark whose
576 distinct texts (words chosen by the row and column modulo 24) gave
deflate a best case; the figures of that version are not kept.

- Date: 2026-11-07.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM.
- OS: macOS 27.2.
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.

| Phase | Rows | VM (ms) | Chrome (ms) |
|---|---|---|---|
| Build | 2,500 | 121.3 | 80.7 |
| Build | 10,000 | 262.1 | 243.0 |
| Save | 2,500 | 185.0 | 312.6 |
| Save | 10,000 | 565.8 | 1156.7 |
| Open and load the body | 2,500 | 301.5 | 419.0 |
| Open and load the body | 10,000 | 936.0 | 1589.0 |
| Read every cell | 2,500 | 15.1 | 11.0 |
| Read every cell | 10,000 | 60.3 | 23.0 |

| Rows | Cells | File, VM (bytes) | File, Chrome (bytes) |
|---|---|---|---|
| 2,500 | 30,012 | 477,149 | 486,783 |
| 10,000 | 120,012 | 1,882,753 | 1,923,663 |

The ZIP bytes differ by platform (decision
[`0006`](decisions/0006-zip-bytes-may-differ-by-platform.md)).

Every line:

```text
vm | phase | 2500 rows | build | 121.3 ms | RSS before 192561152 | after 254476288 | peak RSS 254509056 (was 193888256)
vm | phase | 2500 rows | save | 185.0 ms | RSS before 254656512 | after 288964608 | peak RSS 288964608 (was 254689280)
vm | 2500 rows | file | 477149 bytes
vm | phase | 2500 rows | open (and load the body) | 301.5 ms | RSS before 288964608 | after 348536832 | peak RSS 348733440 (was 288964608)
vm | phase | 2500 rows | read every cell | 15.1 ms | RSS before 348553216 | after 348717056 | peak RSS 350846976 (was 348733440)
vm | 2500 rows | cells | 30012 | 1282185 characters | 28232 distinct texts | first data row 21 to 73 characters
vm | phase | 10000 rows | build | 262.1 ms | RSS before 355123200 | after 409600000 | peak RSS 409600000 (was 355123200)
vm | phase | 10000 rows | save | 565.8 ms | RSS before 409600000 | after 471154688 | peak RSS 471154688 (was 409600000)
vm | 10000 rows | file | 1882753 bytes
vm | phase | 10000 rows | open (and load the body) | 936.0 ms | RSS before 471154688 | after 707379200 | peak RSS 707379200 (was 471154688)
vm | phase | 10000 rows | read every cell | 60.3 ms | RSS before 707379200 | after 708116480 | peak RSS 709984256 (was 707379200)
vm | 10000 rows | cells | 120012 | 5145557 characters | 109337 distinct texts | first data row 21 to 73 characters
chrome | phase | 2500 rows | build | 80.7 ms | peak JS heap before 39753035 | after 45659754 | peak JS heap 45659770 (was 39754531)
chrome | phase | 2500 rows | save | 312.6 ms | peak JS heap before 45740315 | after 103412139 | peak JS heap 103050743 (was 45740331)
chrome | 2500 rows | file | 486783 bytes
chrome | phase | 2500 rows | open (and load the body) | 419.0 ms | peak JS heap before 103055431 | after 123119587 | peak JS heap 123119603 (was 103056019)
chrome | phase | 2500 rows | read every cell | 11.0 ms | peak JS heap before 123125119 | after 128644379 | peak JS heap 128644395 (was 123125135)
chrome | 2500 rows | cells | 30012 | 1282185 characters | 28232 distinct texts | first data row 21 to 73 characters
chrome | phase | 10000 rows | build | 243.0 ms | peak JS heap before 164790913 | after 240514790 | peak JS heap 240514806 (was 164790929)
chrome | phase | 10000 rows | save | 1156.7 ms | peak JS heap before 240517658 | after 329881184 | peak JS heap 329881200 (was 240517674)
chrome | 10000 rows | file | 1923663 bytes
chrome | phase | 10000 rows | open (and load the body) | 1589.0 ms | peak JS heap before 330314336 | after 446078399 | peak JS heap 446078415 (was 330314352)
chrome | phase | 10000 rows | read every cell | 23.0 ms | peak JS heap before 446082939 | after 467780455 | peak JS heap 467780471 (was 446082955)
chrome | 10000 rows | cells | 120012 | 5145557 characters | 109337 distinct texts | first data row 21 to 73 characters
```

### Reading the figures

- **Four times the rows cost 2.2 to 4 times the time.** On the VM the build
  takes 2.2 times as long, the save 3.1, the open 3.1 and the read 4.0; in
  Chrome 3.0, 3.7, 3.8 and 2.1 (the reads, 11 to 60 ms, are within timer and
  collector noise). Work that was quadratic in the rows would take 16 times
  as long, so no phase shows it at these two sizes. Two sizes and one run
  each show no worse than linear growth between 2,500 and 10,000 rows; they
  do not prove it for other sizes. The build's per-row time falls from 48 to
  26 microseconds on the VM and from 32 to 24 in Chrome; the benchmark has no
  warm-up, and does not say why.
- **Opening costs the most, in time and memory.** The open adds about 60 MB
  of RSS on the VM at 2,500 rows and 236 MB at 10,000, about 2 KB a cell (the
  figure includes the part's XML and garbage not yet freed; the benchmark does
  not split them). A table of hundreds of thousands of rows would need that
  times ten.
- The memory figures include garbage the collector has not yet freed (the
  VM's RSS never falls); the VM and Chrome figures measure different things
  and must not be compared (see "First figures").

## DOCX document figures

`benchmark/docx_model_benchmark_test.dart` opens a large Word-authored
document, loads its body, changes the text of one paragraph near the middle,
saves, reopens the saved bytes and reads that paragraph back (the test asserts
its text). The owner supplied no large Word file, so the document is made from
the owner's `test/fixtures/owner/docx/long.docx` (36,524 bytes, 15 pages, 104
paragraphs among the body's blocks, written by Word for Mac): the test repeats
the children of the body, but for the final `w:sectPr`, 385 times, by string
surgery on `word/document.xml`, and repackages the package with every other
part as it was. Word's markup is kept, with two changes: the `w:id` of each
bookmark (shifted 1,000 a copy) and the number in each `_Toc` name (suffixed
with the copy number, so the `PAGEREF` fields and hyperlink anchors pointing to
the names follow) differ per copy; and the `w14:paraId` and `w14:textId`
attributes, which are optional and meant to be unique, are dropped. Other ids
(`wp:docPr` ids, `_Ref` names) repeat across copies; the model does not check
them. The result
has 40,810 blocks, 40,040 of them paragraphs, and a main part of 34,981,100
bytes of XML. On the VM and in Chrome alike the bytes come through
`spawnHybridUri` (`benchmark/src/owner_file_hybrid.dart`, whose hybrid isolate
reads the file from disk); each platform
builds, deflates and opens its own bytes (decision
[`0006`](decisions/0006-zip-bytes-may-differ-by-platform.md)). Each phase runs
once. Memory is read as in "DOCX table figures"; the baseline is high because
the test builds the document's 35 MB of XML first in the same process, so the
"before" of the first phase already holds that.

- Date: 2026-11-08.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM.
- OS: macOS 27.2.
- Dart SDK 3.13.7 (stable); the VM runs the JIT, Chrome runs dart2js output.

| Phase | VM (ms) | Chrome (ms) |
|---|---|---|
| Open | 96.9 | 294.2 |
| Load the body | 1994.8 | 2971.4 |
| Set the text of one paragraph | 0.9 | 0.3 |
| Save | 932.2 | 2127.5 |
| Reopen the saved bytes and load the body | 1949.2 | 3183.0 |

| | VM (bytes) | Chrome (bytes) |
|---|---|---|
| Scaled input file | 4,854,346 | 5,061,552 |
| Saved file | 3,813,003 | 3,828,909 |
| Main part, uncompressed | 34,981,100 | 34,981,100 |

Every line:

```text
vm | input | long.docx 36524 bytes, 104 paragraphs | scaled file 4854346 bytes | word/document.xml 34981100 bytes XML
vm | phase | open | 96.9 ms | RSS before 565592064 | after 495878144 | peak RSS 615301120 (was 615301120)
vm | phase | load the body | 1994.8 ms | RSS before 495878144 | after 945881088 | peak RSS 945881088 (was 615301120)
vm | body | 40810 blocks | 40040 paragraphs
vm | phase | set the text of block 20405 | 0.9 ms | RSS before 945913856 | after 945995776 | peak RSS 945995776 (was 945913856)
vm | phase | save | 932.2 ms | RSS before 945995776 | after 1043038208 | peak RSS 1100201984 (was 945995776)
vm | output | saved file 3813003 bytes
vm | phase | reopen (and load the body) | 1949.2 ms | RSS before 1043038208 | after 1408909312 | peak RSS 1408909312 (was 1100201984)
vm | read back | block 20405 | "Changed by the benchmark"
chrome | input | long.docx 36524 bytes, 104 paragraphs | scaled file 5061552 bytes | word/document.xml 34981100 bytes XML
chrome | phase | open | 294.2 ms | peak JS heap before 298158363 | after 220492847 | peak JS heap 220492863 (was 298159859)
chrome | phase | load the body | 2971.4 ms | peak JS heap before 220496427 | after 498244795 | peak JS heap 498244811 (was 220496443)
chrome | body | 40810 blocks | 40040 paragraphs
chrome | phase | set the text of block 20405 | 0.3 ms | peak JS heap before 498277071 | after 498295823 | peak JS heap 498295839 (was 498277659)
chrome | phase | save | 2127.5 ms | peak JS heap before 498298683 | after 596923140 | peak JS heap 596923156 (was 498298699)
chrome | output | saved file 3828909 bytes
chrome | phase | reopen (and load the body) | 3183.0 ms | peak JS heap before 596839848 | after 934916845 | peak JS heap 934916861 (was 596839864)
chrome | read back | block 20405 | "Changed by the benchmark"
```

### Reading the figures

- **Opening is cheap and loading the body is not.** `open` inflates and
  checks the package and takes 97 ms on the VM and 294 ms in Chrome; loading
  the 35 MB main part takes about 2.0 s on the VM and 3.0 s in Chrome, and
  adds 450 MB of RSS on the VM and 278 MB of JS heap in Chrome, about 11 KB and
  7 KB a paragraph of this markup (the figures include garbage not yet freed).
- **Changing one paragraph costs nothing; saving costs less than a load.**
  The edit is under a millisecond. The save, 0.9 s on the VM and 2.1 s in
  Chrome, re-encodes the main part from the model, since the body was loaded
  and changed; a document whose body was never loaded is saved as read. Saving
  takes about half the time of loading on the VM (0.9 s against 2.0 s), but
  nearly as long as loading in Chrome (2.1 s against 3.0 s).
- **Reopening the saved bytes takes as long as the first load**, 1.9 s and
  3.2 s, as it loads the body again; the saved file is 21 percent smaller than
  the input on the VM (and 24 percent in Chrome); this run does not say why.
- Every figure here is one run on one machine, so the figures show the order
  of magnitude and not a precise ratio, and the VM and Chrome memory figures
  measure different things and must not be compared.

## DOCX template figures

`benchmark/docx_template_benchmark_test.dart` fills T3's invoice template
(`t3InvoiceTemplate()`, `test/docx/support/t3_documents.dart`: a header logo
placeholder, a map section, a line table whose row repeats `kalemler` over
three totals rows, conditions, notes, a signature placeholder and page fields;
9,173 bytes on the VM, 9,195 in Chrome, as each platform deflates its own
bytes, decision [`0006`](decisions/0006-zip-bytes-may-differ-by-platform.md))
in Turkish, two ways.

### Method

- **A 1,000-line invoice.** `DocxTemplate(bytes)` with its tags read (open
  the template and list its 28 tags), then `fill` with
  `fillDocxInvoiceLines(1000)` (`tool/src/fill_data.dart`: open a copy of the
  template, fill, save), then `DocxDocument.open` of the result with every
  cell of the line table read. The test asserts the table has 1,004 rows (the
  header row, 1,000 lines, three totals rows) and that the fill warns nothing.
  Each phase runs once.
- **10,000 documents from one template.** One `DocxTemplate`, then 10,000
  fills, each a record with its own invoice number, customer (`Müşteri <i>`,
  fictional) and the five lines of `fillDocxInvoiceLines(5)`; each fill is
  timed alone (mean, p50 and p95 by the nearest rank) and in all, with the
  bytes written. Then two loops of 10,000 time what a fill spends opening its
  copy: `DocxDocument.open` of the template alone, and the open with the body,
  the header and the footer loaded, as a fill reads them. Every fill and open
  awaits `EventLoopBreather.breathe()`, as Chrome runs every suite on one
  thread.
- Memory is read as in "DOCX table figures": RSS and peak RSS on the VM, the
  peak JS heap in Chrome.

### Figures

- Date: 2026-12-09.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM.
- OS: macOS 27.2.1.
- Dart SDK 3.14.0 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 158.0.8127.108.
- `dart test benchmark/docx_template_benchmark_test.dart` (5 min 34 s) and
  `dart test -p chrome benchmark/docx_template_benchmark_test.dart` (1 min
  31 s): two tests each, both passed.

| A 1,000-line invoice | VM | Chrome |
|---|---|---|
| Open the template and list its tags | 113.2 ms | 19.3 ms |
| Fill (open a copy, fill, save) | 495.9 ms | 192.0 ms |
| Reopen and read every cell of the line table | 101.8 ms | 70.1 ms |
| Filled file | 15,445 bytes | 16,256 bytes |

| 10,000 documents of 5 lines | VM | Chrome |
|---|---|---|
| In all | 148.3 s | 63.6 s |
| Mean per document | 14.72 ms | 6.31 ms |
| p50 | 11.89 ms | 6.20 ms |
| p95 | 28.47 ms | 7.40 ms |
| Bytes written | 87,157,138 | 86,735,205 |
| `DocxDocument.open` of the template, mean | 8.20 ms (55.7% of a fill) | 0.80 ms (12.7%) |
| Open and load the body and stories, mean | 10.30 ms (69.9%) | 1.92 ms (30.5%) |

Every line:

```text
vm | input | template 9173 bytes | 1000 lines
vm | phase | open the template and list its tags | 113.20 ms | before RSS 220692480 | peak RSS 221085696 | after RSS 225705984 | peak RSS 225705984
vm | tags | 28
vm | phase | fill (open a copy, fill, save) | 495.86 ms | before RSS 225705984 | peak RSS 225705984 | after RSS 272875520 | peak RSS 286212096
vm | output | filled file 15445 bytes
vm | phase | reopen and read every cell of the line table | 101.77 ms | before RSS 272924672 | peak RSS 286212096 | after RSS 279724032 | peak RSS 286212096
vm | read back | 1004 rows | 33197 characters
vm | input | template 9173 bytes | 10000 documents of 5 lines
vm | fills | 10000 | in all 148283.10 ms (fills alone 147208.00 ms) | mean 14.72 ms | p50 11.89 ms | p95 28.47 ms | written 87157138 bytes
vm | memory | before RSS 267190272 | peak RSS 286212096 | after RSS 319586304 | peak RSS 319586304
vm | open the copy | open alone mean 8.20 ms, 55.7% of a fill | open and load the body and stories mean 10.30 ms, 69.9% of a fill
chrome | input | template 9195 bytes | 1000 lines
chrome | phase | open the template and list its tags | 19.30 ms | before peak JS heap 61555013 | peak JS heap 61556529 | after peak JS heap 39401930 | peak JS heap 39228722
chrome | tags | 28
chrome | phase | fill (open a copy, fill, save) | 192.00 ms | before peak JS heap 39233062 | peak JS heap 39233098 | after peak JS heap 53693443 | peak JS heap 53693479
chrome | output | filled file 16256 bytes
chrome | phase | reopen and read every cell of the line table | 70.10 ms | before peak JS heap 53711999 | peak JS heap 53712607 | after peak JS heap 42723097 | peak JS heap 42723133
chrome | read back | 1004 rows | 33197 characters
chrome | input | template 9195 bytes | 10000 documents of 5 lines
chrome | fills | 10000 | in all 63620.90 ms (fills alone 63113.41 ms) | mean 6.31 ms | p50 6.20 ms | p95 7.40 ms | written 86735205 bytes
chrome | memory | before peak JS heap 37518926 | peak JS heap 37518962 | after peak JS heap 78519506 | peak JS heap 78519542
chrome | open the copy | open alone mean 0.80 ms, 12.7% of a fill | open and load the body and stories mean 1.92 ms, 30.5% of a fill
```

### Reading the figures

- **A fill of a five-line invoice takes 6 ms in Chrome and 15 ms on the VM**,
  so 10,000 documents take about a minute in Chrome and two and a half on the
  VM; a 1,000-line invoice fills in 0.2 s and 0.5 s.
- **On the VM, opening the copy is more than half of a fill.** The open alone
  is 8.2 ms of a 14.7 ms fill (56 percent), and with the body and stories
  loaded 70 percent; in Chrome it is 0.8 ms (13 percent) and 31 percent. The
  design reopens the template for every fill unless the benchmark shows the
  cost (spec §9 and §14): on the VM it does. This run does not say why the
  VM's open of a 9 KB package takes ten times Chrome's; the VM inflates
  through the platform's zlib, Chrome through `package:archive`'s Dart
  inflater, so a fixed cost per entry there is a guess to check. T3 does not
  change it; P4 reports it as a follow-up (keep a parsed copy and clone it,
  or find the VM's cost first).
- **The VM's p95 is more than twice its p50** (28 ms against 12 ms), where
  Chrome's is 20 percent above; garbage collection pauses on the VM are the
  likely cause, unmeasured here.
- **Memory stays flat over 10,000 fills**: RSS grows 52 MB on the VM, the JS
  heap 41 MB in Chrome, with nothing kept between fills but the template.
- Every figure here is one run on one machine, so the figures show the order
  of magnitude and not a precise ratio, and the VM and Chrome memory figures
  measure different things and must not be compared.

### Run with pictures (T3, P4)

The same benchmark once T3 fills pictures: `fillDocxInvoiceLines` now gives
the header logo (a red 240 by 80 PNG fitted to its box) and the signature (a
3 by 5 JPEG stretched to its box), so every document places two pictures and
adds their media parts. The template lists 30 tags, the two placeholders
among them. Nothing else changed; the run above had no picture value, so its
placeholders stayed.

- Date: 2026-12-09; machine, OS, Dart SDK 3.14.0 and Chrome 158.0.8127.108
  as above.
- `dart test benchmark/docx_template_benchmark_test.dart` (4 min 47 s) and
  `dart test -p chrome benchmark/docx_template_benchmark_test.dart` (1 min
  49 s), each run alone: two tests each, both passed. A first VM run beside
  other test runs passed the benchmark tag's 10 minutes (`dart_test.yaml`),
  which wins over the file's `@Timeout`; the 10,000-document test now sets
  its own 40 minutes.

| A 1,000-line invoice, with pictures | VM | Chrome |
|---|---|---|
| Open the template and list its tags | 71.1 ms | 29.8 ms |
| Fill (open a copy, fill, save) | 301.0 ms | 207.8 ms |
| Reopen and read every cell of the line table | 80.6 ms | 73.9 ms |
| Filled file | 16,506 bytes | 17,298 bytes |

| 10,000 documents of 5 lines, with pictures | VM | Chrome |
|---|---|---|
| In all | 162.4 s | 78.8 s |
| Mean per document | 16.18 ms | 7.82 ms |
| p50 | 14.92 ms | 7.70 ms |
| p95 | 25.27 ms | 9.20 ms |
| Bytes written | 97,819,749 | 97,192,667 |
| `DocxDocument.open` of the template, mean | 5.13 ms (31.7% of a fill) | 0.85 ms (10.9%) |
| Open and load the body and stories, mean | 7.26 ms (44.9%) | 2.19 ms (28.0%) |

Every line:

```text
vm | input | template 9173 bytes | 1000 lines
vm | phase | open the template and list its tags | 71.08 ms | before RSS 219119616 | peak RSS 220495872 | after RSS 224231424 | peak RSS 224231424
vm | tags | 30
vm | phase | fill (open a copy, fill, save) | 300.98 ms | before RSS 224296960 | peak RSS 224296960 | after RSS 268713984 | peak RSS 279298048
vm | output | filled file 16506 bytes
vm | phase | reopen and read every cell of the line table | 80.63 ms | before RSS 268730368 | peak RSS 279298048 | after RSS 269598720 | peak RSS 279298048
vm | read back | 1004 rows | 33197 characters
vm | input | template 9173 bytes | 10000 documents of 5 lines
vm | fills | 10000 | in all 162417.99 ms (fills alone 161752.42 ms) | mean 16.18 ms | p50 14.92 ms | p95 25.27 ms | written 97819749 bytes
vm | memory | before RSS 272973824 | peak RSS 279298048 | after RSS 279674880 | peak RSS 312180736
vm | open the copy | open alone mean 5.13 ms, 31.7% of a fill | open and load the body and stories mean 7.26 ms, 44.9% of a fill
chrome | input | template 9195 bytes | 1000 lines
chrome | phase | open the template and list its tags | 29.80 ms | before peak JS heap 63054251 | peak JS heap 63055767 | after peak JS heap 24930610 | peak JS heap 24930646
chrome | tags | 30
chrome | phase | fill (open a copy, fill, save) | 207.80 ms | before peak JS heap 24936686 | peak JS heap 24936722 | after peak JS heap 46479577 | peak JS heap 46479613
chrome | output | filled file 17298 bytes
chrome | phase | reopen and read every cell of the line table | 73.90 ms | before peak JS heap 46498373 | peak JS heap 46498981 | after peak JS heap 44674256 | peak JS heap 44674292
chrome | read back | 1004 rows | 33197 characters
chrome | input | template 9195 bytes | 10000 documents of 5 lines
chrome | fills | 10000 | in all 78832.50 ms (fills alone 78182.82 ms) | mean 7.82 ms | p50 7.70 ms | p95 9.20 ms | written 97192667 bytes
chrome | memory | before peak JS heap 41161179 | peak JS heap 41161215 | after peak JS heap 76648139 | peak JS heap 76648175
chrome | open the copy | open alone mean 0.85 ms, 10.9% of a fill | open and load the body and stories mean 2.19 ms, 28.0% of a fill
```

- **Two pictures a document cost little**: the mean fill rises from 14.7 to
  16.2 ms on the VM and from 6.3 to 7.8 ms in Chrome, and each document grows
  by about 1 KB, the two images.
- **The VM's open of the copy is still the largest single share** (5.1 ms,
  32 percent of a fill; in Chrome 0.9 ms, 11 percent). It is lower than the
  first run's 8.2 ms with nothing in the open path changed, so that figure
  moves by run on this machine; the gap to Chrome stays unexplained. The
  follow-up stands: find what the VM's open of a 9 KB package spends (the
  inflater per entry is the first guess), then decide whether to keep a
  parsed copy and clone it; T3 does not change the fill's design.

## Run of 2026-11-14

Every benchmark again, after the day's test changes: the scale tests count
work instead of timing it, and the reader decides a number with
`matchNumberText`, a one-pass matcher, in place of a pattern. Nothing else in
the benchmarked paths changed that day.

- Date: 2026-11-14.
- Machine: Mac15,7, Apple M3 Pro, 36 GiB RAM (38,654,705,664 bytes).
- OS: macOS 27.2.1 (26B131).
- Dart SDK 3.14.0 (stable); the VM runs the JIT, Chrome runs dart2js output.
- Chrome 157.0.8103.52.
- `dart test -j 1 benchmark` and `dart test -j 1 -p chrome benchmark`: 22
  tests each, all passed (15 min and 28 min).

| Benchmark (VM ms / Chrome ms) | Recorded | 2026-11-14 | Change (VM) |
|---|---|---|---|
| `XlsxWriter`, write and close (2026-11-11) | 1,670 / 3,911 | 1,727 / 4,010 | +3% |
| `XlsxStreamWriter`, write and close (2026-11-11) | 1,666 / 3,917 | 1,713 / 4,014 | +3% |
| `XlsxWriter`, median (2026-10-29) | 1,466 / 3,143 | 1,681 / 3,829 | +15% |
| `XlsxStreamWriter`, median (2026-10-29) | 1,465 / 3,150 | 1,710 / 3,795 | +17% |
| `XlsxReader`, median (2026-10-29) | 2,677 / 3,349 | 2,424 / 3,411 | -9% |
| First rows pass (2026-10-29) | 2,684 / 3,338 | 2,420 / 3,400 | -10% |
| Worst case read (2026-10-29) | 18,460 / 19,269 | 15,520 / 20,498 | -16% |
| `formatCell`, ns per cell (2026-10-30) | 1,371 / 2,337 | 1,212 / 2,288 | -12% |
| Model: load the sheet (2026-11-02) | 1,524 / 2,333 | 2,112 / 3,150 | +39% |
| Model: save, loaded and edited (2026-11-02) | 1,285 / 2,709 | 1,769 / 3,667 | +38% |
| Model: open, set one cell, save (2026-11-02) | 2,916 / 5,559 | 4,007 / 7,517 | +37% |
| Model generation: fill and save (2026-11-11) | 3,734 / 6,759 | 3,753 / 6,956 | +1% |
| 1,000,000 rows: fill and save (2026-11-11) | 38,594 / 72,091 | 38,748 / 73,134 | 0% |
| 20,000 rules (2026-11-11) | 445,625 / 772,172 | 460,160 / 827,975 | +3% |
| `insertRows(1)` (2026-11-11) | 4,301 / 5,111 | 4,314 / 5,460 | 0% |
| DOCX table: build 10,000 rows (2026-11-07) | 262 / 243 | 435 / 369 | +66% |
| DOCX table: save 10,000 rows (2026-11-07) | 566 / 1,157 | 818 / 1,634 | +45% |
| DOCX table: open 10,000 rows (2026-11-07) | 936 / 1,589 | 1,268 / 2,083 | +35% |
| DOCX document: load the body (2026-11-08) | 1,995 / 2,971 | 2,654 / 3,836 | +33% |
| DOCX document: save (2026-11-08) | 932 / 2,128 | 1,233 / 2,902 | +32% |

What it shows:

- **The new number matcher costs nothing.** The read, whose every numeric cell
  goes through it, is 9 to 10% faster on the VM and within 2% in Chrome; the
  worst case is 16% faster on the VM. Run alone the same day, the read took
  2,493 ms (first pass 2,444 ms).
- **The writers and the model generation hold their 2026-11-11 figures**
  within 3%. Against 2026-10-29 the writer benchmark is 15 to 17% slower
  (1,466 ms then, 1,681 ms now); the 2026-11-11 run already showed it, so it
  is not new.
- **The model's load and save and the DOCX phases are 30 to 66% slower** than
  their records of 2026-11-02 to 2026-11-08, on the VM and in Chrome alike,
  and each file run alone the same day gives the same. The code is not the
  cause, but for one phase. Each recording commit, checked out again and run
  with its own benchmark file on the day's SDK (3.14.0), three runs each
  (VM, ms):

  | Phase | Recorded | Old code, 3.14.0 | Today's code |
  |---|---|---|---|
  | Model: load the sheet (`5cbf3f6`) | 1,524 | 2,357 to 2,385 | 2,063 to 2,088 |
  | Model: save, loaded and edited (`5cbf3f6`) | 1,285 | 1,773 to 1,809 | 1,757 to 1,816 |
  | DOCX document: load the body (`8df66e6`) | 1,995 | 2,758 to 2,946 | 2,690 to 3,020 |
  | DOCX document: save (`8df66e6`) | 932 | 1,337 to 1,425 | 1,285 to 1,421 |
  | DOCX table: open 10,000 rows (`663059e`) | 936 | 1,250 to 1,265 | 1,278 to 1,300 |
  | DOCX table: save 10,000 rows (`663059e`) | 566 | 640 to 657 | 689 to 743 |
  | DOCX table: build 10,000 rows (`663059e`) | 262 | 287 to 328 | 388 to 425 |

  The old code is as slow as today's on the day's SDK and machine (the
  model's load slower), so the change since the records lies there: the SDK
  moved from 3.13.7 to 3.14.0, and the machine's state is not controlled.
  Only the table's build is slower by code, about 25%, and its save about
  10%. A bisection of the build (its benchmark file of `663059e` kept fixed)
  found `8168c3d`, "Read complex fields" (2026-11-07), about 60 to 80 ms
  over 120,000 cells. Its `visitInlines` closures are not the cost: a fast
  path that skips them for a plain `DocxRun`, measured against `main` in
  seven alternating runs, gave no measurable gain (median 431 ms against
  407 ms, within the noise of a loaded machine) and was not kept. What is
  left of the commit on that path is diffuse (a `_field` slot on every
  inline, a few checks per insert); a CPU profile on a quiet machine would
  say which, and none has been taken.
  Today's table benchmark also builds 2,500 rows before the 10,000, so its
  10,000-row figures are not measured as the record's were.
- **Links and rules stay quadratic**, as recorded: 20,000 rules take 460 s on
  the VM and 828 s in Chrome.
- The stores' estimates are unchanged to the byte (33,868,294 and 23,736,316
  bytes; 35,789,130 for the generated sheet; 349,076,820 at 1,000,000 rows), as
  are the files' sizes.
- Memory: the sampled figures are near their records (read 2.10 N on the VM
  and 1.74 N in Chrome; worst case 2.12 N on the VM; model 1.21 N and 2.94 N).
  The VM's "peak RSS" lines hold the suites run before them (one shows 39.76
  N) and the worst case's Chrome baseline caught a collection (-2.85 N), so
  neither is a figure of its own benchmark (see "Run it").

Every line of the run:

```text
vm | phase | 2500 rows | build | 187.4 ms | RSS before 195641344 | after 279855104 | peak RSS 279855104 (was 199753728)
vm | phase | 2500 rows | save | 309.6 ms | RSS before 279871488 | after 302972928 | peak RSS 302972928 (was 279871488)
vm | 2500 rows | file | 477133 bytes
vm | phase | 2500 rows | open (and load the body) | 382.7 ms | RSS before 302972928 | after 362430464 | peak RSS 362741760 (was 302972928)
vm | phase | 2500 rows | read every cell | 25.3 ms | RSS before 362430464 | after 364544000 | peak RSS 366657536 (was 362741760)
vm | 2500 rows | cells | 30012 | 1282185 characters | 28232 distinct texts | first data row 21 to 73 characters
vm | phase | 10000 rows | build | 435.4 ms | RSS before 368771072 | after 447348736 | peak RSS 447348736 (was 368787456)
vm | phase | 10000 rows | save | 818.4 ms | RSS before 447348736 | after 513753088 | peak RSS 513753088 (was 447348736)
vm | 10000 rows | file | 1882736 bytes
vm | phase | 10000 rows | open (and load the body) | 1267.7 ms | RSS before 513753088 | after 760659968 | peak RSS 760659968 (was 513753088)
vm | phase | 10000 rows | read every cell | 72.6 ms | RSS before 760659968 | after 761741312 | peak RSS 763166720 (was 760659968)
vm | 10000 rows | cells | 120012 | 5145557 characters | 109337 distinct texts | first data row 21 to 73 characters
vm | input | built in 2329 ms | 2052084 bytes | xl/worksheets/sheet1.xml 2050864 bytes deflated, 262143983 bytes XML | ratio 127.8 | k n/a (no row varied) | rows 1372481
vm | XlsxReader | 15520 ms | 2052084 bytes | RSS peak 792985600 bytes | baseline 236126208 bytes | above 556859392 bytes (2.12 N) | after the first row above 556859392 bytes (2.12 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
vm | peak RSS | before 765870080 bytes | after 792985600 bytes | above the baseline 556859392 bytes (2.12 N) | rose during the read: yes
vm | input | 6958168 bytes | xl/worksheets/sheet1.xml 43580479 bytes XML | 1166679 cells
vm | retained store | 33868294 bytes | 29.0 bytes/cell | store/N 0.777 | N 43580479 bytes
vm | retained store, formulas | 50000 x 12 | 23736316 bytes | 39.6 bytes/cell | store/N 0.733 | N 32377917 bytes
vm | model | warm-up | RSS baseline 329269248 | after open 291700736 | after load 361840640 | above baseline 32571392 bytes | peak RSS 792985600 (was 792985600)
vm | model | run 1 | RSS baseline 361840640 | after open 322764800 | after load 409894912 | above baseline 48054272 bytes | peak RSS 792985600 (was 792985600)
vm | model | run 2 | RSS baseline 409894912 | after open 428310528 | after load 449003520 | above baseline 39108608 bytes | peak RSS 792985600 (was 792985600)
vm | model | run 3 | RSS baseline 449003520 | after open 471629824 | after load 501645312 | above baseline 52641792 bytes | peak RSS 792985600 (was 792985600)
vm | process | 52641792 bytes above baseline (largest of 4) | 45.1 bytes/cell | memory/N 1.21 | N 43580479 bytes
vm | process peak | peak RSS above baseline 463716352 bytes | memory/N 10.64
vm | phase | open (verifies every entry) | 156.7 ms
vm | phase | load the sheet (cellAt) | 2112.1 ms
vm | phase | read every row (rows, sheet loaded) | 1189.9 ms
vm | phase | set one cell (sheet loaded) | 0.3 ms
vm | phase | save (sheet loaded and edited) | 1769.2 ms | 6995589 bytes
vm | phase | save (sheet never loaded) | 686.6 ms
vm | phase | open, set one cell, save | 4006.9 ms
vm | XlsxStreamWriter | warm-up | 1850 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxStreamWriter | run 1 | 1710 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxStreamWriter | run 2 | 1751 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxStreamWriter | run 3 | 1700 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxStreamWriter | median 1710 ms
vm | XlsxWriter | warm-up | 1673 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxWriter | run 1 | 1679 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxWriter | run 2 | 1681 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxWriter | run 3 | 1686 ms | 6958168 bytes | peak RSS 792985600 bytes
vm | XlsxWriter | median 1681 ms
vm | generate | run 1 | fill 2161.4 ms | save 1810.2 ms | 6995545 bytes
vm | generate | run 2 | fill 1952.6 ms | save 1797.6 ms | 6995545 bytes
vm | generate | run 3 | fill 1983.6 ms | save 1769.2 ms | 6995545 bytes
vm | phase | generate: fill (setCell of every cell) | 1983.6 ms
vm | phase | generate: save | 1797.6 ms
vm | phase | generate: fill and save | 3752.8 ms | 6995545 bytes
vm | retained store | 35789130 bytes | 30.7 bytes/cell | 1166679 cells
vm | check | the saved file holds row 100000
vm | model | warm-up | RSS baseline 414941184 | after fill 334266368 | after save 479346688 | above baseline 64405504 bytes
vm | model | run 1 | RSS baseline 479346688 | after fill 407912448 | after save 529186816 | above baseline 49840128 bytes
vm | model | run 2 | RSS baseline 529186816 | after fill 462241792 | after save 579993600 | above baseline 50806784 bytes
vm | model | run 3 | RSS baseline 579993600 | after fill 508248064 | after save 631160832 | above baseline 51167232 bytes
vm | process | 64405504 bytes above baseline (largest of 4) | 55.2 bytes/cell
vm | phase | XlsxWriter, write and close | 1726.6 ms | 6958168 bytes
vm | phase | XlsxStreamWriter, write and close | 1713.0 ms | 6958168 bytes
vm | phase | 1000 links (setCell) | 90.1 ms
vm | phase | 1000 rules (addConditionalFormat) | 1155.5 ms
vm | phase | 5000 links (setCell) | 1226.0 ms
vm | phase | 5000 rules (addConditionalFormat) | 28687.7 ms
vm | phase | 20000 links (setCell) | 22663.6 ms (1 run)
vm | phase | 20000 rules (addConditionalFormat) | 460159.7 ms (1 run)
vm | phase | insertRows(1) | 4313.6 ms
vm | phase | undo of insertRows | 27.9 ms
vm | phase | deleteColumns(0) | 4371.0 ms
vm | phase | undo of deleteColumns | 151.2 ms
vm | check | after the undos the saved file holds row 100000
vm | 1m | fill 20532.3 ms | save 18215.6 ms | total 38747.9 ms | 70875501 bytes | retained store 349076820 bytes | 11666679 cells
vm | 1m | sheet XML | 468436661 bytes
vm | 1m | check | the saved file holds row 1000000
vm | input | 6958168 bytes | xl/worksheets/sheet1.xml 6688565 bytes deflated, 43580479 bytes XML
vm | XlsxReader | warm-up | 2616 ms | 6958168 bytes | RSS peak 287621120 bytes | baseline 196247552 bytes | above 91373568 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 1929003008 bytes
vm | XlsxReader | run 1 | 2431 ms | 6958168 bytes | RSS peak 292421632 bytes | baseline 244039680 bytes | above 48381952 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 1929003008 bytes
vm | XlsxReader | run 2 | 2424 ms | 6958168 bytes | RSS peak 291258368 bytes | baseline 244006912 bytes | above 47251456 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 1929003008 bytes
vm | XlsxReader | run 3 | 2410 ms | 6958168 bytes | RSS peak 291225600 bytes | baseline 244006912 bytes | above 47218688 bytes | cells 1166679 | warnings 1 (formulaWithoutValue) | peak RSS 1929003008 bytes
vm | XlsxReader | median 2424 ms
vm | phase | open | 0.8 ms
vm | phase | ZipReader.read (pure-Dart inflate) | 145.6 ms | N 43580479 bytes
vm | phase | platform inflate | 40.4 ms
vm | phase | first rows pass | 2420.0 ms
vm | phase | second rows pass (shared strings cached) | 2369.9 ms
vm | phase | mergesAt(0) after rows | 580.4 ms
vm | memory/N | 2.10 | largest sampled peak above baseline 91373568 bytes | N 43580479 bytes
vm | memory/N (peak RSS) | 39.76 | peak RSS after the warm-up above its baseline 1732755456 bytes | reached in the warm-up: no (before: 1929003008 bytes)
vm | input | equals an in-process XlsxWriter write
vm | input | 6958168 bytes | 1166679 cells
vm | formatCell | median 1413.7 ms | 1166679 cells | 1212 ns/cell | warnings 0
vm | input | long.docx 36524 bytes, 104 paragraphs | scaled file 4854346 bytes | word/document.xml 34981100 bytes XML
vm | phase | open | 125.0 ms | RSS before 688635904 | after 445448192 | peak RSS 1929003008 (was 1929003008)
vm | phase | load the body | 2653.8 ms | RSS before 445448192 | after 892370944 | peak RSS 1929003008 (was 1929003008)
vm | body | 40810 blocks | 40040 paragraphs
vm | phase | set the text of block 20405 | 1.3 ms | RSS before 892420096 | after 892420096 | peak RSS 1929003008 (was 1929003008)
vm | phase | save | 1233.3 ms | RSS before 892420096 | after 990167040 | peak RSS 1929003008 (was 1929003008)
vm | output | saved file 3813003 bytes
vm | phase | reopen (and load the body) | 2730.7 ms | RSS before 990167040 | after 1354661888 | peak RSS 1929003008 (was 1929003008)
vm | read back | block 20405 | "Changed by the benchmark"
chrome | phase | 2500 rows | build | 114.3 ms | peak JS heap before 23524230 | after 54989450 | peak JS heap 54989466 (was 23525726)
chrome | phase | 2500 rows | save | 448.5 ms | peak JS heap before 55008931 | after 99135116 | peak JS heap 98848988 (was 55008947)
chrome | 2500 rows | file | 486769 bytes
chrome | phase | 2500 rows | open (and load the body) | 551.3 ms | peak JS heap before 98853664 | after 131690913 | peak JS heap 131690929 (was 98854252)
chrome | phase | 2500 rows | read every cell | 15.1 ms | peak JS heap before 131696401 | after 137237469 | peak JS heap 137237485 (was 131696417)
chrome | 2500 rows | cells | 30012 | 1282185 characters | 28232 distinct texts | first data row 21 to 73 characters
chrome | phase | 10000 rows | build | 369.3 ms | peak JS heap before 173326281 | after 269320108 | peak JS heap 269320124 (was 173326297)
chrome | phase | 10000 rows | save | 1633.7 ms | peak JS heap before 269322572 | after 348972854 | peak JS heap 349235866 (was 269322588)
chrome | 10000 rows | file | 1923649 bytes
chrome | phase | 10000 rows | open (and load the body) | 2083.1 ms | peak JS heap before 349292178 | after 487304364 | peak JS heap 487304380 (was 349292194)
chrome | phase | 10000 rows | read every cell | 30.4 ms | peak JS heap before 487308820 | after 509002444 | peak JS heap 509002460 (was 487308836)
chrome | 10000 rows | cells | 120012 | 5145557 characters | 109337 distinct texts | first data row 21 to 73 characters
chrome | input | built in 2387 ms | 1965137 bytes | xl/worksheets/sheet1.xml 1963917 bytes deflated, 262143983 bytes XML | ratio 133.5 | k n/a (no row varied) | rows 1372481
chrome | XlsxReader | 20498 ms | 1965137 bytes | peak JS heap peak 595616201 bytes | baseline 1341847198 bytes | above -746230997 bytes (-2.85 N) | after the first row above -779615043 bytes (-2.97 N) | rows 1048576 | cells 12582912 | warnings 1 (cellOutsideSheet ×3886860)
chrome | input | 6981925 bytes | xl/worksheets/sheet1.xml 43580479 bytes XML | 1166679 cells
chrome | retained store | 33868294 bytes | 29.0 bytes/cell | store/N 0.777 | N 43580479 bytes
chrome | retained store, formulas | 50000 x 12 | 23736316 bytes | 39.6 bytes/cell | store/N 0.733 | N 32377917 bytes
chrome | model | warm-up | peak JS heap baseline 254134079 | after open 311425175 | after load 215756651 | above baseline -38377428 bytes
chrome | model | run 1 | peak JS heap baseline 215761907 | after open 231496400 | after load 247943667 | above baseline 32181760 bytes
chrome | model | run 2 | peak JS heap baseline 247948115 | after open 349875208 | after load 313802490 | above baseline 65854375 bytes
chrome | model | run 3 | peak JS heap baseline 313806102 | after open 346659782 | after load 441952614 | above baseline 128146512 bytes
chrome | process | 128146512 bytes above baseline (largest of 4) | 109.8 bytes/cell | memory/N 2.94 | N 43580479 bytes
chrome | phase | open (verifies every entry) | 615.7 ms
chrome | phase | load the sheet (cellAt) | 3149.6 ms
chrome | phase | read every row (rows, sheet loaded) | 1124.3 ms
chrome | phase | set one cell (sheet loaded) | 0.2 ms
chrome | phase | save (sheet loaded and edited) | 3667.4 ms | 7018358 bytes
chrome | phase | save (sheet never loaded) | 2972.2 ms
chrome | phase | open, set one cell, save | 7516.9 ms
chrome | XlsxStreamWriter | warm-up | 4283 ms | 6981925 bytes | peak JS heap 165484997 bytes
chrome | XlsxStreamWriter | run 1 | 3778 ms | 6981925 bytes | peak JS heap 128054793 bytes
chrome | XlsxStreamWriter | run 2 | 3807 ms | 6981925 bytes | peak JS heap 199653836 bytes
chrome | XlsxStreamWriter | run 3 | 3795 ms | 6981925 bytes | peak JS heap 212957976 bytes
chrome | XlsxStreamWriter | median 3795 ms
chrome | XlsxWriter | warm-up | 3790 ms | 6981925 bytes | peak JS heap 216266294 bytes
chrome | XlsxWriter | run 1 | 3839 ms | 6981925 bytes | peak JS heap 214871938 bytes
chrome | XlsxWriter | run 2 | 3829 ms | 6981925 bytes | peak JS heap 242409929 bytes
chrome | XlsxWriter | run 3 | 3801 ms | 6981925 bytes | peak JS heap 242755971 bytes
chrome | XlsxWriter | median 3829 ms
chrome | generate | run 1 | fill 3282.6 ms | save 4090.0 ms | 7018313 bytes
chrome | generate | run 2 | fill 3200.5 ms | save 3694.8 ms | 7018313 bytes
chrome | generate | run 3 | fill 3188.3 ms | save 3767.5 ms | 7018313 bytes
chrome | phase | generate: fill (setCell of every cell) | 3200.5 ms
chrome | phase | generate: save | 3767.5 ms
chrome | phase | generate: fill and save | 6955.8 ms | 7018313 bytes
chrome | retained store | 35789130 bytes | 30.7 bytes/cell | 1166679 cells
chrome | check | the saved file holds row 100000
chrome | model | warm-up | peak JS heap baseline 1803797826 | after fill 1862148590 | after save 1991860394 | above baseline 188062568 bytes
chrome | model | run 1 | peak JS heap baseline 1991869566 | after fill 2013962648 | after save 2125502878 | above baseline 133633312 bytes
chrome | model | run 2 | peak JS heap baseline 2125505374 | after fill 2151637186 | after save 2245443158 | above baseline 119937784 bytes
chrome | model | run 3 | peak JS heap baseline 2245445142 | after fill 2276604180 | after save 2387937177 | above baseline 142492035 bytes
chrome | process | 188062568 bytes above baseline (largest of 4) | 161.2 bytes/cell
chrome | phase | XlsxWriter, write and close | 4009.5 ms | 6981925 bytes
chrome | phase | XlsxStreamWriter, write and close | 4014.1 ms | 6981925 bytes
chrome | phase | 1000 links (setCell) | 149.6 ms
chrome | phase | 1000 rules (addConditionalFormat) | 2061.7 ms
chrome | phase | 5000 links (setCell) | 3096.4 ms
chrome | phase | 5000 rules (addConditionalFormat) | 51690.8 ms
chrome | phase | 20000 links (setCell) | 54416.3 ms (1 run)
chrome | phase | 20000 rules (addConditionalFormat) | 827975.2 ms (1 run)
chrome | phase | insertRows(1) | 5459.8 ms
chrome | phase | undo of insertRows | 37.5 ms
chrome | phase | deleteColumns(0) | 5492.8 ms
chrome | phase | undo of deleteColumns | 199.7 ms
chrome | check | after the undos the saved file holds row 100000
chrome | 1m | fill 34387.2 ms | save 38746.8 ms | total 73134.0 ms | 71058248 bytes | retained store 349076820 bytes | 11666679 cells
chrome | 1m | sheet XML | 468436661 bytes
chrome | 1m | check | the saved file holds row 1000000
chrome | input | 6981925 bytes | xl/worksheets/sheet1.xml 6712845 bytes deflated, 43580479 bytes XML
chrome | XlsxReader | warm-up | 3438 ms | 6981925 bytes | peak JS heap peak 157693669 bytes | baseline 83815888 bytes | above 73877781 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 1 | 3416 ms | 6981925 bytes | peak JS heap peak 154102344 bytes | baseline 154607160 bytes | above -504816 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 2 | 3411 ms | 6981925 bytes | peak JS heap peak 186005594 bytes | baseline 137179712 bytes | above 48825882 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | run 3 | 3395 ms | 6981925 bytes | peak JS heap peak 153812072 bytes | baseline 78091532 bytes | above 75720540 bytes | cells 1166679 | warnings 1 (formulaWithoutValue)
chrome | XlsxReader | median 3411 ms
chrome | phase | open | 0.6 ms
chrome | phase | ZipReader.read (pure-Dart inflate) | 555.3 ms | N 43580479 bytes
chrome | phase | platform inflate | n/a
chrome | phase | first rows pass | 3399.6 ms
chrome | phase | second rows pass (shared strings cached) | 3304.5 ms
chrome | phase | mergesAt(0) after rows | 1480.5 ms
chrome | memory/N | 1.74 | largest sampled peak above baseline 75720540 bytes | N 43580479 bytes
chrome | input | 6981925 bytes | 1166679 cells
chrome | formatCell | median 2669.8 ms | 1166679 cells | 2288 ns/cell | warnings 0
chrome | input | long.docx 36524 bytes, 104 paragraphs | scaled file 5061552 bytes | word/document.xml 34981100 bytes XML
chrome | phase | open | 399.2 ms | peak JS heap before 359945918 | after 144858355 | peak JS heap 144858371 (was 359946554)
chrome | phase | load the body | 3836.3 ms | peak JS heap before 144864071 | after 426999119 | peak JS heap 426999135 (was 144864087)
chrome | body | 40810 blocks | 40040 paragraphs
chrome | phase | set the text of block 20405 | 0.4 ms | peak JS heap before 427043931 | after 427066335 | peak JS heap 427066351 (was 427044519)
chrome | phase | save | 2901.8 ms | peak JS heap before 427069295 | after 590519754 | peak JS heap 590519770 (was 427069311)
chrome | output | saved file 3828909 bytes
chrome | phase | reopen (and load the body) | 4072.6 ms | peak JS heap before 590529222 | after 1044427755 | peak JS heap 1044427771 (was 590529238)
chrome | read back | block 20405 | "Changed by the benchmark"
```
