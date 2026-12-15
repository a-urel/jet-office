// Tests reading charts in documents (C3, decision 0028, plan P2): a
// `w:drawing` holding one `wp:inline` or one `wp:anchor` whose one graphic
// holds one `c:chart` naming a chart relationship of its own part reads as a
// `DocxChartDrawing` (size, name, description, `floating`, `view` in the
// document theme's colours, `typed` when the writer gives the part again), in
// the body, a cell, a nested cell, a header and a footer, and is written as
// read. Anything else stays opaque; a broken chart warns `chartInvalid` once
// per drawing. They build documents in memory, so they run on the web as
// well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/model/run_content.dart' show docxChartIds;
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/drawingml/chart/chart_writer.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../drawingml/chart/support/excel_charts.dart';
import '../support/docx_builder.dart';

const String _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:wp="${Ns.wp}" '
    'xmlns:a="$_a" xmlns:c="$drawingChartNamespace"';

/// A `w:drawing` of a chart: a `wp:$kind` of the size [extent], the
/// `wp:docPr` [docPr] and one graphic holding [data] (by default one
/// `c:chart` naming [id]).
String _chart({
  String id = 'rIdC',
  String kind = 'inline',
  String extent = '<wp:extent cx="5486400" cy="3200400"/>',
  String docPr = '<wp:docPr id="1" name="Chart 1" descr="Sales"/>',
  String? data,
}) =>
    '<w:drawing><wp:$kind distT="0" distB="0" distL="0" distR="0">'
    '$extent$docPr<wp:cNvGraphicFramePr/><a:graphic>'
    '<a:graphicData uri="$drawingChartNamespace">'
    '${data ?? '<c:chart r:id="$id"/>'}'
    '</a:graphicData></a:graphic></wp:$kind></w:drawing>';

String _rel(
  String id,
  String target, {
  String type = drawingChartRelationshipType,
}) => '<Relationship Id="$id" Type="$type" Target="$target"/>';

/// A theme whose `accent2` is red.
const String _redTheme =
    '<a:theme xmlns:a="$_a" name="Red"><a:themeElements><a:clrScheme name="x">'
    '<a:accent2><a:srgbClr val="FF0000"/></a:accent2>'
    '</a:clrScheme></a:themeElements></a:theme>';

/// A document of [body] whose main part has the relationships [rels], with
/// the [parts] added; a chart part and the theme get their content types.
Uint8List _docx(
  String body, {
  String rels = '',
  Map<String, List<int>> parts = const <String, List<int>>{},
  String? header,
  String? headerRels,
  String? footer,
  String? footerRels,
}) {
  final StringBuffer types = StringBuffer();
  for (final String name in parts.keys) {
    if (name.startsWith('word/charts/')) {
      types.write(
        '<Override PartName="/$name" ContentType="$drawingChartContentType"/>',
      );
    }
  }
  final String refs =
      '${header == null ? '' : '<w:headerReference w:type="default" r:id="rIdH"/>'}'
      '${footer == null ? '' : '<w:footerReference w:type="default" r:id="rIdF"/>'}';
  return buildDocx(
    document:
        '<w:document $_decls><w:body>$body'
        '${refs.isEmpty ? '' : '<w:sectPr>$refs</w:sectPr>'}</w:body>'
        '</w:document>',
    extra: <String, List<int>>{
      '[Content_Types].xml': utf8.encode(
        '<Types xmlns="$contentTypesNs">'
        '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="${ContentType.wmlDocument}"/>'
        '<Override PartName="/word/header1.xml" '
        'ContentType="${ContentType.wmlHeader}"/>'
        '<Override PartName="/word/footer1.xml" '
        'ContentType="${ContentType.wmlFooter}"/>'
        '<Override PartName="/word/theme/theme1.xml" '
        'ContentType="${ContentType.theme}"/>$types</Types>',
      ),
      'word/_rels/document.xml.rels': utf8.encode(
        '<Relationships xmlns="$packageRelsNs">$rels'
        '${header == null ? '' : _rel('rIdH', 'header1.xml', type: RelType.header)}'
        '${footer == null ? '' : _rel('rIdF', 'footer1.xml', type: RelType.footer)}'
        '</Relationships>',
      ),
      if (header != null)
        'word/header1.xml': utf8.encode('<w:hdr $_decls>$header</w:hdr>'),
      if (headerRels != null)
        'word/_rels/header1.xml.rels': utf8.encode(
          '<Relationships xmlns="$packageRelsNs">$headerRels</Relationships>',
        ),
      if (footer != null)
        'word/footer1.xml': utf8.encode('<w:ftr $_decls>$footer</w:ftr>'),
      if (footerRels != null)
        'word/_rels/footer1.xml.rels': utf8.encode(
          '<Relationships xmlns="$packageRelsNs">$footerRels</Relationships>',
        ),
      ...parts,
    },
  );
}

/// Excel's column chart part, which reads typed in the Office theme.
final List<int> _excelPart = utf8.encode(excelColumnChart);

/// A document of one paragraph holding [drawing] in a run, whose chart
/// relationship `rIdC` names `word/charts/chart1.xml` holding [part].
Uint8List _oneChart(String drawing, {List<int>? part, String extraRels = ''}) =>
    _docx(
      '<w:p><w:r>$drawing</w:r></w:p>',
      rels: '${_rel('rIdC', 'charts/chart1.xml')}$extraRels',
      parts: <String, List<int>>{'word/charts/chart1.xml': part ?? _excelPart},
    );

/// The run content of every run of [blocks], cells and nested cells
/// included.
List<DocxRunContent> _contentOf(List<DocxBlock> blocks) => <DocxRunContent>[
  for (final DocxBlock block in blocks)
    ...switch (block) {
      DocxParagraph() => <DocxRunContent>[
        for (final DocxRun run in block.inlines.whereType<DocxRun>())
          ...run.content,
      ],
      DocxTable() => <DocxRunContent>[
        for (final DocxTableRow row in block.rows)
          for (final DocxTableCell cell in row.cells)
            ..._contentOf(cell.blocks),
      ],
      DocxBlockContentControl() => _contentOf(block.blocks),
      DocxOpaqueBlock() => const <DocxRunContent>[],
    },
];

List<DocxChartDrawing> _charts(List<DocxBlock> blocks) =>
    _contentOf(blocks).whereType<DocxChartDrawing>().toList();

/// The chart warnings of [doc], as (detail, count).
List<(String?, int)> _chartWarnings(DocxDocument doc) => <(String?, int)>[
  for (final DocxWarning w in doc.warnings)
    if (w.code == DocxWarningCode.chartInvalid) (w.detail, w.count),
];

/// A chart of two columns of one series, as the writer writes it.
Chart _columns() => Chart(
  kind: ChartKind.column,
  series: <ChartSeries>[
    ChartSeries(
      name: ChartData<String>(values: const <String?>['Satış']),
      categories: ChartData<Object>(values: const <Object?>['a', 'b']),
      values: ChartData<double>(values: const <double?>[1, 2]),
    ),
  ],
);

void main() {
  group('reading charts', () {
    test(
      'an inline chart in the body reads its frame, view and typed form',
      () {
        final Uint8List input = _oneChart(_chart());
        final DocxDocument doc = DocxDocument.open(input);
        final DocxParagraph p = doc.body.blocks.single as DocxParagraph;
        final DocxChartDrawing chart = _charts(doc.body.blocks).single;
        expect(chart.widthPt, 432);
        expect(chart.heightPt, 252);
        expect(chart.name, 'Chart 1');
        expect(chart.description, 'Sales');
        expect(chart.floating, isFalse);
        expect(p.text, '');
        expect((p.inlines.single as DocxRun).text, '');
        final Chart view = chart.view!;
        expect(view.kind, ChartKind.column);
        expect(view.series.single.values.values, <double?>[1, 2, 3]);
        final DocxChart typed = chart.typed!;
        expect(typed.chart, view);
        expect(typed.widthPt, 432);
        expect(typed.heightPt, 252);
        expect(typed.name, 'Chart 1');
        expect(typed.description, 'Sales');
        expect(typed.theme, ChartTheme.office);
        expect(typed.language, 'tr-TR');
        expect(typed.autoTitle, isTrue);
        expect(identical(chart.typed, typed), isTrue);
        expect(chart.toString(), contains('Chart 1'));
        expect(_chartWarnings(doc), isEmpty);
        expect(comparePackages(input, doc.save().bytes), isEmpty);
      },
    );

    test('an anchored chart is floating', () {
      final DocxDocument doc = DocxDocument.open(
        _oneChart(
          _chart(
            kind: 'anchor',
            docPr: '<wp:docPr id="4" name="Grafik 4"/>',
          ).replaceFirst(
            '<wp:extent',
            '<wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="column">'
                '<wp:posOffset>0</wp:posOffset></wp:positionH>'
                '<wp:positionV relativeFrom="paragraph"><wp:posOffset>0'
                '</wp:posOffset></wp:positionV><wp:extent',
          ),
        ),
      );
      final DocxChartDrawing chart = _charts(doc.body.blocks).single;
      expect(chart.floating, isTrue);
      expect(chart.name, 'Grafik 4');
      expect(chart.description, isNull);
      expect(chart.view, isNotNull);
      expect(chart.typed!.description, isNull);
    });

    test('a chart in a cell, a nested cell, a header and a footer', () {
      String cell(String inner) =>
          '<w:tbl><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid><w:tr><w:tc>'
          '$inner</w:tc></w:tr></w:tbl>';
      final String p = '<w:p><w:r>${_chart()}</w:r></w:p>';
      final Uint8List input = _docx(
        '${cell(p)}${cell('${cell(p)}<w:p/>')}<w:p/>',
        rels: _rel('rIdC', 'charts/chart1.xml'),
        header: p,
        headerRels: _rel('rIdC', 'charts/chart2.xml'),
        footer: p,
        footerRels: _rel('rIdC', 'charts/chart3.xml'),
        parts: <String, List<int>>{
          'word/charts/chart1.xml': _excelPart,
          'word/charts/chart2.xml': _excelPart,
          'word/charts/chart3.xml': utf8.encode(excelLineChart),
        },
      );
      final DocxDocument doc = DocxDocument.open(input);
      expect(_charts(doc.body.blocks), hasLength(2));
      final DocxSection section = doc.sections.single;
      expect(
        _charts(section.header.blocks).single.view!.kind,
        ChartKind.column,
      );
      expect(_charts(section.footer.blocks).single.view!.kind, ChartKind.line);
      for (final DocxChartDrawing c in _charts(doc.body.blocks)) {
        expect(c.typed, isNotNull);
      }
      expect(_chartWarnings(doc), isEmpty);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test("scheme colours read in the document theme's colours", () {
      // The series takes accent2, which is not the colour of its index.
      final List<int> accent2 = utf8.encode(
        excelColumnChart.replaceFirst(
          '<c:spPr><a:solidFill><a:schemeClr val="accent1"/>',
          '<c:spPr><a:solidFill><a:schemeClr val="accent2"/>',
        ),
      );
      final Uint8List input = _docx(
        '<w:p><w:r>${_chart()}</w:r></w:p>',
        rels:
            '${_rel('rIdC', 'charts/chart1.xml')}'
            '${_rel('rIdT', 'theme/theme1.xml', type: RelType.theme)}',
        parts: <String, List<int>>{
          'word/charts/chart1.xml': accent2,
          'word/theme/theme1.xml': utf8.encode(_redTheme),
        },
      );
      final DocxChartDrawing chart = _charts(
        DocxDocument.open(input).body.blocks,
      ).single;
      expect(chart.view!.series.single.color!.rgb, 0xFF0000);
      // Without a theme, the Office theme's accent2.
      final DocxChartDrawing office = _charts(
        DocxDocument.open(_oneChart(_chart(), part: accent2)).body.blocks,
      ).single;
      expect(office.view!.series.single.color!.rgb, isNot(0xFF0000));
    });

    test('a theme that cannot be read gives the Office colours', () {
      final List<int> accent2 = utf8.encode(
        excelColumnChart.replaceFirst(
          '<c:spPr><a:solidFill><a:schemeClr val="accent1"/>',
          '<c:spPr><a:solidFill><a:schemeClr val="accent2"/>',
        ),
      );
      final ChartColor? office = _charts(
        DocxDocument.open(_oneChart(_chart(), part: accent2)).body.blocks,
      ).single.view!.series.single.color;
      expect(office, isNotNull);
      final DocxDocument doc = DocxDocument.open(
        _docx(
          '<w:p><w:r>${_chart()}</w:r></w:p>',
          rels:
              '${_rel('rIdC', 'charts/chart1.xml')}'
              '${_rel('rIdT', 'theme/theme1.xml', type: RelType.theme)}',
          parts: <String, List<int>>{
            'word/charts/chart1.xml': accent2,
            'word/theme/theme1.xml': utf8.encode('<a:theme'),
          },
        ),
      );
      expect(_charts(doc.body.blocks).single.view!.series.single.color, office);
    });

    test('a part the writer wrote reads typed, with its ids', () {
      const DrawingChartIds ids = DrawingChartIds(
        categoryAxis: 7,
        valueAxis: 8,
        series: <String>['{00000000-00C1-0000-0001-000000000000}'],
      );
      final Uint8List part = writeDrawingChartSpace(
        DrawingChartSpace(chart: _columns(), ids: ids),
        ChartTheme.office,
      ).bytes;
      final DocxChartDrawing chart = _charts(
        DocxDocument.open(_oneChart(_chart(), part: part)).body.blocks,
      ).single;
      final DocxChart typed = chart.typed!;
      expect(typed.chart, _columns());
      expect(typed.language, 'en-US');
      expect(typed.autoTitle, isFalse);
      expect(docxChartIds(typed), ids);
      expect(
        typed,
        DocxChart(
          _columns(),
          widthPt: 432,
          heightPt: 252,
          name: 'Chart 1',
          description: 'Sales',
        ),
      );
    });

    test('a Word part with c:externalData reads its view', () {
      // Until the DrawingML layer knows c:externalData (C3, P1), such a part
      // reads as a view only; its typed form is not asserted here.
      final String word = excelColumnChart.replaceFirst(
        '<c:printSettings>',
        '<c:externalData r:id="rId1"><c:autoUpdate val="0"/>'
            '</c:externalData><c:printSettings>',
      );
      final Uint8List input = _oneChart(_chart(), part: utf8.encode(word));
      final DocxDocument doc = DocxDocument.open(input);
      final DocxChartDrawing chart = _charts(doc.body.blocks).single;
      expect(chart.view!.kind, ChartKind.column);
      expect(_chartWarnings(doc), isEmpty);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('a size that does not read is null, and so is the typed form', () {
      final DocxChartDrawing chart = _charts(
        DocxDocument.open(
          _oneChart(_chart(extent: '<wp:extent cx="-1" cy="2"/>')),
        ).body.blocks,
      ).single;
      expect(chart.widthPt, isNull);
      expect(chart.heightPt, 2 / 12700);
      expect(chart.view, isNotNull);
      expect(chart.typed, isNull);
    });
  });

  group('what is not a chart stays opaque', () {
    test('mc:AlternateContent, two graphics and no c:chart: no warning', () {
      final String twoGraphics = _chart().replaceFirst(
        '</a:graphic>',
        '</a:graphic><a:graphic><a:graphicData uri="$drawingChartNamespace">'
            '<c:chart r:id="rIdC"/></a:graphicData></a:graphic>',
      );
      final Uint8List input = _oneChart(
        '<mc:AlternateContent xmlns:mc="${Ns.mc}"><mc:Choice Requires="cx1">'
        '${_chart()}</mc:Choice><mc:Fallback/></mc:AlternateContent>'
        '</w:r><w:r>$twoGraphics</w:r><w:r>${_chart(data: '')}</w:r>'
        '<w:r>${_chart(data: '<c:chart r:id="rIdC"/><c:chart r:id="rIdC"/>')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      final List<DocxRunContent> content = _contentOf(doc.body.blocks);
      expect(content, hasLength(4));
      expect(content, everyElement(isA<DocxOpaqueRunContent>()));
      expect(_chartWarnings(doc), isEmpty);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('a broken relationship: opaque, kept, chartInvalid once each', () {
      final Uint8List input = _oneChart(
        '${_chart(id: 'rIdX', docPr: '<wp:docPr id="1" name="Dangling"/>')}'
        '</w:r><w:r>'
        '${_chart(id: 'rIdE', docPr: '<wp:docPr id="2" name="External"/>')}'
        '</w:r><w:r>'
        '${_chart(id: 'rIdI', docPr: '<wp:docPr id="3" name="Image"/>')}'
        '</w:r><w:r>'
        '${_chart(id: 'rIdM', docPr: '<wp:docPr id="4" name="Missing"/>')}'
        '</w:r><w:r>'
        '${_chart(data: '<c:chart/>', docPr: '<wp:docPr id="5" name="No id"/>')}',
        extraRels:
            '<Relationship Id="rIdE" Type="$drawingChartRelationshipType" '
            'Target="https://example.com/chart.xml" TargetMode="External"/>'
            '${_rel('rIdI', 'charts/chart1.xml', type: RelType.image)}'
            '${_rel('rIdM', 'charts/chart9.xml')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      final List<DocxRunContent> content = _contentOf(doc.body.blocks);
      expect(content, hasLength(5));
      expect(content, everyElement(isA<DocxOpaqueRunContent>()));
      expect(_chartWarnings(doc), <(String?, int)>[
        ('Dangling', 1),
        ('External', 1),
        ('Image', 1),
        ('Missing', 1),
        ('No id', 1),
      ]);
      expect(doc.warnings.first.part, '/word/document.xml');
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('a header whose relationships cannot be read keeps its chart '
        'opaque', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          '<w:p/>',
          header: '<w:p><w:r>${_chart()}</w:r></w:p>',
          headerRels: '<Relationship',
          parts: <String, List<int>>{'word/charts/chart1.xml': _excelPart},
        ),
      );
      final List<DocxRunContent> content = _contentOf(
        doc.sections.single.header.blocks,
      );
      expect(content.single, isA<DocxOpaqueRunContent>());
      expect(doc.warnings.single.code, DocxWarningCode.chartInvalid);
      expect(doc.warnings.single.part, '/word/header1.xml');
    });
  });

  group('a part that cannot be read', () {
    test('a part that is not a chart lists without a view, warned once', () {
      final Uint8List input = _oneChart(_chart(), part: utf8.encode('<root/>'));
      final DocxDocument doc = DocxDocument.open(input);
      final DocxChartDrawing chart = _charts(doc.body.blocks).single;
      expect(_chartWarnings(doc), isEmpty, reason: 'read lazily');
      expect(chart.view, isNull);
      expect(chart.typed, isNull);
      expect(chart.view, isNull);
      expect(_chartWarnings(doc), <(String?, int)>[('Chart 1', 1)]);
      final DocxResult saved = doc.save();
      expect(
        saved.warnings.where(
          (DocxWarning w) => w.code == DocxWarningCode.chartInvalid,
        ),
        hasLength(1),
      );
      expect(comparePackages(input, saved.bytes), isEmpty);
    });

    test('a number that does not read: listed, warned once', () {
      final Uint8List input = _oneChart(
        _chart(),
        part: utf8.encode(
          excelColumnChart.replaceFirst('<c:v>2</c:v>', '<c:v>abc</c:v>'),
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxChartDrawing chart = _charts(doc.body.blocks).single;
      expect(chart.view!.series.single.values.values, <double?>[1, null, 3]);
      expect(chart.typed, isNull);
      expect(_chartWarnings(doc), <(String?, int)>[('Chart 1', 1)]);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('two drawings of one bad part warn once each', () {
      final DocxDocument doc = DocxDocument.open(
        _oneChart(
          '${_chart()}</w:r><w:r>'
          '${_chart(docPr: '<wp:docPr id="2" name="Chart 2"/>')}',
          part: utf8.encode('<root/>'),
        ),
      );
      for (final DocxChartDrawing c in _charts(doc.body.blocks)) {
        expect(c.view, isNull);
      }
      expect(_chartWarnings(doc), <(String?, int)>[
        ('Chart 1', 1),
        ('Chart 2', 1),
      ]);
    });

    test('a part declared over maxChartPartBytes is not read', () {
      final Uint8List input = _oneChart(_chart());
      final DocxDocument doc = DocxDocument.open(
        input,
        limits: const DocxReadLimits(maxChartPartBytes: 100),
      );
      final DocxChartDrawing chart = _charts(doc.body.blocks).single;
      expect(chart.view, isNull);
      expect(chart.typed, isNull);
      expect(chart.name, 'Chart 1');
      expect(_chartWarnings(doc), <(String?, int)>[('Chart 1', 1)]);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
      // At the cap exactly it reads.
      final DocxDocument atCap = DocxDocument.open(
        input,
        limits: DocxReadLimits(maxChartPartBytes: _excelPart.length),
      );
      expect(_charts(atCap.body.blocks).single.view, isNotNull);
    });
  });

  group('DocxChart', () {
    test('defaults: 432 by 252 points, Office theme, en-US', () {
      final DocxChart chart = DocxChart(_columns());
      expect(chart.widthPt, 432);
      expect(chart.heightPt, 252);
      expect(chart.name, isNull);
      expect(chart.description, isNull);
      expect(chart.theme, ChartTheme.office);
      expect(chart.language, 'en-US');
      expect(chart.autoTitle, isFalse);
      expect(docxChartIds(chart), isNull);
      expect(chart.toString(), contains('DocxChart'));
    });

    test('value equality over every field', () {
      DocxChart make({
        Chart? chart,
        double widthPt = 100,
        double heightPt = 50,
        String? name = 'n',
        String? description = 'd',
        ChartTheme? theme,
        String language = 'tr-TR',
        bool autoTitle = true,
      }) => DocxChart(
        chart ?? _columns(),
        widthPt: widthPt,
        heightPt: heightPt,
        name: name,
        description: description,
        theme: theme,
        language: language,
        autoTitle: autoTitle,
      );
      final DocxChart base = make();
      expect(make(), base);
      expect(make().hashCode, base.hashCode);
      final ChartTheme other = ChartTheme.office.copyWith(
        exportColors: ChartExportColors.fixed,
      );
      for (final DocxChart differs in <DocxChart>[
        make(chart: _columns().copyWith(kind: ChartKind.line)),
        make(widthPt: 101),
        make(heightPt: 51),
        make(name: null),
        make(description: null),
        make(theme: other),
        make(language: 'en-US'),
        make(autoTitle: false),
      ]) {
        expect(differs, isNot(base));
      }
    });
  });
}
