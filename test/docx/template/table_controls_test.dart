// Tests what the template reports of a content control, or a custom XML
// element, around a row or a cell of a table. The model keeps one in place,
// outside `rows` and `cells`, so the fill cannot fill a tag in it; the listing
// and the fill must still report it, once, and leave the file around it as it
// was. Documents are built in memory, so the tests run on the web as well.
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/styles_documents.dart' show readDocxText;
import '../support/template_documents.dart';

const DocxWarningCode _control = DocxWarningCode.templateTagInContentControl;
const DocxWarningCode _opaque = DocxWarningCode.templateTagNotTyped;

String _p(String text) => templateParagraph(templateRun(text));

String _tc(String inner) => '<w:tc>$inner</w:tc>';

String _tr(String cells) => '<w:tr>$cells</w:tr>';

String _row(String text) => _tr(_tc(_p(text)));

String _sdt(String inner) =>
    '<w:sdt><w:sdtPr><w:alias w:val="Field"/></w:sdtPr>'
    '<w:sdtContent>$inner</w:sdtContent></w:sdt>';

String _customXml(String inner) =>
    '<w:customXml w:element="x">$inner</w:customXml>';

String _tbl(String rows, {int columns = 1}) =>
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
    '${'<w:gridCol w:w="3000"/>' * columns}</w:tblGrid>$rows</w:tbl>';

Uint8List _bytes(String body, {String? header, String? footer}) => templateDocx(
  body: '$body${_p('end')}',
  header: header,
  footer: footer,
  picture: true,
);

typedef _Seen = (String text, DocxWarningCode? problem, String? location);

List<_Seen> _tags(Uint8List bytes) => <_Seen>[
  for (final DocxTemplateTag t in DocxTemplate(bytes).tags)
    (t.text, t.problem, t.location),
];

/// Each warning with its count and the locations it names, one for each
/// occurrence.
List<(String?, DocxWarningCode, int, String)> _warned(DocxResult r) =>
    <(String?, DocxWarningCode, int, String)>[
      for (final DocxWarning w in r.warnings)
        (w.detail, w.code, w.count, w.locations.join(' ')),
    ];

/// `fill({})` gives [bytes] back.
void _expectInputBack(Uint8List bytes) => expect(
  comparePackages(
    bytes,
    DocxTemplate(bytes).fill(const <String, Object?>{}).bytes,
  ),
  isEmpty,
);

void main() {
  test('tags in a control around a row and around a cell are listed and '
      'warned, never filled', () {
    final Uint8List bytes = _bytes(
      _tbl(
        '${_sdt(_tr('${_tc(_p('{{b}}'))}${_tc(_p('x'))}'))}'
        '${_tr('${_tc(_p('{{a}}'))}${_tc(_p('y'))}')}'
        '${_tr('${_tc(_p('z'))}${_sdt(_tc(_p('{{c}}')))}')}',
        columns: 2,
      ),
    );
    expect(_tags(bytes), <_Seen>[
      ('{{b}}', _control, 'body/tbl[0]/sdt[0]'),
      ('{{a}}', null, 'body/tbl[0]/tr[0]/tc[0]/p[0]'),
      ('{{c}}', _control, 'body/tbl[0]/tr[1]/sdt[0]'),
    ]);
    // With no other tag filled, nothing of the file changes.
    final DocxResult kept = DocxTemplate(
      bytes,
    ).fill(<String, Object?>{'b': 'B', 'c': 'C'});
    expect(comparePackages(bytes, kept.bytes), isEmpty);
    final DocxResult filled = DocxTemplate(
      bytes,
    ).fill(<String, Object?>{'a': 'A', 'b': 'B', 'c': 'C'});
    expect(_warned(filled), <Object>[
      ('{{b}}', _control, 1, 'body/tbl[0]/sdt[0]'),
      ('{{c}}', _control, 1, 'body/tbl[0]/tr[1]/sdt[0]'),
    ]);
    final String xml = readDocxText(filled.bytes)['word/document.xml']!;
    expect(xml, contains('{{b}}'));
    expect(xml, contains('{{c}}'));
    expect(xml, isNot(contains('{{a}}')));
    _expectInputBack(bytes);
  });

  test('custom XML around a row or a cell is reported as around a block', () {
    final Uint8List bytes = _bytes(
      '${_customXml(_p('{{a}}'))}'
      '${_tbl('${_customXml(_row('{{b}}'))}${_tr(_customXml(_tc(_p('{{c}}'))))}')}',
    );
    expect(_tags(bytes), <_Seen>[
      ('{{a}}', _opaque, 'body/customXml[0]'),
      ('{{b}}', _opaque, 'body/tbl[0]/customXml[0]'),
      ('{{c}}', _opaque, 'body/tbl[0]/tr[0]/customXml[0]'),
    ]);
    _expectInputBack(bytes);
  });

  test('controls of one table or row are numbered per name in file order', () {
    final Uint8List bytes = _bytes(
      _tbl(
        '${_sdt('${_row('{{a}}')}${_row('{{b}}')}')}${_customXml(_row('{{c}}'))}'
        '${_sdt(_row('{{d}}'))}'
        '${_tr('${_sdt(_tc(_p('{{e}}')))}${_sdt(_tc(_p('{{f}}')))}')}',
        columns: 2,
      ),
    );
    expect(_tags(bytes), <_Seen>[
      ('{{a}}', _control, 'body/tbl[0]/sdt[0]'),
      ('{{b}}', _control, 'body/tbl[0]/sdt[0]'),
      ('{{c}}', _opaque, 'body/tbl[0]/customXml[0]'),
      ('{{d}}', _control, 'body/tbl[0]/sdt[1]'),
      ('{{e}}', _control, 'body/tbl[0]/tr[0]/sdt[0]'),
      ('{{f}}', _control, 'body/tbl[0]/tr[0]/sdt[1]'),
    ]);
    _expectInputBack(bytes);
  });

  test('a section, a merge field and a picture placeholder in a control are '
      'reported', () {
    final Uint8List bytes = _bytes(
      _tbl(
        _sdt(
          _tr(
            _tc(
              '${_p('{{#s}}x{{/s}}')}'
              '${templateParagraph(tagInFieldResult('old', instruction: ' MERGEFIELD Ad '))}'
              '${templateParagraph(inlinePictureRun().replaceFirst('<wp:docPr ', '<wp:docPr descr="{{logo}}" '))}',
            ),
          ),
        ),
      ),
    );
    final List<_Seen> tags = _tags(bytes);
    expect(tags.map((_Seen t) => t.$1.trim()), <String>[
      '{{#s}}',
      '{{/s}}',
      'MERGEFIELD Ad',
      '{{logo}}',
    ]);
    expect(tags.map((_Seen t) => t.$2).toSet(), <Object>{_control});
    expect(tags.map((_Seen t) => t.$3).toSet(), <Object>{'body/tbl[0]/sdt[0]'});
    _expectInputBack(bytes);
  });

  test('header, footer and nested tables are reported too', () {
    final Uint8List bytes = _bytes(
      _tbl(_tr(_tc('${_tbl(_sdt(_row('{{n}}')))}${_p('')}'))),
      header: '${_tbl('${_row('h')}${_sdt(_row('{{h}}'))}')}${_p('')}',
      footer: '${_tbl(_tr(_sdt(_tc(_p('{{f}}')))))}${_p('')}',
    );
    expect(_tags(bytes), <_Seen>[
      ('{{n}}', _control, 'body/tbl[0]/tr[0]/tc[0]/tbl[0]/sdt[0]'),
      ('{{h}}', _control, 'header1.xml/tbl[0]/sdt[0]'),
      ('{{f}}', _control, 'footer1.xml/tbl[0]/tr[0]/sdt[0]'),
    ]);
    final DocxResult filled = DocxTemplate(
      bytes,
    ).fill(<String, Object?>{'n': 'N', 'h': 'H', 'f': 'F'});
    expect(filled.warnings.map((DocxWarning w) => w.detail), <String>[
      '{{n}}',
      '{{h}}',
      '{{f}}',
    ]);
    expect(comparePackages(bytes, filled.bytes), isEmpty);
    _expectInputBack(bytes);
  });

  group('a control between the rows of a rows section', () {
    // It stays with the table: a repeat does not copy it and a removal of the
    // rows does not take it, so it is reported once whatever the section does.
    final Uint8List bytes = _bytes(
      _tbl(
        '${_row('head')}${_row('{{#s}}{{v}}')}${_sdt(_row('{{k}}'))}'
        '${_row('w{{/s}}')}${_sdt(_row('{{after}}'))}',
      ),
    );
    final List<Object> once = <Object>[
      ('{{k}}', _control, 1, 'body/tbl[0]/sdt[0]'),
      ('{{after}}', _control, 1, 'body/tbl[0]/sdt[1]'),
    ];

    void check(String what, Object? value) => test(what, () {
      final DocxResult r = DocxTemplate(
        bytes,
      ).fill(<String, Object?>{'s': value, 'k': 'K', 'after': 'X'});
      expect(_warned(r), once);
      final String xml = readDocxText(r.bytes)['word/document.xml']!;
      expect('{{k}}'.allMatches(xml), hasLength(1));
      expect('{{after}}'.allMatches(xml), hasLength(1));
    });
    check('repeated', <Object?>[
      <String, Object?>{'v': 1},
      <String, Object?>{'v': 2},
      <String, Object?>{'v': 3},
    ]);
    check('removed', false);
    check('shown once', <String, Object?>{'v': 1});

    test('missing: kept as written, and fill({}) gives the input back', () {
      final DocxResult r = DocxTemplate(bytes).fill(const <String, Object?>{});
      expect(
        _warned(r).where((Object? w) => once.contains(w)),
        unorderedEquals(once),
      );
      _expectInputBack(bytes);
    });

    test('is listed outside the section', () {
      final List<DocxTemplateTag> tags = DocxTemplate(bytes).tags;
      int depth(String text) =>
          tags.singleWhere((DocxTemplateTag t) => t.text == text).depth;
      expect(depth('{{v}}'), 1);
      expect(depth('{{k}}'), 0);
      expect(depth('{{after}}'), 0);
    });
  });

  test('a control around a cell of a repeated row is reported per copy, at '
      'the template row', () {
    final Uint8List bytes = _bytes(
      _tbl(
        '${_row('head')}'
        '${_tr('${_tc(_p('{{#s}}{{v}}'))}${_sdt(_tc(_p('{{k}}')))}${_tc(_p('{{/s}}'))}')}',
        columns: 3,
      ),
    );
    final DocxTemplateTag k = DocxTemplate(
      bytes,
    ).tags.singleWhere((DocxTemplateTag t) => t.text == '{{k}}');
    expect(k.depth, 1);
    List<Object> warned(Object? value) =>
        _warned(DocxTemplate(bytes).fill(<String, Object?>{'s': value}));
    expect(
      warned(<Object?>[
        <String, Object?>{'v': 1},
        <String, Object?>{'v': 2},
      ]),
      <Object>[
        (
          '{{k}}',
          _control,
          2,
          'body/tbl[0]/tr[1]/sdt[0] body/tbl[0]/tr[1]/sdt[0]',
        ),
      ],
    );
    expect(warned(false), isEmpty);
    _expectInputBack(bytes);
  });

  test('a table in a blocks section reports its controls per copy, and none '
      'when it is removed', () {
    final Uint8List bytes = _bytes(
      '${_p('{{#s}}')}${_tbl('${_row('r')}${_sdt(_row('{{k}}'))}')}'
      '${_p('{{/s}}')}',
    );
    List<Object> warned(Object? value) =>
        _warned(DocxTemplate(bytes).fill(<String, Object?>{'s': value}));
    expect(warned(<Object?>[1, 2]), <Object>[
      ('{{k}}', _control, 2, 'body/tbl[0]/sdt[0] body/tbl[0]/sdt[0]'),
    ]);
    expect(warned(false), isEmpty);
    expect(
      DocxTemplate(
        bytes,
      ).tags.singleWhere((DocxTemplateTag t) => t.text == '{{k}}').depth,
      1,
    );
  });

  test('a nested table in a repeated row reports its row controls per '
      'copy', () {
    final Uint8List bytes = _bytes(
      _tbl(
        '${_row('head')}'
        '${_tr(_tc('${_p('{{#s}}')}${_tbl('${_row('r')}${_sdt(_row('{{k}}'))}')}${_p('')}') + _tc(_p('{{/s}}')))}',
        columns: 2,
      ),
    );
    final DocxResult r = DocxTemplate(bytes).fill(<String, Object?>{
      's': <Object?>[1, 2],
    });
    expect(_warned(r), <Object>[
      (
        '{{k}}',
        _control,
        2,
        'body/tbl[0]/tr[1]/tc[0]/tbl[0]/sdt[0] body/tbl[0]/tr[1]/tc[0]/tbl[0]/sdt[0]',
      ),
    ]);
  });
}
