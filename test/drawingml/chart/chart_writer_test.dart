import 'dart:convert';

import 'package:jet_charts_core/jet_charts_core.dart';
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/drawingml/chart/chart_writer.dart';
import 'package:jet_office/src/xml/xml_equivalence.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:test/test.dart';

import 'support/excel_charts.dart';

final ChartTheme _office = ChartTheme.office;

/// The one series of the owner's `chart_defaults.xlsx`.
ChartSeries _excelSeries() => ChartSeries(
  name: ChartData<String>(values: const <String?>[]),
  categories: ChartData<Object>(
    values: const <Object?>['A', 'B', 'C'],
    reference: r'Sayfa1!$A$1:$A$3',
  ),
  values: ChartData<double>(
    values: const <double?>[1, 2, 3],
    reference: r'Sayfa1!$B$1:$B$3',
  ),
);

Chart _chart(
  ChartKind kind, {
  ChartGrouping grouping = ChartGrouping.clustered,
  List<ChartSeries>? series,
  ChartLegend legend = const ChartLegend(visible: false),
  ChartTitle? title,
  ChartAxis categoryAxis = const ChartAxis(),
  ChartAxis valueAxis = const ChartAxis(gridLines: true),
  ChartDataLabels dataLabels = const ChartDataLabels(),
}) => Chart(
  kind: kind,
  grouping: grouping,
  series: series ?? <ChartSeries>[_excelSeries()],
  legend: legend,
  title: title,
  categoryAxis: categoryAxis,
  valueAxis: valueAxis,
  dataLabels: dataLabels,
);

DrawingChartWritten _write(Chart chart, {ChartTheme? theme}) =>
    writeDrawingChartSpace(DrawingChartSpace(chart: chart), theme ?? _office);

String _xml(DrawingChartWritten written) => utf8.decode(written.bytes);

/// Reads [xml] through and fails when it is not well formed.
void _expectWellFormed(String xml) {
  final XmlPullReader r = XmlPullReader(xml);
  while (r.next()) {}
}

int _count(String xml, String pattern) => pattern.allMatches(xml).length;

void main() {
  group("Excel's default charts", () {
    test("writes Excel's default column chart", () {
      final DrawingChartWritten written = writeDrawingChartSpace(
        DrawingChartSpace(
          chart: _chart(ChartKind.column),
          language: 'tr-TR',
          ids: const DrawingChartIds(
            categoryAxis: 1690013631,
            valueAxis: 1469245055,
            series: <String>['{00000000-8918-7940-9A01-4B67489FEBC8}'],
          ),
          autoTitle: true,
        ),
        _office,
      );
      expect(
        xmlDifference(written.bytes, utf8.encode(excelColumnChart)),
        isNull,
      );
      expect(written.issues, isEmpty);
      // Byte for byte, too: the writer spells the part as Excel does.
      expect(_xml(written), excelColumnChart);
    });

    test("writes Excel's default line chart", () {
      final DrawingChartWritten written = writeDrawingChartSpace(
        DrawingChartSpace(
          chart: _chart(ChartKind.line),
          language: 'tr-TR',
          ids: const DrawingChartIds(
            categoryAxis: 1689503039,
            valueAxis: 1689506623,
            series: <String>['{00000000-EC46-334E-9FAA-C735C7AD2695}'],
          ),
          autoTitle: true,
        ),
        _office,
      );
      expect(xmlDifference(written.bytes, utf8.encode(excelLineChart)), isNull);
      expect(written.issues, isEmpty);
      expect(_xml(written), excelLineChart);
    });
  });

  group('kinds and groupings', () {
    for (final ChartKind kind in <ChartKind>[
      ChartKind.column,
      ChartKind.bar,
      ChartKind.line,
      ChartKind.area,
    ]) {
      for (final ChartGrouping grouping in ChartGrouping.values) {
        test('${kind.name} ${grouping.name}', () {
          final String xml = _xml(_write(_chart(kind, grouping: grouping)));
          _expectWellFormed(xml);
          final bool bars = kind == ChartKind.column || kind == ChartKind.bar;
          final String group = switch (kind) {
            ChartKind.line => 'lineChart',
            ChartKind.area => 'areaChart',
            _ => 'barChart',
          };
          expect(xml, contains('<c:plotArea><c:layout/><c:$group>'));
          final String groupingName = switch (grouping) {
            ChartGrouping.clustered => bars ? 'clustered' : 'standard',
            ChartGrouping.stacked => 'stacked',
            ChartGrouping.percentStacked => 'percentStacked',
          };
          expect(xml, contains('<c:grouping val="$groupingName"/>'));
          if (bars) {
            final String dir = kind == ChartKind.bar ? 'bar' : 'col';
            expect(xml, contains('<c:barDir val="$dir"/>'));
            // chart_reference.xlsx: 219 and -27 for clustered columns, 182
            // and no overlap for clustered bars, 150 and 100 when stacked.
            final (String gap, String? overlap) = switch ((kind, grouping)) {
              (ChartKind.column, ChartGrouping.clustered) => ('219', '-27'),
              (ChartKind.bar, ChartGrouping.clustered) => ('182', null),
              _ => ('150', '100'),
            };
            expect(xml, contains('<c:gapWidth val="$gap"/>'));
            if (overlap == null) {
              expect(xml, isNot(contains('c:overlap')));
            } else {
              expect(xml, contains('<c:overlap val="$overlap"/>'));
            }
            expect(xml, contains('<c:invertIfNegative val="0"/>'));
          } else {
            expect(xml, isNot(contains('barDir')));
            expect(xml, isNot(contains('overlap')));
          }
          final (String cat, String val) = kind == ChartKind.bar
              ? ('l', 'b')
              : ('b', 'l');
          expect(
            RegExp(
              '<c:catAx>.*<c:axPos val="$cat"/>.*</c:catAx>'
              '<c:valAx>.*<c:axPos val="$val"/>.*</c:valAx>',
            ).hasMatch(xml),
            isTrue,
          );
          expect(xml.contains('<c:marker val="1"/>'), kind == ChartKind.line);
          expect(
            xml.contains('<c:crossBetween val="midCat"/>'),
            kind == ChartKind.area,
          );
          // An area chart and a stacked line show blanks as zero; an area's
          // category axis ticks outside; a percent stacked value axis shows
          // `0%` linked to the source (chart_reference.xlsx).
          final bool zero =
              kind == ChartKind.area ||
              (kind == ChartKind.line && grouping != ChartGrouping.clustered);
          expect(
            xml,
            contains('<c:dispBlanksAs val="${zero ? 'zero' : 'gap'}"/>'),
          );
          final String catAx = RegExp(
            '<c:catAx>.*</c:catAx>',
          ).firstMatch(xml)![0]!;
          final String valAx = RegExp(
            '<c:valAx>.*</c:valAx>',
          ).firstMatch(xml)![0]!;
          expect(
            catAx,
            contains(
              '<c:majorTickMark val="${kind == ChartKind.area ? 'out' : 'none'}"/>',
            ),
          );
          expect(valAx, contains('<c:majorTickMark val="none"/>'));
          expect(
            valAx,
            contains(
              '<c:numFmt formatCode="'
              '${grouping == ChartGrouping.percentStacked ? '0%' : 'General'}'
              '" sourceLinked="1"/>',
            ),
          );
        });
      }
    }
  });

  group('pies and doughnuts', () {
    Chart pie(ChartKind kind, {List<ChartSeries>? series}) =>
        _chart(kind, series: series, legend: const ChartLegend());

    test('a pie: varied colours, a slice point per value outlined in lt1, '
        'the first slice at 0, no axes', () {
      final String xml = _xml(_write(pie(ChartKind.pie)));
      _expectWellFormed(xml);
      expect(
        xml,
        contains('<c:plotArea><c:layout/><c:pieChart><c:varyColors val="1"/>'),
      );
      for (int i = 0; i < 3; i++) {
        expect(
          xml,
          contains(
            '<c:dPt><c:idx val="$i"/><c:bubble3D val="0"/><c:spPr>'
            '<a:solidFill><a:schemeClr val="accent${i + 1}"/></a:solidFill>'
            '<a:ln w="19050"><a:solidFill><a:schemeClr val="lt1"/>'
            '</a:solidFill></a:ln><a:effectLst/></c:spPr></c:dPt>',
          ),
        );
      }
      expect(
        xml,
        contains(
          '<c:showLeaderLines val="1"/></c:dLbls><c:firstSliceAng val="0"/>'
          '</c:pieChart><c:spPr>',
        ),
      );
      expect(xml, isNot(contains('c:axId')));
      expect(xml, isNot(contains('c:catAx')));
      expect(xml, isNot(contains('c:valAx')));
      expect(xml, isNot(contains('c:holeSize')));
      expect(xml, contains('<c:legendPos val="b"/>'));
    });

    test('a doughnut writes its hole size', () {
      final String xml = _xml(
        _write(
          Chart(
            kind: ChartKind.donut,
            series: <ChartSeries>[_excelSeries(), _excelSeries()],
            holeSizePercent: 50.4,
          ),
        ),
      );
      _expectWellFormed(xml);
      expect(xml, contains('<c:doughnutChart><c:varyColors val="1"/>'));
      expect(xml, contains('<c:firstSliceAng val="0"/><c:holeSize val="50"/>'));
      expect(_count(xml, '<c:dPt>'), 6);
    });

    test('a point colour of its own replaces the slice\'s accent', () {
      final String xml = _xml(
        _write(
          pie(
            ChartKind.pie,
            series: <ChartSeries>[
              _excelSeries().copyWith(
                pointColors: <ChartColor?>[null, ChartColor.rgb(0x123456)],
              ),
            ],
          ),
        ),
      );
      expect(xml, contains('<a:schemeClr val="accent1"/>'));
      expect(xml, contains('<a:srgbClr val="123456"/>'));
      expect(xml, isNot(contains('<a:schemeClr val="accent2"/>')));
      expect(xml, contains('<a:schemeClr val="accent3"/>'));
    });

    test('an app theme with fixed colours writes a:srgbClr per slice', () {
      final ChartTheme app = _office.copyWith(
        exportColors: ChartExportColors.fixed,
      );
      final String xml = _xml(_write(pie(ChartKind.pie), theme: app));
      expect(xml, isNot(contains('schemeClr')));
      for (final String rgb in <String>['156082', 'E97132', '196B24']) {
        expect(
          xml,
          contains(
            '<a:solidFill><a:srgbClr val="$rgb"/></a:solidFill>'
            '<a:ln w="19050"><a:solidFill><a:srgbClr val="FFFFFF"/>',
          ),
        );
      }
    });

    test('a pie\'s labels: best fit, leader lines, in the series and the '
        'group', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.pie,
            dataLabels: const ChartDataLabels(visible: true, showPercent: true),
          ),
        ),
      );
      _expectWellFormed(xml);
      expect(_count(xml, '<c:dLblPos val="bestFit"/>'), 2);
      expect(_count(xml, '<c:showVal val="1"/>'), 2);
      expect(_count(xml, '<c:showPercent val="1"/>'), 2);
      expect(_count(xml, '<c:showLeaderLines val="1"/>'), 2);
      expect(
        xml,
        contains(
          '<c:showLeaderLines val="1"/><c:leaderLines><c:spPr>'
          '<a:ln w="9525" cap="flat" cmpd="sng" algn="ctr"><a:solidFill>'
          '<a:schemeClr val="tx1"><a:lumMod val="35000"/>'
          '<a:lumOff val="65000"/></a:schemeClr></a:solidFill><a:round/>'
          '</a:ln><a:effectLst/></c:spPr></c:leaderLines><c:extLst>'
          '<c:ext uri="{CE6537A1-D6FC-4f65-9D91-7224C49458BB}" '
          'xmlns:c15="http://schemas.microsoft.com/office/drawing/2012/chart"/>'
          '</c:extLst></c:dLbls><c:cat>',
        ),
      );
    });

    test('a doughnut\'s labels take no position', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.donut,
            dataLabels: const ChartDataLabels(visible: true),
          ),
        ),
      );
      expect(xml, isNot(contains('c:dLblPos')));
      expect(_count(xml, '<c:showVal val="1"/>'), 2);
    });

    test('a slice border of 0 is no line', () {
      final String xml = _xml(
        _write(
          pie(ChartKind.pie),
          theme: _office.copyWith(sliceBorderWidth: 0),
        ),
      );
      expect(xml, isNot(contains('w="19050"')));
      expect(
        xml,
        contains(
          '<a:schemeClr val="accent1"/></a:solidFill><a:ln><a:noFill/>'
          '</a:ln>',
        ),
      );
    });

    test('a donut with centre text is an ArgumentError', () {
      expect(
        () => _write(
          Chart(
            kind: ChartKind.donut,
            series: <ChartSeries>[_excelSeries()],
            centerText: 'Total',
          ),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.name,
            'name',
            'chart.centerText',
          ),
        ),
      );
    });

    test('a pie series on the secondary axis is an ArgumentError', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.pie,
        ChartKind.donut,
      ]) {
        expect(
          () => _write(
            _chart(
              kind,
              series: <ChartSeries>[
                _excelSeries().copyWith(axis: ChartAxisBinding.secondary),
              ],
            ),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => e.name,
              'name',
              'chart.series[0].axis',
            ),
          ),
          reason: kind.name,
        );
      }
    });
  });

  group('scatter charts', () {
    /// A scatter series whose x values are [xs], by reference.
    ChartSeries scatterSeries(List<Object?> xs, {String? name}) => ChartSeries(
      name: ChartData<String>(
        values: name == null ? const <String?>[] : <String?>[name],
        reference: name == null ? null : r'Sayfa1!$B$1',
      ),
      categories: ChartData<Object>(values: xs, reference: r'Sayfa1!$A$2:$A$4'),
      values: ChartData<double>(
        values: const <double?>[12, 18, -4],
        reference: r'Sayfa1!$B$2:$B$4',
      ),
    );

    Chart scatter(List<Object?> xs, {ChartAxis? categoryAxis}) => _chart(
      ChartKind.scatter,
      series: <ChartSeries>[scatterSeries(xs, name: 'Satış')],
      categoryAxis: categoryAxis ?? const ChartAxis(gridLines: true),
      legend: const ChartLegend(),
    );

    test('markers only: lineMarker, a 3 pt line without fill, circle '
        'markers, x and y values', () {
      final String xml = _xml(_write(scatter(const <Object?>['A', 'B', 'C'])));
      _expectWellFormed(xml);
      expect(
        xml,
        contains(
          '<c:plotArea><c:layout/><c:scatterChart>'
          '<c:scatterStyle val="lineMarker"/><c:varyColors val="0"/><c:ser>',
        ),
      );
      expect(
        xml,
        contains(
          '<c:spPr><a:ln w="38100" cap="rnd"><a:noFill/><a:round/></a:ln>'
          '<a:effectLst/></c:spPr><c:marker><c:symbol val="circle"/>'
          '<c:size val="5"/><c:spPr><a:solidFill>'
          '<a:schemeClr val="accent1"/></a:solidFill><a:ln w="9525">'
          '<a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:ln>'
          '<a:effectLst/></c:spPr></c:marker><c:xVal><c:strRef>'
          r'<c:f>Sayfa1!$A$2:$A$4</c:f>',
        ),
      );
      expect(
        xml,
        contains(r'</c:xVal><c:yVal><c:numRef><c:f>Sayfa1!$B$2:$B$4</c:f>'),
      );
      expect(xml, contains('</c:yVal><c:smooth val="0"/>'));
      expect(xml, isNot(contains('<c:cat>')));
      expect(xml, isNot(contains('<c:val>')));
      expect(xml, isNot(contains('c:catAx')));
      expect(
        xml,
        contains(
          '<c:axId val="500000001"/><c:axId val="500000002"/>'
          '</c:scatterChart>',
        ),
      );
    });

    test('two value axes: x at the bottom without a number format, both '
        'crossing midCat with BFBFBF axis lines', () {
      final String xml = _xml(_write(scatter(const <Object?>['A', 'B', 'C'])));
      final List<String> axes = RegExp(
        '<c:valAx>.*?</c:valAx>',
      ).allMatches(xml).map((RegExpMatch m) => m[0]!).toList();
      expect(axes, hasLength(2));
      expect(
        axes.first,
        startsWith(
          '<c:valAx><c:axId val="500000001"/><c:scaling>'
          '<c:orientation val="minMax"/></c:scaling><c:delete val="0"/>'
          '<c:axPos val="b"/><c:majorGridlines>',
        ),
      );
      expect(axes.first, isNot(contains('c:numFmt')));
      expect(axes.first, contains('<c:crossAx val="500000002"/>'));
      expect(
        axes.last,
        startsWith(
          '<c:valAx><c:axId val="500000002"/><c:scaling>'
          '<c:orientation val="minMax"/></c:scaling><c:delete val="0"/>'
          '<c:axPos val="l"/><c:majorGridlines>',
        ),
      );
      expect(
        axes.last,
        contains('<c:numFmt formatCode="General" sourceLinked="1"/>'),
      );
      expect(axes.last, contains('<c:crossAx val="500000001"/>'));
      for (final String axis in axes) {
        expect(
          axis,
          contains(
            '<c:majorTickMark val="none"/><c:minorTickMark val="none"/>'
            '<c:tickLblPos val="nextTo"/><c:spPr><a:noFill/>'
            '<a:ln w="9525" cap="flat" cmpd="sng" algn="ctr"><a:solidFill>'
            '<a:schemeClr val="tx1"><a:lumMod val="25000"/>'
            '<a:lumOff val="75000"/></a:schemeClr></a:solidFill><a:round/>'
            '</a:ln><a:effectLst/></c:spPr><c:txPr>',
          ),
        );
        expect(
          axis,
          endsWith(
            '<c:crosses val="autoZero"/><c:crossBetween val="midCat"/>'
            '</c:valAx>',
          ),
        );
      }
    });

    test('the x axis has grid lines only when the category axis has', () {
      final String xml = _xml(
        _write(
          scatter(const <Object?>[
            'A',
            'B',
            'C',
          ], categoryAxis: const ChartAxis()),
        ),
      );
      final List<String> axes = RegExp(
        '<c:valAx>.*?</c:valAx>',
      ).allMatches(xml).map((RegExpMatch m) => m[0]!).toList();
      expect(axes.first, isNot(contains('c:majorGridlines')));
      expect(axes.last, contains('c:majorGridlines'));
    });

    test('numeric x values write c:xVal/c:numRef', () {
      final String xml = _xml(_write(scatter(const <Object?>[1.5, 2, 4])));
      _expectWellFormed(xml);
      expect(
        xml,
        contains(
          r'<c:xVal><c:numRef><c:f>Sayfa1!$A$2:$A$4</c:f><c:numCache>'
          '<c:formatCode>General</c:formatCode><c:ptCount val="3"/>'
          '<c:pt idx="0"><c:v>1.5</c:v></c:pt>'
          '<c:pt idx="1"><c:v>2</c:v></c:pt>'
          '<c:pt idx="2"><c:v>4</c:v></c:pt></c:numCache></c:numRef>'
          '</c:xVal>',
        ),
      );
    });

    test('numeric x values give the x axis Excel\'s linked General format '
        '(the owner\'s E3 chart 2); text x values give it none', () {
      String xAxis(List<Object?> xs) => RegExp(
        '<c:valAx>.*?</c:valAx>',
      ).firstMatch(_xml(_write(scatter(xs))))![0]!;
      expect(
        xAxis(const <Object?>[1.5, 2, 4]),
        contains(
          '</c:majorGridlines><c:numFmt formatCode="General" '
          'sourceLinked="1"/><c:majorTickMark val="none"/>',
        ),
      );
      expect(
        xAxis(<Object?>[DateTime.utc(2026), DateTime.utc(2026, 2), null]),
        contains('<c:numFmt formatCode="General" sourceLinked="1"/>'),
      );
      expect(xAxis(const <Object?>['A', 'B', 'C']), isNot(contains('numFmt')));
    });

    test('a scatter series of kind line is an ArgumentError', () {
      expect(
        () => _write(
          _chart(
            ChartKind.scatter,
            series: <ChartSeries>[
              _excelSeries().copyWith(kind: ChartKind.line),
            ],
          ),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.name,
            'name',
            'chart.series[0].kind',
          ),
        ),
      );
      // Its own kind is allowed.
      expect(
        _write(
          _chart(
            ChartKind.scatter,
            series: <ChartSeries>[
              _excelSeries().copyWith(kind: ChartKind.scatter),
            ],
          ),
        ).bytes,
        isNotEmpty,
      );
    });

    test("a scatter chart's labels are a line's without the leader line "
        'extension, which the Open XML SDK refuses outside a bar, line or '
        'area group', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.scatter,
            dataLabels: const ChartDataLabels(visible: true),
          ),
        ),
      );
      _expectWellFormed(xml);
      expect(
        xml,
        contains(
          '<c:showBubbleSize val="0"/><c:showLeaderLines val="0"/>'
          '</c:dLbls><c:xVal>',
        ),
      );
      expect(xml, isNot(contains('c15:')));
      // No position, so Excel draws its default, right of the marker (E4), as
      // the layout does.
      expect(xml, isNot(contains('c:dLblPos')));
    });

    test("in a combination only a line's labels name a position, above", () {
      final String xml = _xml(
        _write(
          Chart(
            kind: ChartKind.combination,
            series: <ChartSeries>[
              _excelSeries().copyWith(kind: ChartKind.column),
              _excelSeries().copyWith(kind: ChartKind.area),
              _excelSeries().copyWith(kind: ChartKind.line),
              _excelSeries().copyWith(
                kind: ChartKind.line,
                axis: ChartAxisBinding.secondary,
              ),
            ],
            secondaryValueAxis: const ChartAxis(),
            dataLabels: const ChartDataLabels(visible: true),
          ),
        ),
      );
      _expectWellFormed(xml);
      int lines = 0;
      for (final Match g in RegExp(
        r'<c:(bar|line|area)Chart>.*?</c:\1Chart>',
      ).allMatches(xml)) {
        final int series = _count(g[0]!, '<c:ser>');
        final bool line = g[1] == 'line';
        lines += line ? series : 0;
        expect(_count(g[0]!, 'c:dLblPos'), line ? series : 0, reason: g[1]);
      }
      expect(lines, 2);
      expect(_count(xml, '<c:dLblPos val="t"/>'), 2);
    });

    test('a smoothed series still writes c:smooth 0: a scatter draws no '
        'line', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.scatter,
            series: <ChartSeries>[_excelSeries().copyWith(smooth: true)],
          ),
        ),
      );
      expect(xml, contains('<c:smooth val="0"/>'));
      expect(xml, isNot(contains('<c:smooth val="1"/>')));
    });
  });

  group('colours', () {
    test('an app theme writes no schemeClr and no theme font', () {
      final ChartTheme app = _office.copyWith(
        exportColors: ChartExportColors.fixed,
      );
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            title: const ChartTitle(text: 'Satışlar'),
            legend: const ChartLegend(),
            dataLabels: const ChartDataLabels(visible: true),
          ),
          theme: app,
        ),
      );
      _expectWellFormed(xml);
      expect(xml, isNot(contains('schemeClr')));
      expect(xml, isNot(contains('+mn-')));
      expect(xml, contains('<a:srgbClr val="156082"/>'));
      expect(xml, contains('<a:latin typeface="Aptos Narrow"/>'));
    });

    test('series 7 of the Office theme writes accent 1 at lumMod 0.6', () {
      final List<ChartSeries> series = <ChartSeries>[
        for (int i = 0; i < 7; i++) _excelSeries(),
      ];
      final String xml = _xml(_write(_chart(ChartKind.column, series: series)));
      final ChartColor seventh = _office.colorOf(series[6], 6);
      expect(seventh.slot, ChartSchemeColor.accent1);
      expect(
        xml,
        contains(
          '<c:idx val="6"/><c:order val="6"/><c:spPr><a:solidFill>'
          '<a:schemeClr val="accent1"><a:lumMod val="60000"/>'
          '</a:schemeClr></a:solidFill>',
        ),
      );
      expect(xml, contains('<a:schemeClr val="accent6"/>'));
    });

    test('a series colour and a semantic key win over the palette', () {
      final ChartTheme theme = _office.copyWith(
        semantic: <String, ChartColor>{'income': ChartColor.rgb(0x00FF00)},
      );
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(color: ChartColor.rgb(0xFF0000)),
              _excelSeries().copyWith(colorKey: 'income'),
            ],
          ),
          theme: theme,
        ),
      );
      expect(xml, contains('<a:srgbClr val="FF0000"/>'));
      expect(xml, contains('<a:srgbClr val="00FF00"/>'));
      expect(xml, isNot(contains('accent1')));
    });
  });

  group('markers', () {
    const String circle =
        '<c:marker><c:symbol val="circle"/><c:size val="5"/><c:spPr>';
    const String none = '<c:marker><c:symbol val="none"/></c:marker>';

    test('a line series has a circle marker when the theme has markers', () {
      final String xml = _xml(_write(_chart(ChartKind.line)));
      expect(_count(xml, circle), 1);
      expect(xml, isNot(contains(none)));
    });

    test('a line series has no marker when the theme has none', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.line,
            series: <ChartSeries>[_excelSeries(), _excelSeries()],
          ),
          theme: _office.copyWith(lineMarkers: false),
        ),
      );
      _expectWellFormed(xml);
      // Excel's "Line" without markers: the symbol none, and no size or
      // shape properties. A lone point gets no marker either (Excel cannot
      // mark single points of a series).
      expect(_count(xml, none), 2);
      expect(xml, isNot(contains('<c:symbol val="circle"/>')));
      expect(xml, isNot(contains('<c:size ')));
      expect(xml, contains('<c:marker val="1"/>'));
    });

    test('other kinds have no series marker either way', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.column,
        ChartKind.bar,
        ChartKind.area,
      ]) {
        final String xml = _xml(
          _write(_chart(kind), theme: _office.copyWith(lineMarkers: false)),
        );
        expect(xml, isNot(contains('<c:marker>')), reason: kind.name);
      }
    });
  });

  group('data', () {
    test('literal data writes strLit and numLit', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(values: const <String?>['Gelir']),
                categories: ChartData<Object>(
                  values: const <Object?>['x', 'y'],
                ),
                values: ChartData<double>(values: const <double?>[1.5, 2]),
                formatCode: '#,##0.00',
              ),
            ],
          ),
        ),
      );
      _expectWellFormed(xml);
      expect(xml, contains('<c:tx><c:v>Gelir</c:v></c:tx>'));
      expect(
        xml,
        contains(
          '<c:cat><c:strLit><c:ptCount val="2"/><c:pt idx="0"><c:v>x</c:v>'
          '</c:pt><c:pt idx="1"><c:v>y</c:v></c:pt></c:strLit></c:cat>',
        ),
      );
      expect(
        xml,
        contains(
          '<c:val><c:numLit><c:formatCode>#,##0.00</c:formatCode>'
          '<c:ptCount val="2"/><c:pt idx="0"><c:v>1.5</c:v></c:pt>'
          '<c:pt idx="1"><c:v>2</c:v></c:pt></c:numLit></c:val>',
        ),
      );
    });

    test('a referenced name writes strRef with a one-point cache', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(
                name: ChartData<String>(
                  values: const <String?>['Gelir'],
                  reference: r'Sayfa1!$B$1',
                ),
              ),
            ],
          ),
        ),
      );
      expect(
        xml,
        contains(
          r'<c:tx><c:strRef><c:f>Sayfa1!$B$1</c:f><c:strCache>'
          '<c:ptCount val="1"/><c:pt idx="0"><c:v>Gelir</c:v></c:pt>'
          '</c:strCache></c:strRef></c:tx>',
        ),
      );
    });

    test('date categories write serials in m/d/yyyy', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.line,
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(values: const <String?>[]),
                categories: ChartData<Object>(
                  values: <Object?>[DateTime(2026, 1, 1), DateTime(2026, 1, 2)],
                ),
                values: ChartData<double>(values: const <double?>[1, 2]),
              ),
            ],
          ),
        ),
      );
      expect(
        xml,
        contains(
          '<c:cat><c:numLit><c:formatCode>m/d/yyyy</c:formatCode>'
          '<c:ptCount val="2"/><c:pt idx="0"><c:v>46023</c:v></c:pt>'
          '<c:pt idx="1"><c:v>46024</c:v></c:pt></c:numLit></c:cat>',
        ),
      );
    });

    test('date categories write 1904 serials with date1904', () {
      final Chart chart = _chart(
        ChartKind.line,
        series: <ChartSeries>[
          ChartSeries(
            name: ChartData<String>(values: const <String?>[]),
            categories: ChartData<Object>(
              values: <Object?>[DateTime(2026, 1, 1), DateTime(2026, 1, 2)],
            ),
            values: ChartData<double>(values: const <double?>[1, 2]),
          ),
        ],
      );
      final String xml = _xml(
        writeDrawingChartSpace(
          DrawingChartSpace(chart: chart),
          _office,
          date1904: true,
        ),
      );
      expect(xml, contains('<c:v>44561</c:v>'));
      expect(xml, contains('<c:v>44562</c:v>'));
      expect(xml, isNot(contains('<c:v>46023</c:v>')));
    });

    test("date categories take the category axis' format", () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.line,
            categoryAxis: const ChartAxis(formatCode: 'dd.mm.yyyy'),
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(values: const <String?>[]),
                categories: ChartData<Object>(
                  values: <Object?>[DateTime(2026, 1, 1)],
                  reference: r'Sayfa1!$A$2',
                ),
                values: ChartData<double>(values: const <double?>[1]),
              ),
            ],
          ),
        ),
      );
      expect(
        xml,
        contains(
          r'<c:cat><c:numRef><c:f>Sayfa1!$A$2</c:f><c:numCache>'
          '<c:formatCode>dd.mm.yyyy</c:formatCode>',
        ),
      );
      expect(
        xml,
        contains('<c:numFmt formatCode="dd.mm.yyyy" sourceLinked="0"/>'),
      );
    });

    test('number categories write num, mixed ones str', () {
      ChartSeries series(List<Object?> categories) => ChartSeries(
        name: ChartData<String>(values: const <String?>[]),
        categories: ChartData<Object>(values: categories),
        values: ChartData<double>(values: const <double?>[1, 2]),
      );
      final String numbers = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              series(<Object?>[2025, 2026.5]),
            ],
          ),
        ),
      );
      expect(
        numbers,
        contains(
          '<c:cat><c:numLit><c:formatCode>General</c:formatCode>'
          '<c:ptCount val="2"/><c:pt idx="0"><c:v>2025</c:v></c:pt>'
          '<c:pt idx="1"><c:v>2026.5</c:v></c:pt></c:numLit></c:cat>',
        ),
      );
      final String mixed = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              series(<Object?>[2025, 'b']),
            ],
          ),
        ),
      );
      expect(mixed, contains('<c:pt idx="0"><c:v>2025</c:v></c:pt>'));
      expect(mixed, contains('<c:strLit>'));
    });
  });

  group('titles, axes, legend and labels', () {
    test('no title writes autoTitleDeleted 1 and no c:title', () {
      final String xml = _xml(_write(_chart(ChartKind.column)));
      expect(xml, contains('<c:chart><c:autoTitleDeleted val="1"/>'));
      expect(xml, isNot(contains('<c:title>')));
    });

    test('a title writes c:tx rich and ignores autoTitle', () {
      final DrawingChartWritten written = writeDrawingChartSpace(
        DrawingChartSpace(
          chart: _chart(
            ChartKind.column,
            title: const ChartTitle(text: 'Satışlar'),
          ),
          autoTitle: true,
        ),
        _office,
      );
      final String xml = _xml(written);
      expect(
        xml,
        contains(
          '<c:chart><c:title><c:tx><c:rich><a:bodyPr rot="0" '
          'spcFirstLastPara="1"',
        ),
      );
      expect(xml, contains('<a:t>Satışlar</a:t>'));
      expect(
        xml,
        contains(
          '</c:rich></c:tx><c:overlay val="0"/><c:spPr><a:noFill/>'
          '<a:ln><a:noFill/></a:ln><a:effectLst/></c:spPr><c:txPr>',
        ),
      );
      expect(xml, contains('</c:title><c:autoTitleDeleted val="0"/>'));
    });

    test('axis values write delete, grid lines, format and scaling', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            categoryAxis: const ChartAxis(
              visible: false,
              gridLines: true,
              title: 'Ay',
            ),
            valueAxis: const ChartAxis(
              min: 0,
              max: 100,
              majorUnit: 25,
              formatCode: '0%',
            ),
          ),
        ),
      );
      _expectWellFormed(xml);
      final String cat = RegExp('<c:catAx>.*</c:catAx>').firstMatch(xml)![0]!;
      final String val = RegExp('<c:valAx>.*</c:valAx>').firstMatch(xml)![0]!;
      expect(cat, contains('<c:delete val="1"/>'));
      expect(cat, contains('<c:majorGridlines>'));
      expect(cat, contains('<a:t>Ay</a:t>'));
      expect(cat, contains('</c:majorGridlines><c:title><c:tx><c:rich>'));
      expect(
        cat,
        contains('<c:numFmt formatCode="General" sourceLinked="1"/>'),
      );
      expect(val, isNot(contains('<c:majorGridlines>')));
      expect(val, contains('<c:delete val="0"/>'));
      expect(
        val,
        contains(
          '<c:scaling><c:orientation val="minMax"/><c:max val="100"/>'
          '<c:min val="0"/></c:scaling>',
        ),
      );
      expect(val, contains('<c:numFmt formatCode="0%" sourceLinked="0"/>'));
      expect(
        val,
        contains('<c:crossBetween val="between"/><c:majorUnit val="25"/>'),
      );
    });

    test('a visible legend writes legendPos and Excel blocks', () {
      for (final (ChartLegendPosition position, String code)
          in <(ChartLegendPosition, String)>[
            (ChartLegendPosition.bottom, 'b'),
            (ChartLegendPosition.top, 't'),
            (ChartLegendPosition.left, 'l'),
            (ChartLegendPosition.right, 'r'),
          ]) {
        final String xml = _xml(
          _write(
            _chart(ChartKind.column, legend: ChartLegend(position: position)),
          ),
        );
        expect(
          xml,
          contains(
            '</c:plotArea><c:legend><c:legendPos val="$code"/>'
            '<c:overlay val="0"/><c:spPr><a:noFill/><a:ln><a:noFill/></a:ln>'
            '<a:effectLst/></c:spPr><c:txPr><a:bodyPr rot="0" ',
          ),
        );
        expect(xml, contains('</c:legend><c:plotVisOnly val="1"/>'));
      }
    });

    test('a hidden legend writes no element', () {
      final String xml = _xml(_write(_chart(ChartKind.column)));
      expect(xml, isNot(contains('<c:legend>')));
    });

    test('visible data labels are each series\' own dLbls', () {
      // chart_reference.xlsx, charts 20 and 21: the group's flags stay off,
      // each series has the format, the shape, the text, showVal 1, no
      // position and Excel's leader lines.
      for (final (ChartKind kind, ChartGrouping grouping)
          in <(ChartKind, ChartGrouping)>[
            (ChartKind.column, ChartGrouping.clustered),
            (ChartKind.bar, ChartGrouping.stacked),
            (ChartKind.column, ChartGrouping.percentStacked),
            (ChartKind.line, ChartGrouping.clustered),
            (ChartKind.area, ChartGrouping.stacked),
          ]) {
        final String xml = _xml(
          _write(
            _chart(
              kind,
              grouping: grouping,
              dataLabels: const ChartDataLabels(
                visible: true,
                formatCode: '#,##0',
              ),
            ),
          ),
        );
        _expectWellFormed(xml);
        final String group = RegExp(
          '</c:ser><c:dLbls>.*?</c:dLbls>',
        ).firstMatch(xml)![0]!;
        expect(
          group,
          '</c:ser><c:dLbls><c:showLegendKey val="0"/><c:showVal val="0"/>'
          '<c:showCatName val="0"/><c:showSerName val="0"/>'
          '<c:showPercent val="0"/><c:showBubbleSize val="0"/></c:dLbls>',
          reason: '$kind $grouping',
        );
        final List<String> series = <String>[
          for (final Match m in RegExp('<c:ser>.*?</c:ser>').allMatches(xml))
            m[0]!,
        ];
        expect(series, isNotEmpty);
        for (final String s in series) {
          final String labels = RegExp(
            '<c:dLbls>.*?</c:dLbls>',
          ).firstMatch(s)![0]!;
          expect(
            labels,
            startsWith(
              '<c:dLbls><c:numFmt formatCode="#,##0" sourceLinked="0"/>'
              '<c:spPr><a:noFill/><a:ln><a:noFill/></a:ln><a:effectLst/>'
              '</c:spPr><c:txPr><a:bodyPr rot="0" spcFirstLastPara="1" '
              'vertOverflow="ellipsis" vert="horz" wrap="square" lIns="38100"',
            ),
          );
          // A line's labels are named above, where the app draws them (the
          // owner's ruling, 2026-12-15); the other kinds take Excel's
          // default.
          expect(
            labels,
            contains(
              kind == ChartKind.line
                  ? '</c:txPr><c:dLblPos val="t"/><c:showLegendKey val="0"/>'
                  : '</c:txPr><c:showLegendKey val="0"/>',
            ),
          );
          expect(
            labels,
            contains(
              '<c:showLegendKey val="0"/><c:showVal val="1"/>'
              '<c:showCatName val="0"/><c:showSerName val="0"/>'
              '<c:showPercent val="0"/><c:showBubbleSize val="0"/>'
              '<c:showLeaderLines val="0"/><c:extLst>',
            ),
          );
          expect(labels, contains('<c15:showLeaderLines val="1"/>'));
          expect(s.indexOf('<c:dLbls>'), lessThan(s.indexOf('<c:cat>')));
        }
      }
    });

    test('a hidden axis has no shape and no labels block', () {
      // chart_reference.xlsx, chart 22: the deleted value axis has no
      // `c:spPr` and no `c:txPr`.
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            valueAxis: const ChartAxis(visible: false, gridLines: false),
          ),
        ),
      );
      final String valAx = RegExp('<c:valAx>.*</c:valAx>').firstMatch(xml)![0]!;
      expect(valAx, contains('<c:delete val="1"/>'));
      expect(valAx, isNot(contains('<c:spPr>')));
      expect(valAx, isNot(contains('<c:txPr>')));
    });

    test('data labels without a format write no numFmt', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            dataLabels: const ChartDataLabels(visible: true),
          ),
        ),
      );
      expect(xml, contains('<c:dLbls><c:spPr>'));
    });
  });

  group('Review Focus', () {
    test('no series writes a well-formed part', () {
      final DrawingChartWritten written = _write(
        _chart(ChartKind.column, series: const <ChartSeries>[]),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      expect(xml, isNot(contains('<c:ser>')));
      expect(xml, contains('<c:varyColors val="0"/><c:dLbls>'));
      expect(written.issues, isEmpty);
    });

    test('empty values write ptCount 0', () {
      final DrawingChartWritten written = _write(
        _chart(
          ChartKind.line,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: const <String?>[]),
              categories: ChartData<Object>(values: const <Object?>[]),
              values: ChartData<double>(values: const <double?>[]),
            ),
          ],
        ),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      expect(
        xml,
        contains(
          '<c:val><c:numLit><c:formatCode>General</c:formatCode>'
          '<c:ptCount val="0"/></c:numLit></c:val>',
        ),
      );
      expect(xml, isNot(contains('<c:cat>')));
      expect(written.issues, isEmpty);
    });

    test('null, NaN and infinite values have no point', () {
      final DrawingChartWritten written = _write(
        _chart(
          ChartKind.column,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: const <String?>[]),
              categories: ChartData<Object>(values: const <Object?>[]),
              values: ChartData<double>(
                values: const <double?>[null, double.nan, 1, double.infinity],
              ),
            ),
          ],
        ),
      );
      final String xml = _xml(written);
      expect(
        xml,
        contains(
          '<c:ptCount val="4"/><c:pt idx="2"><c:v>1</c:v></c:pt></c:numLit>',
        ),
      );
      expect(_count(xml, '<c:pt '), 1);
      expect(written.issues, <DrawingChartIssue>[
        DrawingChartIssue.nonFiniteValue,
      ]);
    });

    test('references pass through unchanged', () {
      const List<String> references = <String>[
        r"'O''Brien'!$A$1:$A$3",
        '[0]!Tutarlar',
        r'Sheet1!$B$2:$B$5,Sheet1!$D$2',
      ];
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(
                  values: const <String?>['n'],
                  reference: references[0],
                ),
                categories: ChartData<Object>(
                  values: const <Object?>['a'],
                  reference: references[1],
                ),
                values: ChartData<double>(
                  values: const <double?>[1],
                  reference: references[2],
                ),
              ),
            ],
          ),
        ),
      );
      final XmlPullReader r = XmlPullReader(xml);
      final List<String> read = <String>[];
      while (r.next()) {
        if (r.eventType == XmlEventType.startElement && r.localName == 'f') {
          r.next();
          read.add(r.text);
        }
      }
      expect(read, references);
    });

    test('a title with markup, a line break, an emoji and a control '
        'character', () {
      final DrawingChartWritten written = _write(
        _chart(
          ChartKind.column,
          title: const ChartTitle(text: 'a<b & "c"\n😀\u0001'),
        ),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      final String title = RegExp(
        '<c:title>.*?</c:title>',
      ).firstMatch(xml)![0]!;
      expect(_count(title, '<a:p>'), 3); // two in c:rich, one in c:txPr
      expect(title, contains('<a:t>a&lt;b &amp; "c"</a:t>'));
      expect(title, contains('<a:t>😀</a:t>'));
      expect(xml, isNot(contains('\u0001')));
      expect(written.issues, <DrawingChartIssue>[
        DrawingChartIssue.invalidCharacter,
      ]);
    });

    test('invalid characters in data are dropped and reported once', () {
      final DrawingChartWritten written = _write(
        _chart(
          ChartKind.column,
          series: <ChartSeries>[
            ChartSeries(
              name: ChartData<String>(values: const <String?>['n\u0002']),
              categories: ChartData<Object>(
                values: const <Object?>['a\u0000', 'b￿'],
              ),
              values: ChartData<double>(values: const <double?>[1, 2]),
            ),
          ],
        ),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      expect(xml, contains('<c:v>a</c:v>'));
      expect(xml, contains('<c:v>b</c:v>'));
      expect(xml, contains('<c:tx><c:v>n</c:v></c:tx>'));
      expect(written.issues, <DrawingChartIssue>[
        DrawingChartIssue.invalidCharacter,
      ]);
    });

    test('invalid characters in format codes are dropped and reported', () {
      final DrawingChartWritten written = _write(
        _chart(
          ChartKind.column,
          categoryAxis: const ChartAxis(formatCode: 'dd\u0001.mm.yyyy'),
          valueAxis: const ChartAxis(formatCode: '0\u0002%'),
          dataLabels: const ChartDataLabels(
            visible: true,
            formatCode: '#\u0003,##0',
          ),
          series: <ChartSeries>[
            _excelSeries().copyWith(
              formatCode: '0.0\u0004',
              categories: ChartData<Object>(
                values: <Object?>[DateTime(2026, 1, 1)],
              ),
            ),
          ],
        ),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      expect(xml, contains('<c:formatCode>dd.mm.yyyy</c:formatCode>'));
      expect(xml, contains('<c:formatCode>0.0</c:formatCode>'));
      expect(xml, contains('formatCode="dd.mm.yyyy"'));
      expect(xml, contains('formatCode="0%"'));
      expect(xml, contains('formatCode="#,##0"'));
      expect(xml, isNot(matches(RegExp('[\u0001-\u0004]'))));
      expect(written.issues, <DrawingChartIssue>[
        DrawingChartIssue.invalidCharacter,
      ]);
    });

    test('a series past the ids has no c:extLst', () {
      final DrawingChartWritten written = writeDrawingChartSpace(
        DrawingChartSpace(
          chart: _chart(
            ChartKind.column,
            series: <ChartSeries>[_excelSeries(), _excelSeries()],
          ),
          ids: const DrawingChartIds(
            series: <String>['{00000000-0000-0000-0000-00000000000A}'],
          ),
        ),
        _office,
      );
      final String xml = _xml(written);
      expect(_count(xml, '<c16:uniqueId '), 1);
      expect(
        xml,
        contains(
          '<c16:uniqueId val="{00000000-0000-0000-0000-00000000000A}"/>',
        ),
      );
      expect(xml, contains('<c:axId val="500000001"/>'));
      expect(xml, contains('<c:axId val="500000002"/>'));
    });

    test('writes 10,000 points', () {
      ChartSeries long(int n) => ChartSeries(
        name: ChartData<String>(values: const <String?>[]),
        categories: ChartData<Object>(
          values: <Object?>[for (int i = 0; i < n; i++) 'c$i'],
        ),
        values: ChartData<double>(
          values: <double?>[for (int i = 0; i < n; i++) i * 0.5],
        ),
      );
      final DrawingChartWritten written = _write(
        _chart(ChartKind.line, series: <ChartSeries>[long(10000)]),
      );
      final String xml = _xml(written);
      _expectWellFormed(xml);
      expect(_count(xml, '<c:pt '), 20000);
    });
  });

  group('clamping', () {
    test('gap width and overlap are clamped to Excel ranges', () {
      ChartTheme theme(double gap, double overlap) => _office.copyWith(
        gapWidthPercent: gap,
        spacing: _office.spacing.copyWith(overlapPercent: overlap),
      );
      String xml(ChartTheme t) =>
          _xml(_write(_chart(ChartKind.column), theme: t));
      final String high = xml(theme(600, 150));
      expect(high, contains('<c:gapWidth val="500"/>'));
      expect(high, contains('<c:overlap val="100"/>'));
      final String low = xml(theme(-5, -150.4));
      expect(low, contains('<c:gapWidth val="0"/>'));
      expect(low, contains('<c:overlap val="-100"/>'));
      final String fraction = xml(theme(150.6, -27.4));
      expect(fraction, contains('<c:gapWidth val="151"/>'));
      expect(fraction, contains('<c:overlap val="-27"/>'));
      expect(xml(theme(double.nan, 0)), contains('<c:gapWidth val="0"/>'));
    });
  });

  group('vertical axis titles', () {
    String axisTitleBodies(ChartKind kind, {required bool value}) {
      final String xml = _xml(
        _write(
          _chart(
            kind,
            categoryAxis: const ChartAxis(title: 'Ay'),
            valueAxis: const ChartAxis(title: 'Tutar'),
          ),
        ),
      );
      _expectWellFormed(xml);
      return RegExp(
        value ? '<c:valAx>.*</c:valAx>' : '<c:catAx>.*</c:catAx>',
      ).firstMatch(xml)![0]!;
    }

    test('the vertical axis title is turned as Excel does', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.column,
        ChartKind.line,
        ChartKind.area,
        ChartKind.bar,
      ]) {
        final bool barChart = kind == ChartKind.bar;
        final String vertical = axisTitleBodies(kind, value: !barChart);
        final String horizontal = axisTitleBodies(kind, value: barChart);
        final String title = RegExp(
          '<c:title>.*?</c:title>',
        ).firstMatch(vertical)![0]!;
        expect(
          _count(
            title,
            '<a:bodyPr rot="-5400000" spcFirstLastPara="1" '
            'vertOverflow="ellipsis" vert="horz" ',
          ),
          2,
          reason: '${kind.name}: c:rich and c:txPr',
        );
        final String flat = RegExp(
          '<c:title>.*?</c:title>',
        ).firstMatch(horizontal)![0]!;
        expect(_count(flat, '<a:bodyPr rot="0" '), 2, reason: kind.name);
        expect(flat, isNot(contains('-5400000')));
      }
    });

    test('the chart title stays flat', () {
      final String xml = _xml(
        _write(_chart(ChartKind.column, title: const ChartTitle(text: 'T'))),
      );
      expect(xml, isNot(contains('-5400000')));
    });
  });

  group('ids', () {
    test('axis ids must be unsigned 32-bit and distinct', () {
      for (final DrawingChartIds ids in <DrawingChartIds>[
        const DrawingChartIds(categoryAxis: -1),
        const DrawingChartIds(valueAxis: 4294967296),
        const DrawingChartIds(categoryAxis: 7, valueAxis: 7),
        const DrawingChartIds(secondaryCategoryAxis: 500000001),
        const DrawingChartIds(secondaryValueAxis: 500000002),
        const DrawingChartIds(secondaryCategoryAxis: 9, secondaryValueAxis: 9),
        const DrawingChartIds(secondaryValueAxis: 4294967296),
        const DrawingChartIds(secondaryCategoryAxis: -1),
      ]) {
        expect(
          () => writeDrawingChartSpace(
            DrawingChartSpace(chart: _chart(ChartKind.column), ids: ids),
            _office,
          ),
          throwsArgumentError,
          reason: '$ids',
        );
      }
      expect(
        writeDrawingChartSpace(
          DrawingChartSpace(
            chart: _chart(ChartKind.column),
            ids: const DrawingChartIds(categoryAxis: 0, valueAxis: 4294967295),
          ),
          _office,
        ).issues,
        isEmpty,
      );
    });

    test('series unique ids must be braced GUIDs', () {
      for (final String id in <String>[
        '00000000-8918-7940-9A01-4B67489FEBC8',
        '{00000000-8918-7940-9A01-4B67489FEBC}',
        '{G0000000-8918-7940-9A01-4B67489FEBC8}',
        '{00000000-8918-7940-9A01-4B67489FEBC8}x',
        '',
      ]) {
        expect(
          () => writeDrawingChartSpace(
            DrawingChartSpace(
              chart: _chart(ChartKind.column),
              ids: DrawingChartIds(series: <String>[id]),
            ),
            _office,
          ),
          throwsArgumentError,
          reason: id,
        );
      }
      // An id for a series the chart lacks is still checked.
      expect(
        () => writeDrawingChartSpace(
          DrawingChartSpace(
            chart: _chart(ChartKind.column),
            ids: const DrawingChartIds(
              series: <String>['{00000000-8918-7940-9a01-4b67489febc8}', 'x'],
            ),
          ),
          _office,
        ),
        throwsArgumentError,
      );
    });
  });

  group('xstring escaping', () {
    test('Xstring look-alikes are escaped in c:v, c:f and c:formatCode, not '
        'in a:t', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            title: const ChartTitle(text: 'T_x0041_'),
            series: <ChartSeries>[
              ChartSeries(
                name: ChartData<String>(
                  values: const <String?>['n_x0041_'],
                  reference: r"'_x0042_'!$B$1",
                ),
                categories: ChartData<Object>(
                  values: const <Object?>['_x0043_'],
                ),
                values: ChartData<double>(
                  values: const <double?>[1],
                  reference: r"'_x0042_'!$B$2",
                ),
                formatCode: '0_x0044_',
              ),
            ],
          ),
        ),
      );
      expect(xml, contains('<c:v>n_x005F_x0041_</c:v>'));
      expect(xml, contains(r"<c:f>'_x005F_x0042_'!$B$1</c:f>"));
      expect(xml, contains(r"<c:f>'_x005F_x0042_'!$B$2</c:f>"));
      expect(xml, contains('<c:v>_x005F_x0043_</c:v>'));
      expect(xml, contains('<c:formatCode>0_x005F_x0044_</c:formatCode>'));
      expect(xml, contains('<a:t>T_x0041_</a:t>'));
    });
  });

  group('J4 fields', () {
    ChartSeries series({
      bool smooth = false,
      List<ChartColor?> pointColors = const <ChartColor?>[],
    }) => _excelSeries().copyWith(smooth: smooth, pointColors: pointColors);

    test('a smooth line writes c:smooth 1 in the series', () {
      final String xml = _xml(
        _write(
          _chart(ChartKind.line, series: <ChartSeries>[series(smooth: true)]),
        ),
      );
      expect(xml, contains('</c:val><c:smooth val="1"/></c:ser>'));
      expect(_count(xml, '<c:smooth val="1"/>'), 1);
    });

    test('a smooth area writes no c:smooth: the curve is screen only', () {
      final String plain = _xml(
        _write(_chart(ChartKind.area, series: <ChartSeries>[series()])),
      );
      final String smooth = _xml(
        _write(
          _chart(ChartKind.area, series: <ChartSeries>[series(smooth: true)]),
        ),
      );
      expect(smooth, isNot(contains('c:smooth')));
      expect(smooth, plain);
    });

    test('point colours write one c:dPt per colour, before the labels', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            dataLabels: const ChartDataLabels(visible: true),
            series: <ChartSeries>[
              series(
                pointColors: <ChartColor?>[null, ChartColor.rgb(0xFF0000)],
              ),
            ],
          ),
        ),
      );
      expect(_count(xml, '<c:dPt>'), 1);
      expect(
        xml,
        contains(
          '<c:dPt><c:idx val="1"/><c:invertIfNegative val="0"/>'
          '<c:bubble3D val="0"/><c:spPr><a:solidFill>'
          '<a:srgbClr val="FF0000"/></a:solidFill>',
        ),
      );
      expect(
        xml.indexOf('<c:invertIfNegative'),
        lessThan(xml.indexOf('<c:dPt')),
      );
      expect(xml.indexOf('<c:dPt'), lessThan(xml.indexOf('<c:dLbls')));
    });

    test('a point colour key writes the theme colour as a c:dPt', () {
      final ChartTheme theme = _office.copyWith(
        semantic: <String, ChartColor>{'paid': ChartColor.rgb(0x16A34A)},
      );
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(
                pointColorKeys: <String?>['draft', 'paid'],
              ),
            ],
          ),
          theme: theme,
        ),
      );
      expect(_count(xml, '<c:dPt>'), 1);
      expect(
        xml,
        contains(
          '<c:dPt><c:idx val="1"/><c:invertIfNegative val="0"/>'
          '<c:bubble3D val="0"/><c:spPr><a:solidFill>'
          '<a:srgbClr val="16A34A"/></a:solidFill>',
        ),
      );
    });

    test('a chart with a negative value puts its category labels low', () {
      String tickLabels(String xml, String axis) => RegExp(
        '<c:$axis>.*?<c:tickLblPos val="([a-zA-Z]+)"/>',
      ).firstMatch(xml)![1]!;
      final ChartSeries negative = _excelSeries().copyWith(
        values: ChartData<double>(
          values: const <double?>[4, -2, null],
          reference: r'Sayfa1!$B$1:$B$3',
        ),
      );
      for (final ChartKind kind in <ChartKind>[
        ChartKind.column,
        ChartKind.bar,
        ChartKind.line,
        ChartKind.area,
      ]) {
        final String below = _xml(
          _write(_chart(kind, series: <ChartSeries>[negative])),
        );
        expect(tickLabels(below, 'catAx'), 'low', reason: kind.name);
        expect(tickLabels(below, 'valAx'), 'nextTo', reason: kind.name);
        final String plain = _xml(_write(_chart(kind)));
        expect(tickLabels(plain, 'catAx'), 'nextTo', reason: kind.name);
      }
      // A value axis that starts below zero crosses inside the plot too.
      final String fixed = _xml(
        _write(
          _chart(
            ChartKind.column,
            valueAxis: const ChartAxis(gridLines: true, min: -5),
          ),
        ),
      );
      expect(tickLabels(fixed, 'catAx'), 'low');
      // A value axis that ends at or below zero has the labels at its top,
      // where the category axis crosses; low moves them under the plot.
      final String allNegative = _xml(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(
                values: ChartData<double>(
                  values: const <double?>[-1, -2, -3],
                  reference: r'Sayfa1!$B$1:$B$3',
                ),
              ),
            ],
          ),
        ),
      );
      expect(tickLabels(allNegative, 'catAx'), 'low');
    });

    test('a line point colour writes the marker, then bubble3D', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.line,
            series: <ChartSeries>[
              series(pointColors: <ChartColor?>[ChartColor.rgb(0x00FF00)]),
            ],
          ),
        ),
      );
      final int dPt = xml.indexOf('<c:dPt>');
      expect(dPt, greaterThan(xml.indexOf('</c:marker>')));
      expect(xml.indexOf('<c:marker>', dPt), greaterThan(dPt));
      expect(
        xml.indexOf('<c:bubble3D', dPt),
        greaterThan(xml.indexOf('</c:marker>', dPt)),
      );
      expect(xml, contains('<a:srgbClr val="00FF00"/>'));
    });

    test('area opacity and line write a:alpha and a:ln', () {
      final ChartTheme theme = _office.copyWith(
        areaOpacity: 0.25,
        areaLine: true,
      );
      final String xml = _xml(_write(_chart(ChartKind.area), theme: theme));
      expect(xml, contains('<a:alpha val="25000"/>'));
      expect(xml, contains('<c:spPr><a:solidFill>'));
      expect(
        xml,
        isNot(
          contains('<a:ln><a:noFill/></a:ln><a:effectLst/></c:spPr><c:cat>'),
        ),
      );
      expect(_count(xml, 'cap="rnd"'), 1);
      expect(
        xml,
        contains(
          '<a:ln w="28575" cap="rnd"><a:solidFill>'
          '<a:schemeClr val="accent1"/></a:solidFill><a:round/></a:ln>',
        ),
      );
      // A column chart ignores both.
      final String column = _xml(
        _write(_chart(ChartKind.column), theme: theme),
      );
      expect(column, isNot(contains('a:alpha')));
    });

    test('showValue false writes c:showVal 0 in the series labels', () {
      final String xml = _xml(
        _write(
          _chart(
            ChartKind.column,
            dataLabels: const ChartDataLabels(
              visible: true,
              showValue: false,
              showPercent: true,
            ),
          ),
        ),
      );
      expect(_count(xml, '<c:showVal val="1"/>'), 0);
      expect(_count(xml, '<c:showPercent val="1"/>'), 0);
      expect(_count(xml, '<c:showPercent val="0"/>'), 2);
    });

    test('centre text is an ArgumentError; a hole size is ignored', () {
      expect(
        () => _write(
          Chart(
            kind: ChartKind.column,
            series: <ChartSeries>[_excelSeries()],
            centerText: 'x',
          ),
        ),
        throwsArgumentError,
      );
      final Chart holed = Chart(
        kind: ChartKind.column,
        series: <ChartSeries>[_excelSeries()],
        holeSizePercent: 50,
      );
      expect(
        _xml(_write(holed)),
        _xml(_write(Chart(kind: ChartKind.column, series: holed.series))),
      );
    });
  });

  group('ArgumentError', () {
    test('for a theme value the part cannot hold, naming the field', () {
      final ChartTextStyle text = _office.axisLabels.copyWith(size: 9);
      final Map<String, ChartTheme> themes = <String, ChartTheme>{
        for (final double v in <double>[double.nan, double.infinity, -1, 1585])
          'lineWidth $v': _office.copyWith(lineWidth: v),
        for (final double v in <double>[double.nan, double.infinity, -1])
          'markerSize $v': _office.copyWith(markerSize: v),
        'sliceBorderWidth 1585': _office.copyWith(sliceBorderWidth: 1585),
        'spacing.gridLineWidth 1585': _office.copyWith(
          spacing: _office.spacing.copyWith(gridLineWidth: 1585),
        ),
        'spacing.axisLineWidth 1585': _office.copyWith(
          spacing: _office.spacing.copyWith(axisLineWidth: 1585),
        ),
        for (final double v in <double>[
          double.nan,
          double.infinity,
          0.5,
          -9,
          4001,
        ]) ...<String, ChartTheme>{
          'titleText.size $v': _office.copyWith(
            titleText: text.copyWith(size: v),
          ),
          'axisLabels.size $v': _office.copyWith(
            axisLabels: text.copyWith(size: v),
          ),
          'legendText.size $v': _office.copyWith(
            legendText: text.copyWith(size: v),
          ),
          'dataLabels.size $v': _office.copyWith(
            dataLabels: text.copyWith(size: v),
          ),
        },
      };
      themes.forEach((String label, ChartTheme theme) {
        final String field = label.substring(0, label.indexOf(' '));
        for (final ChartKind kind in <ChartKind>[
          ChartKind.column,
          ChartKind.line,
          ChartKind.pie,
        ]) {
          expect(
            () => _write(_chart(kind), theme: theme),
            throwsA(
              isA<ArgumentError>().having(
                (ArgumentError e) => e.name,
                'name',
                'theme.$field',
              ),
            ),
            reason: '$label, ${kind.name}',
          );
        }
      });
    });

    test('not for theme values at the bounds the part can hold', () {
      final ChartTextStyle text = _office.axisLabels.copyWith(size: 1);
      for (final ChartTheme theme in <ChartTheme>[
        _office.copyWith(
          lineWidth: 0,
          markerSize: 0,
          titleText: text,
          axisLabels: text,
          legendText: text,
          dataLabels: text,
        ),
        _office.copyWith(
          lineWidth: 1584,
          markerSize: 1e300,
          spacing: _office.spacing.copyWith(
            gridLineWidth: 1584,
            axisLineWidth: 1584,
          ),
          titleText: text.copyWith(size: 4000),
          axisLabels: text.copyWith(size: 4000),
          legendText: text.copyWith(size: 4000),
          dataLabels: text.copyWith(size: 4000),
        ),
      ]) {
        final String xml = _xml(
          _write(
            _chart(
              ChartKind.line,
              title: const ChartTitle(text: 'T'),
              legend: const ChartLegend(),
              dataLabels: const ChartDataLabels(visible: true),
            ),
            theme: theme,
          ),
        );
        _expectWellFormed(xml);
      }
    });

    test('for a kind the writer cannot express', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.sparkline,
        ChartKind.unsupported,
      ]) {
        expect(
          () => _write(_chart(kind)),
          throwsArgumentError,
          reason: kind.name,
        );
      }
    });

    test('for a secondary value axis of a bar, pie, donut or scatter '
        'chart', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.bar,
        ChartKind.pie,
        ChartKind.donut,
        ChartKind.scatter,
      ]) {
        expect(
          () => _write(
            _chart(kind).copyWith(secondaryValueAxis: const ChartAxis()),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => e.name,
              'name',
              'chart.secondaryValueAxis',
            ),
          ),
          reason: kind.name,
        );
        expect(
          () => _write(
            _chart(
              kind,
              series: <ChartSeries>[
                _excelSeries(),
                _excelSeries().copyWith(axis: ChartAxisBinding.secondary),
              ],
            ),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => e.name,
              'name',
              'chart.series[1].axis',
            ),
          ),
          reason: kind.name,
        );
      }
    });

    test('for a series of another kind', () {
      expect(
        () => _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(kind: ChartKind.line),
            ],
          ),
        ),
        throwsArgumentError,
      );
      // The chart's own kind is allowed.
      expect(
        _write(
          _chart(
            ChartKind.column,
            series: <ChartSeries>[
              _excelSeries().copyWith(kind: ChartKind.column),
            ],
          ),
        ).issues,
        isEmpty,
      );
    });
  });

  group('combination charts and the secondary axis', () {
    const DrawingChartIds ids = DrawingChartIds(
      categoryAxis: 100002,
      valueAxis: 100003,
      secondaryCategoryAxis: 200002,
      secondaryValueAxis: 200003,
    );

    String write(Chart chart, {ChartTheme? theme}) => _xml(
      writeDrawingChartSpace(
        DrawingChartSpace(chart: chart, ids: ids),
        theme ?? _office,
      ),
    );

    /// The plot area's groups and axes, by element name, in order.
    List<String> plotChildren(String xml) => <String>[
      for (final RegExpMatch m in RegExp(
        '<c:(barChart|lineChart|areaChart|catAx|valAx)>',
      ).allMatches(xml))
        m[1]!,
    ];

    String element(String xml, String name, [int nth = 0]) =>
        RegExp('<c:$name>.*?</c:$name>').allMatches(xml).elementAt(nth)[0]!;

    final Chart columnLine = Chart(
      kind: ChartKind.combination,
      series: <ChartSeries>[
        _excelSeries().copyWith(kind: ChartKind.column),
        _excelSeries().copyWith(kind: ChartKind.line),
      ],
    );

    test("a column and line combination on one axis is Excel's chart 5", () {
      final String xml = write(columnLine);
      _expectWellFormed(xml);
      expect(plotChildren(xml), <String>[
        'barChart',
        'lineChart',
        'catAx',
        'valAx',
      ]);
      final String bars = element(xml, 'barChart');
      expect(bars, contains('<c:grouping val="clustered"/>'));
      expect(bars, contains('<c:gapWidth val="150"/>'));
      expect(bars, isNot(contains('c:overlap')));
      expect(bars, contains('<c:idx val="0"/>'));
      final String line = element(xml, 'lineChart');
      expect(line, contains('<c:grouping val="standard"/>'));
      expect(line, contains('<c:idx val="1"/>'));
      expect(
        line,
        contains(
          '<c:spPr><a:ln w="28575" cap="rnd"><a:solidFill>'
          '<a:schemeClr val="accent2"/></a:solidFill><a:round/></a:ln>'
          '<a:effectLst/></c:spPr><c:marker><c:symbol val="none"/>'
          '</c:marker>',
        ),
      );
      for (final String group in <String>[bars, line]) {
        expect(
          group,
          endsWith(
            '<c:axId val="100002"/><c:axId val="100003"/></c:${group == bars ? 'barChart' : 'lineChart'}>',
          ),
        );
      }
      // Excel's chart 5 writes no c:crosses on either axis.
      expect(xml, isNot(contains('c:crosses')));
      expect(xml, contains('<c:dispBlanksAs val="gap"/>'));
    });

    test('combinationLineMarkers on gives the line its markers', () {
      final String xml = write(
        columnLine,
        theme: _office.copyWith(combinationLineMarkers: true),
      );
      expect(
        element(xml, 'lineChart'),
        contains('<c:marker><c:symbol val="circle"/><c:size val="5"/>'),
      );
    });

    test('a column and line combination with the line on the secondary axis '
        'writes two groups and four axes', () {
      final Chart chart = Chart(
        kind: ChartKind.combination,
        series: <ChartSeries>[
          _excelSeries().copyWith(kind: ChartKind.column),
          _excelSeries().copyWith(
            kind: ChartKind.line,
            axis: ChartAxisBinding.secondary,
          ),
        ],
        secondaryValueAxis: const ChartAxis(title: 'Adet'),
      );
      final String xml = write(chart);
      _expectWellFormed(xml);
      expect(plotChildren(xml), <String>[
        'barChart',
        'lineChart',
        'catAx',
        'valAx',
        'valAx',
        'catAx',
      ]);
      expect(
        element(xml, 'barChart'),
        endsWith('<c:axId val="100002"/><c:axId val="100003"/></c:barChart>'),
      );
      expect(
        element(xml, 'lineChart'),
        endsWith('<c:axId val="200002"/><c:axId val="200003"/></c:lineChart>'),
      );
      final String secondaryValue = element(xml, 'valAx', 1);
      expect(secondaryValue, startsWith('<c:valAx><c:axId val="200003"/>'));
      expect(secondaryValue, contains('<c:delete val="0"/>'));
      expect(secondaryValue, contains('<c:axPos val="r"/>'));
      expect(secondaryValue, isNot(contains('c:majorGridlines')));
      expect(secondaryValue, contains('<a:t>Adet</a:t>'));
      expect(secondaryValue, contains('rot="-5400000"'));
      expect(
        secondaryValue,
        contains(
          '<c:crossAx val="200002"/><c:crosses val="max"/>'
          '<c:crossBetween val="between"/>',
        ),
      );
      final String secondaryCategory = element(xml, 'catAx', 1);
      expect(secondaryCategory, startsWith('<c:catAx><c:axId val="200002"/>'));
      expect(secondaryCategory, contains('<c:delete val="1"/>'));
      expect(secondaryCategory, contains('<c:axPos val="b"/>'));
      // As Excel's own combination writes it (the owner's E3 chart 1): no
      // tick mark and no c:crosses.
      expect(secondaryCategory, contains('<c:majorTickMark val="none"/>'));
      expect(secondaryCategory, isNot(contains('c:spPr')));
      expect(secondaryCategory, isNot(contains('c:txPr')));
      expect(
        secondaryCategory,
        contains('<c:crossAx val="200003"/><c:auto val="1"/>'),
      );
      // The primary pair crosses as Excel's chart 5: no c:crosses.
      expect(element(xml, 'catAx'), isNot(contains('c:crosses')));
      expect(element(xml, 'valAx'), isNot(contains('c:crosses')));
    });

    test('a combination of column, area and line writes the groups in the '
        "layout's order: areas, columns, lines", () {
      final Chart chart = Chart(
        kind: ChartKind.combination,
        series: <ChartSeries>[
          _excelSeries().copyWith(kind: ChartKind.line),
          _excelSeries().copyWith(kind: ChartKind.column),
          _excelSeries().copyWith(kind: ChartKind.area),
          _excelSeries().copyWith(kind: ChartKind.column),
        ],
      );
      final String xml = write(chart);
      _expectWellFormed(xml);
      expect(plotChildren(xml), <String>[
        'areaChart',
        'barChart',
        'lineChart',
        'catAx',
        'valAx',
      ]);
      expect(element(xml, 'areaChart'), contains('<c:idx val="2"/>'));
      final String bars = element(xml, 'barChart');
      expect(
        RegExp(
          '<c:idx val="(\\d)"/><c:order',
        ).allMatches(bars).map((RegExpMatch m) => m[1]),
        <String>['1', '3'],
      );
      expect(element(xml, 'lineChart'), contains('<c:idx val="0"/>'));
      // Between, as the columns need, and the category axis ticks as a
      // column chart's.
      expect(xml, contains('<c:crossBetween val="between"/>'));
      expect(element(xml, 'catAx'), contains('<c:majorTickMark val="none"/>'));
    });

    test('a stacked combination stacks its columns and areas, not its '
        'lines', () {
      final String xml = write(
        Chart(
          kind: ChartKind.combination,
          grouping: ChartGrouping.stacked,
          series: <ChartSeries>[
            _excelSeries().copyWith(kind: ChartKind.column),
            _excelSeries().copyWith(kind: ChartKind.area),
            _excelSeries().copyWith(kind: ChartKind.line),
          ],
        ),
      );
      expect(element(xml, 'barChart'), contains('<c:grouping val="stacked"/>'));
      expect(element(xml, 'barChart'), contains('<c:overlap val="100"/>'));
      expect(
        element(xml, 'areaChart'),
        contains('<c:grouping val="stacked"/>'),
      );
      expect(
        element(xml, 'lineChart'),
        contains('<c:grouping val="standard"/>'),
      );
    });

    test('a series of no kind in a combination is a column', () {
      final String xml = write(
        Chart(
          kind: ChartKind.combination,
          series: <ChartSeries>[
            _excelSeries(),
            _excelSeries().copyWith(kind: ChartKind.line),
          ],
        ),
      );
      expect(plotChildren(xml).first, 'barChart');
    });

    test('a line chart with a secondary series writes a line group per '
        'axis, primary first', () {
      final String xml = write(
        _chart(
          ChartKind.line,
          series: <ChartSeries>[
            _excelSeries().copyWith(axis: ChartAxisBinding.secondary),
            _excelSeries(),
          ],
        ),
      );
      _expectWellFormed(xml);
      expect(plotChildren(xml), <String>[
        'lineChart',
        'lineChart',
        'catAx',
        'valAx',
        'valAx',
        'catAx',
      ]);
      expect(element(xml, 'lineChart'), contains('<c:idx val="1"/>'));
      expect(
        element(xml, 'lineChart', 1),
        allOf(contains('<c:idx val="0"/>'), contains('<c:axId val="200003"/>')),
      );
      // A chart of one kind keeps its primary axes' c:crosses.
      expect(element(xml, 'valAx'), contains('<c:crosses val="autoZero"/>'));
    });

    test('a secondary value axis with no series on it, or with every series '
        'on it, is not written', () {
      for (final Chart chart in <Chart>[
        _chart(
          ChartKind.column,
        ).copyWith(secondaryValueAxis: const ChartAxis(title: 'x')),
        _chart(
          ChartKind.column,
          series: <ChartSeries>[
            _excelSeries().copyWith(axis: ChartAxisBinding.secondary),
          ],
        ),
      ]) {
        final String xml = write(chart);
        expect(plotChildren(xml), <String>['barChart', 'catAx', 'valAx']);
        expect(xml, isNot(contains('200003')));
      }
    });

    test('a percent stacked axis shows 0% only where a stacked group is', () {
      final String xml = write(
        Chart(
          kind: ChartKind.combination,
          grouping: ChartGrouping.percentStacked,
          series: <ChartSeries>[
            _excelSeries().copyWith(kind: ChartKind.column),
            _excelSeries().copyWith(
              kind: ChartKind.line,
              axis: ChartAxisBinding.secondary,
            ),
          ],
        ),
      );
      expect(element(xml, 'valAx'), contains('formatCode="0%"'));
      expect(element(xml, 'valAx', 1), contains('formatCode="General"'));
    });

    test('a pie, donut, scatter or bar series in a combination is an '
        'ArgumentError naming its kind', () {
      for (final ChartKind kind in <ChartKind>[
        ChartKind.pie,
        ChartKind.donut,
        ChartKind.scatter,
        ChartKind.bar,
        ChartKind.sparkline,
        ChartKind.combination,
      ]) {
        expect(
          () => write(
            Chart(
              kind: ChartKind.combination,
              series: <ChartSeries>[
                _excelSeries(),
                _excelSeries().copyWith(kind: kind),
              ],
            ),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => e.name,
              'name',
              'chart.series[1].kind',
            ),
          ),
          reason: kind.name,
        );
      }
    });

    test('a bar chart with a secondary series is an ArgumentError naming '
        'the series axis', () {
      expect(
        () => write(
          _chart(
            ChartKind.bar,
            series: <ChartSeries>[
              _excelSeries(),
              _excelSeries(),
              _excelSeries().copyWith(axis: ChartAxisBinding.secondary),
            ],
          ),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.name,
            'name',
            'chart.series[2].axis',
          ),
        ),
      );
    });

    test('a combination with no series writes an empty column group', () {
      final String xml = write(
        Chart(kind: ChartKind.combination, series: const <ChartSeries>[]),
      );
      _expectWellFormed(xml);
      expect(plotChildren(xml), <String>['barChart', 'catAx', 'valAx']);
    });
  });

  test('DrawingChartSpace and DrawingChartIds have value equality', () {
    DrawingChartSpace space() => DrawingChartSpace(
      chart: _chart(ChartKind.column),
      language: 'tr-TR',
      ids: DrawingChartIds(series: <String>['{', 'A}'.substring(0, 2)]),
    );
    expect(space(), space());
    expect(space().hashCode, space().hashCode);
    expect(space(), isNot(DrawingChartSpace(chart: _chart(ChartKind.column))));
    expect(
      const DrawingChartIds(categoryAxis: 1),
      isNot(const DrawingChartIds()),
    );
    expect(
      const DrawingChartIds(secondaryValueAxis: 5),
      isNot(const DrawingChartIds()),
    );
    expect(
      const DrawingChartIds(secondaryCategoryAxis: 5),
      isNot(const DrawingChartIds()),
    );
    expect(
      const DrawingChartIds(secondaryValueAxis: 5).hashCode,
      const DrawingChartIds(secondaryValueAxis: 5).hashCode,
    );
  });

  test('the part names', () {
    expect(
      drawingChartNamespace,
      'http://schemas.openxmlformats.org/drawingml/2006/chart',
    );
    expect(
      drawingChartContentType,
      'application/vnd.openxmlformats-officedocument.drawingml.chart+xml',
    );
    expect(
      drawingChartRelationshipType,
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships/'
      'chart',
    );
  });

  group('print settings', () {
    DrawingChartSpace space({required bool printSettings}) => DrawingChartSpace(
      chart: _chart(ChartKind.column),
      language: 'tr-TR',
      ids: const DrawingChartIds(
        categoryAxis: 1690013631,
        valueAxis: 1469245055,
        series: <String>['{00000000-8918-7940-9A01-4B67489FEBC8}'],
      ),
      autoTitle: true,
      printSettings: printSettings,
    );

    test("are Excel's by default, and none when off, as Word writes", () {
      expect(
        DrawingChartSpace(chart: _chart(ChartKind.column)).printSettings,
        isTrue,
      );
      final String on = _xml(
        writeDrawingChartSpace(space(printSettings: true), _office),
      );
      final String off = _xml(
        writeDrawingChartSpace(space(printSettings: false), _office),
      );
      expect(on, excelColumnChart);
      expect(_count(off, '<c:printSettings'), 0);
      _expectWellFormed(off);
      expect(
        off,
        on.replaceFirst(RegExp('<c:printSettings>.*</c:printSettings>'), ''),
      );
    });

    test('take part in equality', () {
      expect(space(printSettings: true), isNot(space(printSettings: false)));
      expect(space(printSettings: false), space(printSettings: false));
      expect(
        space(printSettings: false).hashCode,
        space(printSettings: false).hashCode,
      );
    });
  });

  group('external data', () {
    DrawingChartWritten written(DrawingChartExternalData? data) =>
        writeDrawingChartSpace(
          DrawingChartSpace(
            chart: _chart(ChartKind.column),
            language: 'tr-TR',
            ids: const DrawingChartIds(
              categoryAxis: 1690013631,
              valueAxis: 1469245055,
              series: <String>['{00000000-8918-7940-9A01-4B67489FEBC8}'],
            ),
            autoTitle: true,
            externalData: data,
          ),
          _office,
        );

    test('is written after c:txPr and before c:printSettings', () {
      final String xml = _xml(
        written(const DrawingChartExternalData('rId1', autoUpdate: false)),
      );
      const String element =
          '<c:externalData r:id="rId1"><c:autoUpdate val="0"/>'
          '</c:externalData>';
      expect(_count(xml, '<c:externalData'), 1);
      expect(
        xml,
        contains(
          '<a:endParaRPr lang="tr-TR"/></a:p></c:txPr>$element'
          '<c:printSettings>',
        ),
      );
      _expectWellFormed(xml);
      // Everything else is Excel's part, as without it.
      expect(xml.replaceFirst(element, ''), excelColumnChart);
    });

    test('autoUpdate on is 1, and none writes no c:autoUpdate', () {
      expect(
        _xml(written(const DrawingChartExternalData('rId9', autoUpdate: true))),
        contains(
          '<c:externalData r:id="rId9"><c:autoUpdate val="1"/>'
          '</c:externalData>',
        ),
      );
      expect(
        _xml(written(const DrawingChartExternalData('rId2'))),
        contains('<c:externalData r:id="rId2"/><c:printSettings>'),
      );
    });

    test('a space without it writes the part as before', () {
      expect(_xml(written(null)), excelColumnChart);
    });

    test('an empty id or one XML cannot hold throws', () {
      for (final String id in <String>['', 'rId\u0001', 'rId￾']) {
        expect(
          () => written(DrawingChartExternalData(id)),
          throwsA(
            isA<ArgumentError>().having(
              (ArgumentError e) => e.name,
              'name',
              'space.externalData',
            ),
          ),
          reason: id,
        );
      }
    });

    test('has value equality, and is part of the space\'s', () {
      const DrawingChartExternalData a = DrawingChartExternalData(
        'rId1',
        autoUpdate: false,
      );
      expect(a, const DrawingChartExternalData('rId1', autoUpdate: false));
      expect(
        a.hashCode,
        const DrawingChartExternalData('rId1', autoUpdate: false).hashCode,
      );
      expect(
        a,
        isNot(const DrawingChartExternalData('rId2', autoUpdate: false)),
      );
      expect(
        a,
        isNot(const DrawingChartExternalData('rId1', autoUpdate: true)),
      );
      expect(a, isNot(const DrawingChartExternalData('rId1')));
      final Chart chart = _chart(ChartKind.column);
      expect(
        DrawingChartSpace(chart: chart, externalData: a),
        DrawingChartSpace(
          chart: chart,
          externalData: const DrawingChartExternalData(
            'rId1',
            autoUpdate: false,
          ),
        ),
      );
      expect(
        DrawingChartSpace(chart: chart, externalData: a),
        isNot(DrawingChartSpace(chart: chart)),
      );
      expect(DrawingChartSpace(chart: chart).externalData, isNull);
    });
  });
}
