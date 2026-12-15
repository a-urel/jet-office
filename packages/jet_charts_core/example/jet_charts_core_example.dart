// ignore_for_file: avoid_print
// Lays a column chart out and counts what there is to draw.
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
