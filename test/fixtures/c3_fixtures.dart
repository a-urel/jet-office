/// The fixtures of milestone C3 (charts in documents, decision 0028): new
/// documents whose charts `DocxParagraphCharts.addChart` adds, each with its
/// embedded workbook, a floating chart written by hand in the form of the
/// owner's `chart_reference.docx` and then replaced and resized through the
/// API, and a template whose repeated block holds a chart, unfilled and
/// filled.
///
/// New in jet_office. Every chart is told apart by its kind, its title, its
/// name and its alt text, never by its colour (the owner's Word check). No
/// fixture ends in a table (`docxFixtures()` says why), and `c3_charts`
/// holds its line chart in a table cell with a paragraph after the table.
library;

import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';

import '../../tool/src/fill_data.dart';
import '../docx/support/docx_builder.dart' show rewriteDocxPart;
import 'docx_fixture.dart';

/// The C3 fixtures, in a fixed order.
List<DocxFixture> c3Fixtures() => <DocxFixture>[
  DocxFixture(
    'c3_charts',
    c3ChartsText.join('\n'),
    () => _charts().save(),
    headerFooterText: c3ChartsStories.join('\n'),
  ),
  DocxFixture('c3_options', c3OptionsText.join('\n'), () => _options().save()),
  DocxFixture(
    'c3_floating',
    c3FloatingText.join('\n'),
    () => _floating().save(),
  ),
  DocxFixture(
    'c3_template',
    c3TemplateText.join('\n'),
    () => DocxDocument.open(c3Template()).save(),
  ),
  DocxFixture(
    'c3_template_filled',
    c3TemplateFilledText.join('\n'),
    () => DocxTemplate(c3Template()).fill(
      fillDocxData(),
      options: const DocxTemplateOptions(locale: FormatLocale.trTR),
    ),
  ),
];

/// The body text of `c3_charts`: a paragraph that holds only a chart is an
/// empty line, and the table's one row is a line of its two cells.
const List<String> c3ChartsText = <String>[
  'Grafik belgesi.',
  '',
  'Pasta grafiği:',
  '',
  'Çizgi\t',
  'Birleşik ve dağılım grafikleri:',
  '',
  '',
  'Son.',
];

/// What the header of `c3_charts` shows: its text paragraph (the chart's
/// paragraph is blank, and left out).
const List<String> c3ChartsStories = <String>['1 header: Rapor başlığı'];

/// The body text of `c3_options`.
const List<String> c3OptionsText = <String>['Options.', '', 'End.'];

/// The body text of `c3_floating`: the floating chart is anchored in the
/// second paragraph, beside its text.
const List<String> c3FloatingText = <String>[
  'Kayan grafik:',
  'Metin grafiğin yanından akar.',
  'Son.',
];

/// The body text of `c3_template`.
const List<String> c3TemplateText = <String>[
  'Kalemler:',
  '{{#kalemler}}',
  '{{aciklama}}',
  '',
  '{{/kalemler}}',
  'Son.',
];

/// The body text of `c3_template_filled`: each of the three invoice lines of
/// `fillDocxData()` with its own copy of the chart.
const List<String> c3TemplateFilledText = <String>[
  'Kalemler:',
  'Danışmanlık',
  '',
  'Yazılım lisansı',
  '',
  'Kurulum',
  '',
  'Son.',
];

const List<Object> _quarters = <Object>['1. Çeyrek', '2. Çeyrek', '3. Çeyrek'];

ChartSeries _series(
  String name,
  List<Object> categories,
  List<double?> values, {
  ChartKind? kind,
  ChartAxisBinding? axis,
  String? formatCode,
  ChartColor? color,
}) => ChartSeries(
  name: ChartData<String>(values: <String?>[name]),
  categories: ChartData<Object>(values: categories),
  values: ChartData<double>(values: values),
  kind: kind,
  axis: axis ?? ChartAxisBinding.primary,
  formatCode: formatCode,
  color: color,
);

/// A paragraph of [doc]'s body holding [chart] alone.
void _chartParagraph(DocxDocument doc, DocxChart chart) =>
    doc.body.addParagraph().addChart(chart);

/// `c3_charts`: Turkish text in the Office theme, `tr-TR`; a column chart, a
/// pie, a line chart in a table cell, a column and line combination with the
/// line on a secondary axis and a scatter chart, all inline; a small bar
/// chart in the header. The body ends in a paragraph.
DocxDocument _charts() {
  final DocxDocument doc = DocxDocument();
  doc.body.removeBlockAt(0);
  doc.body.addParagraph('Grafik belgesi.');
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Satışlar'),
        series: <ChartSeries>[
          _series('Kuzey', _quarters, const <double?>[120, 135.25, 150]),
          _series('Güney', _quarters, const <double?>[95.5, 110, 87.75]),
        ],
      ),
      name: 'Satışlar',
      description: 'Sütun grafiği',
      language: 'tr-TR',
    ),
  );
  doc.body.addParagraph('Pasta grafiği:');
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.pie,
        title: const ChartTitle(text: 'Giderler'),
        dataLabels: const ChartDataLabels(visible: true, showPercent: true),
        series: <ChartSeries>[
          _series(
            'Gider',
            const <Object>['Kira', 'Maaş', 'Vergi', 'Diğer'],
            const <double?>[40, 35.5, 15, 9.5],
          ),
        ],
      ),
      widthPt: 288,
      heightPt: 216,
      name: 'Giderler',
      description: 'Pasta grafiği',
      language: 'tr-TR',
    ),
  );
  final DocxTable table = doc.body.addTable(columns: 2);
  table.addRow(<String?>['Çizgi', null]);
  (table.rows.first.cells.last.blocks.first as DocxParagraph).addChart(
    DocxChart(
      Chart(
        kind: ChartKind.line,
        title: const ChartTitle(text: 'Eğilim'),
        series: <ChartSeries>[
          _series('Ciro', _quarters, const <double?>[10, 12.5, 11]),
        ],
      ),
      widthPt: 216,
      heightPt: 144,
      name: 'Eğilim',
      description: 'Hücrede çizgi grafiği',
      language: 'tr-TR',
    ),
  );
  doc.body.addParagraph('Birleşik ve dağılım grafikleri:');
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.combination,
        title: const ChartTitle(text: 'Gelir ve marj'),
        secondaryValueAxis: const ChartAxis(formatCode: '0%'),
        series: <ChartSeries>[
          _series('Gelir', _quarters, const <double?>[
            120,
            135.25,
            150,
          ], kind: ChartKind.column),
          _series(
            'Marj',
            _quarters,
            const <double?>[0.12, 0.15, 0.11],
            kind: ChartKind.line,
            axis: ChartAxisBinding.secondary,
            formatCode: '0%',
          ),
        ],
      ),
      name: 'Gelir ve marj',
      description: 'İkincil eksenli birleşik grafik',
      language: 'tr-TR',
    ),
  );
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.scatter,
        title: const ChartTitle(text: 'Ölçümler'),
        categoryAxis: const ChartAxis(title: 'x'),
        valueAxis: const ChartAxis(title: 'y', gridLines: true),
        series: <ChartSeries>[
          _series(
            'A',
            const <Object>[1.5, 2, 3.25, 4],
            const <double?>[2, 3.5, 3, 5],
          ),
        ],
      ),
      name: 'Ölçümler',
      description: 'Dağılım grafiği',
      language: 'tr-TR',
    ),
  );
  doc.body.addParagraph('Son.');
  final DocxHeaderFooter header = doc.sections.single.header;
  header.addParagraph('Rapor başlığı');
  header.addParagraph().addChart(
    DocxChart(
      Chart(
        kind: ChartKind.bar,
        legend: const ChartLegend(visible: false),
        series: <ChartSeries>[
          _series('Hedef', const <Object>['A', 'B'], const <double?>[3, 5]),
        ],
      ),
      widthPt: 226.75,
      heightPt: 85,
      name: 'Başlık grafiği',
      description: 'Başlıkta çubuk grafiği',
      language: 'tr-TR',
    ),
  );
  return doc;
}

/// `c3_options`: `en-US`, an app theme with fixed colours; a line chart with
/// a title, the legend on the right, date categories in a date format and
/// eight series, the last with a colour of its own.
DocxDocument _options() {
  final ChartTheme app = ChartTheme.office.copyWith(
    exportColors: ChartExportColors.fixed,
  );
  final List<Object> dates = <Object>[
    DateTime(2026, 1, 1),
    DateTime(2026, 2, 1),
    DateTime(2026, 3, 1),
    DateTime(2026, 4, 1),
  ];
  final DocxDocument doc = DocxDocument();
  doc.body.removeBlockAt(0);
  doc.body.addParagraph('Options.');
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.line,
        title: const ChartTitle(text: 'Eight series'),
        legend: const ChartLegend(position: ChartLegendPosition.right),
        categoryAxis: const ChartAxis(formatCode: 'dd.mm.yyyy'),
        series: <ChartSeries>[
          for (int s = 0; s < 8; s++)
            _series('Series ${s + 1}', dates, <double?>[
              for (int r = 0; r < 4; r++) 10.0 * s + 3 * r + 10,
            ], color: s == 7 ? ChartColor.rgb(0x123456) : null),
        ],
      ),
      name: 'Eight series',
      description: 'Line chart of eight series',
      theme: app,
    ),
  );
  doc.body.addParagraph('End.');
  return doc;
}

/// `c3_floating`: a chart Word would anchor with square wrapping, written by
/// hand in the form of `chart_reference.docx`'s third chart, then replaced by
/// a line chart of new values, its embedded data rewritten in place, and
/// resized to 300 by 200 points through the API.
DocxDocument _floating() {
  final DocxDocument built = DocxDocument();
  built.body.removeBlockAt(0);
  built.body.addParagraph('Kayan grafik:');
  built.body
      .addParagraph('Metin grafiğin yanından akar.')
      .addChart(
        DocxChart(
          Chart(
            kind: ChartKind.column,
            series: <ChartSeries>[
              _series('Seri 1', _quarters, const <double?>[4.3, 2.5, 3.5]),
            ],
          ),
          name: 'Grafik 3',
          description: 'Kayan grafik',
          language: 'tr-TR',
          autoTitle: true,
        ),
      );
  built.body.addParagraph('Son.');
  final Uint8List anchored = rewriteDocxPart(
    built.save().bytes,
    'word/document.xml',
    _anchored,
  );
  final DocxDocument doc = DocxDocument.open(anchored);
  final DocxRun run = (doc.body.blocks[1] as DocxParagraph).inlines
      .whereType<DocxRun>()
      .singleWhere(
        (DocxRun r) =>
            r.content.any((DocxRunContent c) => c is DocxChartDrawing),
      );
  final int at = run.content.indexWhere(
    (DocxRunContent c) => c is DocxChartDrawing,
  );
  run.replaceChartAt(
    at,
    Chart(
      kind: ChartKind.line,
      title: const ChartTitle(text: 'Kayan çizgi'),
      series: <ChartSeries>[
        _series('Seri 1', _quarters, const <double?>[2.4, 4.4, 1.8]),
      ],
    ),
  );
  run.resizeChartAt(at, widthPt: 300, heightPt: 200);
  return doc;
}

/// [xml], a main part holding one `wp:inline` chart, with that frame turned
/// into Word's anchored frame of `chart_reference.docx`'s third chart: at
/// the column's and the paragraph's origin, square wrapping on both sides,
/// 0.125 inch from the text left and right, Word's effect extent.
String _anchored(String xml) {
  final RegExpMatch inline = RegExp(
    r'<wp:inline([^>]*)>(.*?)</wp:inline>',
    dotAll: true,
  ).firstMatch(xml)!;
  final String? namespace = RegExp(
    r'xmlns:wp="[^"]*"',
  ).firstMatch(inline[1]!)?[0];
  final String inner = inline[2]!;
  final String extent = RegExp(r'<wp:extent [^>]*/>').firstMatch(inner)![0]!;
  final String rest = inner.substring(inner.indexOf('<wp:docPr'));
  final String anchor =
      '<wp:anchor${namespace == null ? '' : ' $namespace'} distT="0" '
      'distB="0" distL="114300" distR="114300" simplePos="0" '
      'relativeHeight="251658240" behindDoc="0" locked="0" layoutInCell="1" '
      'allowOverlap="1"><wp:simplePos x="0" y="0"/>'
      '<wp:positionH relativeFrom="column"><wp:posOffset>0</wp:posOffset>'
      '</wp:positionH><wp:positionV relativeFrom="paragraph">'
      '<wp:posOffset>0</wp:posOffset></wp:positionV>$extent'
      '<wp:effectExtent l="0" t="0" r="12700" b="12700"/>'
      '<wp:wrapSquare wrapText="bothSides"/>$rest</wp:anchor>';
  return xml.replaceRange(inline.start, inline.end, anchor);
}

/// The template of `c3_template`: a repeated block of `kalemler` holding an
/// invoice line's description and a column chart in a paragraph of its own.
Uint8List c3Template() {
  final DocxDocument doc = DocxDocument();
  doc.body.removeBlockAt(0);
  doc.body.addParagraph('Kalemler:');
  doc.body.addParagraph('{{#kalemler}}');
  doc.body.addParagraph('{{aciklama}}');
  _chartParagraph(
    doc,
    DocxChart(
      Chart(
        kind: ChartKind.column,
        title: const ChartTitle(text: 'Kalem'),
        series: <ChartSeries>[
          _series('Tutar', _quarters, const <double?>[1000, 234.56, 0]),
        ],
      ),
      widthPt: 288,
      heightPt: 144,
      name: 'Kalem grafiği',
      description: 'Tekrarlanan sütun grafiği',
      language: 'tr-TR',
    ),
  );
  doc.body.addParagraph('{{/kalemler}}');
  doc.body.addParagraph('Son.');
  return doc.save().bytes;
}
