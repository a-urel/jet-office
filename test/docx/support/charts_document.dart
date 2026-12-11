/// Test helper: a DOCX written by hand with charts as Word writes them and
/// broken ones, as the fuzzer's corpus entry `charts_by_hand` (C3, decision
/// 0028).
///
/// Its body holds an inline chart of Word's column part with its embedded
/// workbook, an anchored chart of Excel's part, a chart in a table cell, a
/// chart of a huge declared size, one whose part is not a chart, one whose
/// workbook is not a ZIP, and charts whose relationship dangles, is external,
/// is of the image type or is missing; its header holds a chart of its own.
///
/// Not ported from Quds. The well-formed elements stand as Word writes them
/// (the owner's `chart_reference.docx`); the broken ones and the mutations
/// then take the file out of its schema.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/src/docx/model/run_content.dart'
    show chartPackageRelationshipType, embeddedWorkbookContentType;
import 'package:jet_office/src/drawingml/chart/chart_space.dart';
import 'package:jet_office/src/opc/ooxml.dart';

import '../../drawingml/chart/support/excel_charts.dart';
import '../../drawingml/chart/support/word_charts.dart';
import 'docx_builder.dart';

const String _a = 'http://schemas.openxmlformats.org/drawingml/2006/main';

/// The namespaces of a part holding charts.
const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:wp="${Ns.wp}" '
    'xmlns:a="$_a" xmlns:c="$drawingChartNamespace"';

/// A run holding a chart's `w:drawing`: a `wp:$kind` of the size [extent],
/// with the `wp:docPr` id [docPrId] and name [name], whose one graphic holds one `c:chart` naming [id] (or
/// [data] in its place).
String _chart(
  int docPrId,
  String name, {
  String id = 'rIdC1',
  String kind = 'inline',
  String extent = '<wp:extent cx="5486400" cy="3200400"/>',
  String? data,
}) {
  final String place = kind == 'anchor'
      ? '<wp:simplePos x="0" y="0"/>'
            '<wp:positionH relativeFrom="column"><wp:posOffset>0'
            '</wp:posOffset></wp:positionH>'
            '<wp:positionV relativeFrom="paragraph"><wp:posOffset>0'
            '</wp:posOffset></wp:positionV>'
      : '';
  final String attributes = kind == 'anchor'
      ? 'distT="0" distB="0" distL="114300" distR="114300" simplePos="0" '
            'relativeHeight="251659264" behindDoc="0" locked="0" '
            'layoutInCell="1" allowOverlap="1"'
      : 'distT="0" distB="0" distL="0" distR="0"';
  final String wrap = kind == 'anchor'
      ? '<wp:wrapSquare wrapText="bothSides"/>'
      : '';
  return '<w:r><w:rPr><w:noProof/></w:rPr><w:drawing>'
      '<wp:$kind $attributes>$place$extent'
      '<wp:effectExtent l="0" t="0" r="12700" b="12700"/>$wrap'
      '<wp:docPr id="$docPrId" name="$name"/>'
      '<wp:cNvGraphicFramePr/><a:graphic>'
      '<a:graphicData uri="$drawingChartNamespace">'
      '${data ?? '<c:chart r:id="$id"/>'}'
      '</a:graphicData></a:graphic></wp:$kind></w:drawing></w:r>';
}

/// A paragraph of [runs].
String _p(String runs) => '<w:p>$runs</w:p>';

/// A relationship [id] of [type] to [target].
String _rel(
  String id,
  String target, {
  String type = drawingChartRelationshipType,
  bool external = false,
}) =>
    '<Relationship Id="$id" Type="$type" Target="$target"'
    '${external ? ' TargetMode="External"' : ''}/>';

/// The relationships part of a chart part whose workbook is [target].
String _chartRels(String target) =>
    '<Relationships xmlns="$packageRelsNs">'
    '${_rel('rId3', target, type: chartPackageRelationshipType)}'
    '</Relationships>';

/// A stored workbook of one sheet, `Sayfa1`, as small as Excel opens.
Uint8List _workbook() => buildZip(<String, List<int>>{
  '[Content_Types].xml': utf8.encode(
    '<Types xmlns="$contentTypesNs">'
    '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/'
    'vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/'
    'vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    '</Types>',
  ),
  '_rels/.rels': utf8.encode(
    '<Relationships xmlns="$packageRelsNs">'
    '${_rel('rId1', 'xl/workbook.xml', type: RelType.officeDocument)}'
    '</Relationships>',
  ),
  'xl/workbook.xml': utf8.encode(
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/'
    'main" xmlns:r="${Ns.rel}"><sheets><sheet name="Sayfa1" sheetId="1" '
    'r:id="rId1"/></sheets></workbook>',
  ),
  'xl/_rels/workbook.xml.rels': utf8.encode(
    '<Relationships xmlns="$packageRelsNs">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
    'officeDocument/2006/relationships/worksheet" '
    'Target="worksheets/sheet1.xml"/></Relationships>',
  ),
  'xl/worksheets/sheet1.xml': utf8.encode(
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/'
    'main"><sheetData><row r="1"><c r="B1" t="inlineStr"><is><t>Seri 1</t>'
    '</is></c></row><row r="2"><c r="A2" t="inlineStr"><is><t>Kategori 1'
    '</t></is></c><c r="B2"><v>4.3</v></c></row></sheetData></worksheet>',
  ),
}, store: true);

/// The main part of `charts_by_hand`.
final String _document =
    '<w:document $_decls><w:body>'
    '${_p(_chart(1, 'Grafik 1'))}'
    '${_p(_chart(2, 'Grafik 2', id: 'rIdC2', kind: 'anchor'))}'
    '<w:tbl><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid><w:tr><w:tc>'
    '${_p(_chart(3, 'Cell chart', id: 'rIdC2', extent: '<wp:extent cx="1828800" cy="1371600"/>'))}'
    '</w:tc></w:tr></w:tbl>'
    '${_p(_chart(4, 'Huge', id: 'rIdC2', extent: '<wp:extent cx="99999999999999" cy="-5"/>'))}'
    '${_p(_chart(5, 'Not a chart', id: 'rIdC3'))}'
    '${_p(_chart(6, 'Bad workbook', id: 'rIdC4'))}'
    '${_p('${_chart(7, 'Dangling', id: 'rIdX')}${_chart(8, 'External', id: 'rIdE')}'
    '${_chart(9, 'Image', id: 'rIdI')}${_chart(10, 'Missing', id: 'rIdM')}'
    '${_chart(11, 'No id', data: '<c:chart/>')}')}'
    '<w:p><w:r><w:t>Son.</w:t></w:r></w:p>'
    '<w:sectPr><w:headerReference w:type="default" r:id="rIdH"/></w:sectPr>'
    '</w:body></w:document>';

/// The header of `charts_by_hand`: a paragraph and a chart.
final String _header =
    '<w:hdr $_decls><w:p><w:r><w:t>Rapor</w:t></w:r></w:p>'
    '${_p(_chart(12, 'Grafik 5', id: 'rIdC1', extent: '<wp:extent cx="2880000" cy="1080000"/>'))}'
    '</w:hdr>';

/// The document of the corpus entry `charts_by_hand`, stored.
Uint8List chartsByHandDocx() => buildZip(<String, List<int>>{
  '[Content_Types].xml': utf8.encode(
    '<Types xmlns="$contentTypesNs">'
    '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Default Extension="xlsx" ContentType="$embeddedWorkbookContentType"/>'
    '<Override PartName="/word/document.xml" '
    'ContentType="${ContentType.wmlDocument}"/>'
    '<Override PartName="/word/header1.xml" '
    'ContentType="${ContentType.wmlHeader}"/>'
    '${<String>[for (int i = 1; i <= 5; i++) '<Override PartName="/word/charts/chart$i.xml" ContentType="$drawingChartContentType"/>'].join()}'
    '</Types>',
  ),
  '_rels/.rels': utf8.encode(
    '<Relationships xmlns="$packageRelsNs">'
    '${_rel('rId1', 'word/document.xml', type: RelType.officeDocument)}'
    '</Relationships>',
  ),
  'word/document.xml': utf8.encode(_document),
  'word/_rels/document.xml.rels': utf8.encode(
    '<Relationships xmlns="$packageRelsNs">'
    '${_rel('rIdC1', 'charts/chart1.xml')}'
    '${_rel('rIdC2', 'charts/chart2.xml')}'
    '${_rel('rIdC3', 'charts/chart3.xml')}'
    '${_rel('rIdC4', 'charts/chart4.xml')}'
    '${_rel('rIdE', 'https://example.com/chart.xml', external: true)}'
    '${_rel('rIdI', 'charts/chart2.xml', type: RelType.image)}'
    '${_rel('rIdM', 'charts/chart9.xml')}'
    '${_rel('rIdH', 'header1.xml', type: RelType.header)}'
    '</Relationships>',
  ),
  'word/header1.xml': utf8.encode(_header),
  'word/_rels/header1.xml.rels': utf8.encode(
    '<Relationships xmlns="$packageRelsNs">'
    '${_rel('rIdC1', 'charts/chart5.xml')}</Relationships>',
  ),
  'word/charts/chart1.xml': utf8.encode(wordCharts[0]),
  'word/charts/_rels/chart1.xml.rels': utf8.encode(
    _chartRels('../embeddings/Microsoft_Excel_Worksheet.xlsx'),
  ),
  'word/embeddings/Microsoft_Excel_Worksheet.xlsx': _workbook(),
  'word/charts/chart2.xml': utf8.encode(excelColumnChart),
  'word/charts/chart3.xml': utf8.encode('<root/>'),
  'word/charts/chart4.xml': utf8.encode(wordCharts[2]),
  'word/charts/_rels/chart4.xml.rels': utf8.encode(
    _chartRels('../embeddings/Microsoft_Excel_Worksheet1.xlsx'),
  ),
  'word/embeddings/Microsoft_Excel_Worksheet1.xlsx': utf8.encode('not a zip'),
  'word/charts/chart5.xml': utf8.encode(wordCharts[3]),
}, store: true);
