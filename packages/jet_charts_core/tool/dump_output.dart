/// Prints what `layoutChart` gives for a fixed set of charts, so two versions
/// of the package can be compared.
///
/// ```bash
/// dart run tool/dump_output.dart
/// ```
///
/// The charts are `layoutFuzzCase` (`test/layout/support/chart_fuzz.dart`),
/// seeds 1 to 20 with 500 each; `goldenLayouts()` (`test/support/gallery.dart`);
/// and column, bar and line charts of 1 to 250 long and short category labels
/// at four widths, because the fuzz draws few categories. Each line starts
/// with its chart's name. A chart gives its primitives as the goldens have
/// them, the fonts of its texts, the plot area, the hidden labels, the
/// category bands and both value scales, or the type of the error thrown.
/// Places and sizes have two decimals. A scale's numbers are the data's, not
/// points, and may be far smaller, so they have ten significant digits.
///
/// `tool/release_compare.sh` at the repository's root runs the last release's
/// copy of this file with the old and the new `lib/` (decision 0031, point
/// 5). It imports the public library and test support only, so a refactor of
/// `lib/src/` does not stop it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:jet_charts_core/jet_charts_core.dart';

import '../test/layout/support/chart_fuzz.dart';
import '../test/support/gallery.dart';

Future<void> main() async {
  for (int seed = 1; seed <= 20; seed++) {
    for (int i = 0; i < 500; i++) {
      _dump('seed $seed case $i', () => layoutFuzzCase(seed, i).layout());
    }
    await stdout.flush();
  }
  try {
    for (final (String name, ChartLayout layout) in goldenLayouts()) {
      _dump('golden $name', () => layout);
    }
  } on Object catch (e) {
    stdout.writeln('goldens: threw ${e.runtimeType}');
  }
  for (final ChartKind kind in _kinds) {
    for (final bool long in <bool>[false, true]) {
      for (final int count in _counts) {
        for (final double width in _widths) {
          _dump(
            '${kind.name} of $count ${long ? 'long' : 'short'} labels, '
            'width ${width.toStringAsFixed(0)}',
            () => layoutChart(
              _labelled(kind, count, long: long),
              theme: ChartTheme.office,
              size: ChartSize(width, 250),
              measurer: const FixedWidthTextMeasurer(),
            ),
          );
        }
      }
    }
  }
  await stdout.flush();
}

const List<ChartKind> _kinds = <ChartKind>[
  ChartKind.column,
  ChartKind.bar,
  ChartKind.line,
];
const List<int> _counts = <int>[1, 2, 5, 12, 30, 60, 100, 250];
const List<double> _widths = <double>[120, 250, 400, 900];

/// A chart of one series over [count] categories.
Chart _labelled(ChartKind kind, int count, {required bool long}) => Chart(
  kind: kind,
  series: <ChartSeries>[
    ChartSeries(
      name: ChartData<String>(values: <String?>['Series']),
      categories: ChartData<Object>(
        values: <Object?>[
          for (int i = 1; i <= count; i++)
            long ? 'Category number $i of the list' : 'C$i',
        ],
      ),
      values: ChartData<double>(
        values: <double?>[for (int i = 0; i < count; i++) 10.0 + i * 37 % 90],
      ),
    ),
  ],
);

/// Prints the layout [lay] gives, every line after [name].
void _dump(String name, ChartLayout Function() lay) {
  final List<String> lines;
  try {
    final ChartLayout l = lay();
    lines = <String>[
      ...const LineSplitter().convert(primitivesToText(l.primitives)),
      'fonts ${(_fonts(l.primitives).toSet().toList()..sort()).join(', ')}',
      'plot ${_rect(l.plotArea)}',
      for (final ChartHiddenLabel h in l.hidden)
        'hidden ${h.id} ${jsonEncode(h.text)}',
      for (final (int i, ChartRect band) in l.categoryBands.indexed)
        'band $i ${_rect(band)}',
      'scale ${_scale(l.valueScale)}',
      'secondary ${_scale(l.secondaryValueScale)}',
    ];
  } on Object catch (e) {
    stdout.writeln('$name: threw ${e.runtimeType}');
    return;
  }
  stdout.write(lines.map((String line) => '$name: $line\n').join());
}

/// The font of each text of [primitives], which the goldens leave out.
Iterable<String> _fonts(List<ChartPrimitive> primitives) sync* {
  for (final ChartPrimitive p in primitives) {
    if (p is TextPrimitive) yield p.style.fontFamily;
    if (p is ClipPrimitive) yield* _fonts(p.children);
  }
}

String _rect(ChartRect? r) => r == null
    ? '-'
    : '${_n(r.left)},${_n(r.top)} ${_n(r.width)}x${_n(r.height)}';

String _n(double v) {
  final String s = v.toStringAsFixed(2);
  return s == '-0.00' ? '0.00' : s;
}

String _scale(ValueScale? s) => s == null
    ? '-'
    : <double>[
        s.min,
        s.max,
        s.majorUnit,
      ].map((double v) => (v == 0 ? 0.0 : v).toStringAsPrecision(10)).join(' ');
