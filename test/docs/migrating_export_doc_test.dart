// The export code of packages/jet_charts_flutter/docs/migrating.md,
// mirrored: every block the page marks `model` or `export` is copied here
// exactly (jet_charts_flutter must not depend on jet_office, so its own
// test/migrating_doc_test.dart cannot hold these), the files are written
// and read back, and a test fails when a block of the page is not found here
// word for word. It reads the page from disk, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../support/doc_blocks.dart';

// --- docs/migrating.md: Themes (model) ---------------------------------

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

// --- docs/migrating.md: The ideas, mapped (model) ----------------------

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

// --- docs/migrating.md: States, accessibility and export (export) ------

({Uint8List workbook, Uint8List word}) export() {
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
  return (workbook: workbook, word: word);
}

// -----------------------------------------------------------------------

void main() {
  test('every model and export block of the page is in this file', () {
    final String page = File(
      'packages/jet_charts_flutter/docs/migrating.md',
    ).readAsStringSync();
    final String here = File(
      'test/docs/migrating_export_doc_test.dart',
    ).readAsStringSync();
    final List<String> blocks = markedDartBlocks(page, <String>{
      'model',
      'export',
    });
    expect(blocks, hasLength(3), reason: 'two model blocks and one export');
    for (final String block in blocks) {
      expect(
        squashed(here),
        contains(squashed(block)),
        reason: 'copy this block of the page here:\n$block',
      );
    }
  });

  test('the files hold the donut, bound to its cells, its small slice '
      'unlabelled', () {
    final ({Uint8List workbook, Uint8List word}) files = export();
    final XlsxSheetChart chart = XlsxWorkbook.open(
      files.workbook,
    ).sheet('Pano').charts.single;
    expect(chart.name, 'Kanallar');
    expect(chart.view?.kind, ChartKind.donut);
    expect(chart.view?.series.single.values.reference, contains('Veri'));
    // Diğer is 2 % of the total, under minShare 0.05: deleted; the smallest
    // share labelled, Toptan's 15 %, is what the file reads back.
    expect(chart.view?.dataLabels.minShare, closeTo(0.15, 1e-9));

    final DocxDocument doc = DocxDocument.open(files.word);
    final List<DocxChartDrawing> drawings = <DocxChartDrawing>[
      for (final DocxParagraph p in doc.body.blocks.whereType<DocxParagraph>())
        for (final DocxRun run in p.inlines.whereType<DocxRun>())
          ...run.content.whereType<DocxChartDrawing>(),
    ];
    expect(drawings.single.view?.kind, ChartKind.donut);
  });

  test('the page\'s combination chart is written too', () {
    final XlsxWorkbook book = XlsxWorkbook();
    final XlsxSheet sheet = book.addSheet('Veri');
    sheet.addChart(
      XlsxChart(
        sheet.writeChartData(revenue, 0, 0),
        const XlsxTwoCellAnchor(XlsxAnchorPoint(0, 4), XlsxAnchorPoint(15, 12)),
        theme: dashboardTheme,
      ),
    );
    final Chart? view = XlsxWorkbook.open(
      book.save().bytes,
    ).sheet('Veri').charts.single.view;
    expect(view?.kind, ChartKind.combination);
    expect(view?.series[1].axis, ChartAxisBinding.secondary);
  });
}
