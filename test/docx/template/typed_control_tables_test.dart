// Tests what the template reports of a table inside a content control the
// model types: a tag in its cells is filled, and those in the controls around
// its rows and cells, which stay opaque, are each reported once, where they
// stand in the table. Documents are built in memory, so the tests run on the
// web as well.
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/template_documents.dart';

String _p(String text) => templateParagraph(templateRun(text));

String _sdt(String inner) =>
    '<w:sdt><w:sdtContent>$inner</w:sdtContent></w:sdt>';

void main() {
  const DocxWarningCode problem = DocxWarningCode.templateTagInContentControl;
  final String table =
      '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="3000"/></w:tblGrid>'
      '<w:tr><w:tc>${_p('{{a}}')}</w:tc></w:tr>'
      '${_sdt('<w:tr><w:tc>${_p('{{b}}')}</w:tc></w:tr>')}'
      '<w:tr>${_sdt('<w:tc>${_p('{{c}}')}</w:tc>')}</w:tr></w:tbl>';
  final String control = _sdt('$table${_p('')}');
  const Map<String, Object?> data = <String, Object?>{
    'a': 'x',
    'b': 'x',
    'c': 'x',
    'd': <Object?>[<String, Object?>{}, <String, Object?>{}],
  };

  test('the tag in a cell is filled, the others warned once and kept', () {
    final Uint8List bytes = templateDocx(body: '$control${_p('end')}');
    final DocxTemplate template = DocxTemplate(bytes);
    expect(
      <(String, DocxWarningCode?, String?)>[
        for (final DocxTemplateTag t in template.tags)
          (t.text, t.problem, t.location),
      ],
      <(String, DocxWarningCode?, String?)>[
        ('{{a}}', null, 'body/sdt[0]/tbl[0]/tr[0]/tc[0]/p[0]'),
        ('{{b}}', problem, 'body/sdt[0]/tbl[0]/sdt[0]'),
        ('{{c}}', problem, 'body/sdt[0]/tbl[0]/tr[1]/sdt[0]'),
      ],
    );
    final DocxResult filled = template.fill(data);
    expect(
      <(String?, DocxWarningCode, int)>[
        for (final DocxWarning w in filled.warnings)
          (w.detail, w.code, w.count),
      ],
      <(String?, DocxWarningCode, int)>[
        ('{{b}}', problem, 1),
        ('{{c}}', problem, 1),
      ],
    );
    final Uint8List expected = templateDocx(
      body:
          '${control.replaceFirst(' xml:space="preserve">{{a}}', '>x')}${_p('end')}',
    );
    expect(comparePackages(expected, filled.bytes), isEmpty);
  });

  test('a repeated control warns once per copy', () {
    final DocxResult filled = DocxTemplate(
      templateDocx(body: '${_p('{{#d}}')}$control${_p('{{/d}}')}${_p('end')}'),
    ).fill(data);
    expect(
      <(String?, DocxWarningCode, int)>[
        for (final DocxWarning w in filled.warnings)
          (w.detail, w.code, w.count),
      ],
      <(String?, DocxWarningCode, int)>[
        ('{{b}}', problem, 2),
        ('{{c}}', problem, 2),
      ],
    );
  });
}
