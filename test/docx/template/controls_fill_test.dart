// Tests what the template fill does inside the content controls the model
// types (plan D7, Rulings 11, 16 to 18, 20 and 21): a tag, a merge field and a
// picture placeholder in one are filled and the control stays, with its prompt
// state and its binding gone; an inline control is a level of its own and a
// block control a container. Documents are built in memory, so the tests run
// on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/template/fill.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../fixtures/m4_fixtures.dart' show png4x2;
import '../../support/read_xlsx.dart';
import '../support/localized_document.dart' show styleXml, stylesXmlOf;
import '../support/styles_documents.dart' show docxWithStyles;
import '../support/template_documents.dart';

String _r(String text) => templateRun(text);

String _p(String text) => templateParagraph(_r(text));

/// A control of [content], whose `w:sdtPr` holds [pr].
String _sdt(String content, {String pr = ''}) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

String _tbl(List<List<String>> rows) =>
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
    '${'<w:gridCol w:w="3000"/>' * rows.first.length}</w:tblGrid>'
    '${rows.map((List<String> r) => '<w:tr>${r.map((String c) => '<w:tc>$c</w:tc>').join()}</w:tr>').join()}'
    '</w:tbl>';

const String _bound = '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/>';

typedef _Filled = ({
  List<(DocxWarningCode, String?)> warnings,
  String text,
  String xml,
  DocxDocument doc,
});

/// [body], block XML, filled with [data], then saved and read again: the
/// fill's and the save's warnings, the body's text and its XML.
_Filled _fill(String body, Map<String, Object?> data, {String? footer}) =>
    _fillBytes(templateDocx(body: body, footer: footer), data);

_Filled _fillBytes(Uint8List bytes, Map<String, Object?> data) {
  final DocxResult result = DocxTemplate(bytes).fill(data);
  final DocxDocument doc = DocxDocument.open(result.bytes);
  return (
    warnings: <(DocxWarningCode, String?)>[
      for (final DocxWarning w in result.warnings) (w.code, w.detail),
    ],
    text: _text(doc.body.blocks),
    xml: utf8.decode(readXlsxBytes(result.bytes)['word/document.xml']!),
    doc: doc,
  );
}

/// The paragraphs of [blocks] joined by `|`, each control in brackets.
String _text(List<DocxBlock> blocks) => blocks
    .map(
      (DocxBlock b) => switch (b) {
        DocxParagraph() => b.inlines.map(_inlineText).join(),
        DocxTable() =>
          b.rows
              .map(
                (DocxTableRow r) =>
                    r.cells.map((DocxTableCell c) => _text(c.blocks)).join(','),
              )
              .join('/'),
        DocxBlockContentControl() => '[${_text(b.blocks)}]',
        DocxOpaqueBlock() => '?',
      },
    )
    .join('|');

String _inlineText(DocxInline inline) => inline is DocxInlineContentControl
    ? '[${inline.inlines.map(_inlineText).join()}]'
    : inline.text;

/// What [body]'s tags are: each with its location and its problem.
List<(String, String?, DocxWarningCode?)> _tags(
  String body,
) => <(String, String?, DocxWarningCode?)>[
  for (final DocxTemplateTag t in DocxTemplate(templateDocx(body: body)).tags)
    (t.text, t.location, t.problem),
];

void main() {
  const DocxWarningCode inControl = DocxWarningCode.templateTagInContentControl;
  const DocxWarningCode malformed = DocxWarningCode.templateSectionMalformed;
  const Map<String, Object?> data = <String, Object?>{
    'a': 'X',
    'b': 'Y',
    'yes': true,
    'no': false,
    'items': <Object?>[1, 2, 3],
  };

  group('a tag in a control', () {
    test('is filled in place and the control stays', () {
      final _Filled f = _fill(
        '${templateParagraph('${_r('1 {{a}} ')}${_sdt(_r('2 {{a}}'))}'
        '${_r(' {{b}}')}')}${_sdt('${_p('3')}${_p('{{b}}')}')}${_p('end')}',
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '1 X [2 X] Y|[3|Y]|end');
    });

    test('split over runs as Word splits it is filled', () {
      final _Filled f = _fill(
        templateParagraph(_sdt(wordSplitTag('{{a.b}}', boldFirstBrace: true))),
        <String, Object?>{
          'a': <String, Object?>{'b': 'X'},
        },
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]');
      expect(f.xml, contains('<w:rPr><w:b/></w:rPr>'));
    });

    test('is found through nested controls, a hyperlink and a cell', () {
      final _Filled f = _fill(
        '${_sdt(_sdt(_tbl(<List<String>>[
          <String>[
            _sdt(templateParagraph(_sdt(hyperlinkOf(<String>['{{a}}'])))),
            _p('{{b}}'),
          ],
        ])))}'
        '${_p('end')}',
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[[[[X]],Y]]|end');
    });

    test('is listed at its paragraph, through the control', () {
      expect(
        _tags(
          '${_p('{{a}}')}${_sdt('${_p('x')}${_p('{{a}}')}')}'
          '${_sdt(templateParagraph(_sdt(_r('{{b}}'))))}${_p('end')}',
        ),
        <(String, String?, DocxWarningCode?)>[
          ('{{a}}', 'body/p[0]', null),
          ('{{a}}', 'body/sdt[0]/p[1]', null),
          ('{{b}}', 'body/sdt[1]/p[0]', null),
        ],
      );
    });

    test('without a value warns at its paragraph and stays', () {
      final Uint8List bytes = templateDocx(
        body: '${_sdt(_p('{{yok}}'))}${_p('end')}',
      );
      final DocxResult result = DocxTemplate(bytes).fill(data);
      expect(result.warnings.single.code, DocxWarningCode.templateValueMissing);
      expect(result.warnings.single.locations, <String>['body/sdt[0]/p[0]']);
      expect(comparePackages(bytes, result.bytes), isEmpty);
    });

    test('that is locked is filled', () {
      final _Filled f = _fill(
        templateParagraph(
          _sdt(_r('{{a}}'), pr: '<w:lock w:val="sdtContentLocked"/>'),
        ),
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]');
      expect(f.xml, contains('sdtContentLocked'));
    });
  });

  group('a merge field in a control', () {
    for (final (String what, String field) in <(String, String)>[
      ('complex', complexMergeField(' MERGEFIELD a ', '«a»')),
      ('simple', simpleMergeField(' MERGEFIELD a ', '«a»')),
    ]) {
      test('is filled when $what', () {
        final _Filled f = _fill(
          '${templateParagraph(_sdt(field))}'
          '${_sdt(templateParagraph(field))}${_p('end')}',
          data,
        );
        expect(f.warnings, isEmpty);
        expect(f.text, '[X]|[X]|end');
        expect(f.xml, isNot(contains('MERGEFIELD')));
      });
    }
  });

  test('a picture placeholder in a control is filled', () {
    final String picture = inlinePictureRun().replaceFirst(
      'name="Picture 7"',
      'name="Picture 7" descr="{{logo}}"',
    );
    final _Filled f = _fillBytes(
      templateDocx(
        body:
            '${templateParagraph(_sdt(picture, pr: '<w:picture/>'))}'
            '${_sdt(templateParagraph(picture))}${_p('end')}',
        picture: true,
      ),
      <String, Object?>{'logo': OfficeImage(png4x2)},
    );
    expect(f.warnings, isEmpty);
    expect(f.xml, isNot(contains('{{logo}}')));
    expect(RegExp('<w:drawing').allMatches(f.xml), hasLength(2));
    expect(RegExp('<w:sdt>').allMatches(f.xml), hasLength(2));
  });

  test('a page number control in a footer stays, with a tag beside it', () {
    String gallery(String beside) => _sdt(
      templateParagraph('$beside${tagInFieldResult('2')}'),
      pr:
          '<w:id w:val="5"/><w:docPartObj><w:docPartGallery '
          'w:val="Page Numbers (Bottom of Page)"/><w:docPartUnique/>'
          '</w:docPartObj>',
    );
    final Uint8List plain = templateDocx(
      body: _p('x'),
      footer:
          '${gallery('<w:r w:rsidR="00A1B2C3"><w:t>X</w:t></w:r>')}${_p('')}',
    );
    final DocxResult result = DocxTemplate(
      templateDocx(body: _p('x'), footer: '${gallery(_r('{{a}}'))}${_p('')}'),
    ).fill(data);
    expect(result.warnings, isEmpty);
    expect(comparePackages(plain, result.bytes), isEmpty);
  });

  test('a tag in a field result in a control is malformed', () {
    final String body = templateParagraph(_sdt(tagInFieldResult('{{a}}')));
    expect(_tags(body).single.$3, DocxWarningCode.templateTagMalformed);
    expect(_fill(body, data).text, '[{{a}}]');
  });

  group('a tag across the edge of an inline control', () {
    for (final (String what, String inner) in <(String, String)>[
      ('starting in it', '${_sdt(_r('x {{a'))}${_r('}} y')}'),
      ('ending in it', '${_r('x {{a')}${_sdt(_r('}} y'))}'),
      ('around it', '${_r('{{')}${_sdt(_r('a'))}${_r('}}')}'),
      ('from one to the next', '${_sdt(_r('{{a'))}${_sdt(_r('}}'))}'),
      ('from a hyperlink', '${hyperlinkOf(<String>['{{a'])}${_sdt(_r('}}'))}'),
    ]) {
      test('$what warns and stays', () {
        final Uint8List bytes = templateDocx(body: templateParagraph(inner));
        final DocxResult result = DocxTemplate(bytes).fill(data);
        expect(
          result.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[(inControl, '{{a}}')],
        );
        expect(comparePackages(bytes, result.bytes), isEmpty);
      });
    }
  });

  group('a section', () {
    test('inside an inline control repeats in it', () {
      final _Filled f = _fill(
        templateParagraph(
          '${_r('a ')}${_sdt(_r('b{{#items}}({{.}}){{/items}}c'))}'
          '${_r(' d')}',
        ),
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, 'a [b(1)(2)(3)c] d');
    });

    test('inside an inline control is removed there', () {
      final _Filled f = _fill(
        templateParagraph(_sdt(_r('b{{#no}}x{{/no}}c'))),
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[bc]');
    });

    test('around an inline control repeats it, with ids of their own', () {
      final _Filled f = _fill(
        templateParagraph(
          '${_r('{{#items}}')}${_sdt(_r('{{.}}'), pr: '<w:id w:val="9"/>')}'
          '${_r('{{/items}}')}',
        ),
        data,
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[1][2][3]');
      expect(
        f.doc.body.contentControls.map((DocxContentControl c) => c.id).toSet(),
        hasLength(3),
      );
    });

    test('with one tag in an inline control is malformed', () {
      final _Filled f = _fill(
        templateParagraph('${_sdt(_r('{{#yes}}x'))}${_r('{{/yes}}')}'),
        data,
      );
      expect(f.warnings.map(((DocxWarningCode, String?) w) => w.$1), <Object>[
        malformed,
        malformed,
      ]);
      expect(f.text, '[{{#yes}}x]{{/yes}}');
    });

    test('in a block control of a cell opens no row section', () {
      final _Filled f = _fill(
        '${_tbl(<List<String>>[
          <String>['${_sdt(_p('{{#items}}'))}${_p('x')}', _p('{{/items}}')],
        ])}${_p('end')}',
        data,
      );
      expect(f.warnings.map(((DocxWarningCode, String?) w) => w.$1), <Object>[
        malformed,
        malformed,
      ]);
      expect(f.text, '[{{#items}}]|x,{{/items}}|end');
    });

    test('over rows may have its tags in inline controls of the cells', () {
      for (final (String open, String close) in <(String, String)>[
        (_sdt(_r('{{#items}}a')), _r('b{{/items}}')),
        (_sdt(_r('{{#items}}a')), _sdt(_r('b{{/items}}'))),
      ]) {
        final _Filled f = _fill(
          '${_tbl(<List<String>>[
            <String>[templateParagraph(open), templateParagraph(close)],
          ])}${_p('end')}',
          data,
        );
        expect(f.warnings, isEmpty);
        expect(f.text.replaceAll(RegExp(r'[\[\]]'), ''), 'a,b/a,b/a,b|end');
      }
    });

    test('beside a field in an inline control is not alone', () {
      expect(
        _tags(
          '${templateParagraph('${_r('{{#yes}}')}${_sdt(tagInFieldResult(''))}')}'
          '${_p('x')}${_p('{{/yes}}')}',
        ).map(((String, String?, DocxWarningCode?) t) => t.$3),
        <Object>[malformed, malformed],
      );
    });
  });

  group('a filled control', () {
    /// A prompt in a style the document calls `Placeholder Text`.
    Uint8List prompt(String text, {String pr = '<w:showingPlcHdr/>'}) {
      final String run =
          '<w:r><w:rPr><w:rStyle w:val="Yer"/><w:b/></w:rPr>'
          '<w:t>$text</w:t></w:r>';
      return docxWithStyles(
        styles: stylesXmlOf(<String>[
          styleXml('character', 'Yer', 'Placeholder Text'),
        ]),
        document:
            '<w:document xmlns:w="${Ns.w}"><w:body><w:p>${_sdt(run, pr: pr)}'
            '</w:p>${_sdt('<w:p>$run</w:p>', pr: pr)}<w:p/><w:sectPr/>'
            '</w:body></w:document>',
      );
    }

    test('whose prompt was the tag no longer shows a prompt', () {
      final _Filled f = _fillBytes(prompt('{{a}}'), data);
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]|[X]|');
      expect(f.xml, isNot(contains('showingPlcHdr')));
      expect(f.xml, isNot(contains('w:rStyle')));
      expect(RegExp('<w:b/>').allMatches(f.xml), hasLength(2));
    });

    test('whose prompt was a merge field gives its value no prompt style', () {
      final String styled = complexMergeField(' MERGEFIELD a ', '«a»')
          .replaceAllMapped(
            RegExp('<w:r ([^>]*)>'),
            (Match m) =>
                '<w:r ${m[1]}><w:rPr><w:rStyle w:val="PlaceholderText"/>'
                '</w:rPr>',
          );
      final _Filled f = _fill(
        templateParagraph(_sdt(styled, pr: '<w:showingPlcHdr/>')),
        data,
      );
      expect(f.text, '[X]');
      expect(f.xml, isNot(contains('PlaceholderText')));
      expect(f.xml, isNot(contains('showingPlcHdr')));
    });

    test('whose prompt was a simple merge field shows no prompt either', () {
      final _Filled f = _fill(
        templateParagraph(
          _sdt(
            '<w:fldSimple w:instr=" MERGEFIELD a "><w:r><w:rPr>'
            '<w:rStyle w:val="PlaceholderText"/></w:rPr><w:t>x</w:t></w:r>'
            '</w:fldSimple>',
            pr: '<w:showingPlcHdr/>',
          ),
        ),
        data,
      );
      expect(f.text, '[X]');
      expect(f.xml, isNot(contains('PlaceholderText')));
      expect(f.xml, isNot(contains('showingPlcHdr')));
    });

    test('keeps its prompt when the tag stays', () {
      final Uint8List bytes = prompt('{{yok}}');
      final DocxResult result = DocxTemplate(bytes).fill(data);
      expect(comparePackages(bytes, result.bytes), isEmpty);
    });

    test('loses its binding, and the save warns', () {
      const DocxWarningCode removed =
          DocxWarningCode.contentControlBindingRemoved;
      for (final String body in <String>[
        templateParagraph(_sdt(_r('{{a}}'), pr: _bound)),
        templateParagraph(
          _sdt(complexMergeField(' MERGEFIELD a ', 'x'), pr: _bound),
        ),
        templateParagraph(_sdt(_r('{{#no}}x{{/no}}'), pr: _bound)),
        '${_sdt(_p('{{a}}'), pr: _bound)}${_p('end')}',
        '${_sdt('${_p('{{#no}}')}${_p('x')}${_p('{{/no}}')}', pr: _bound)}'
            '${_p('end')}',
        // A control around the one with the tag holds the value as well.
        '${_sdt(_tbl(<List<String>>[
          <String>[templateParagraph(_sdt(_r('{{a}}')))],
        ]), pr: _bound)}${_p('end')}',
      ]) {
        final _Filled f = _fill(body, data);
        expect(f.warnings.single.$1, removed, reason: body);
        expect(f.xml, isNot(contains('dataBinding')), reason: body);
      }
    });

    test('keeps its binding when nothing in it is filled', () {
      final _Filled f = _fill(
        '${templateParagraph('${_sdt(_r('x'), pr: _bound)}${_r('{{a}}')}')}'
        '${_sdt(_p('{{yok}}'), pr: _bound)}${_p('end')}',
        data,
      );
      expect(f.warnings.map(((DocxWarningCode, String?) w) => w.$1), <Object>[
        DocxWarningCode.templateValueMissing,
      ]);
      expect(RegExp('dataBinding').allMatches(f.xml), hasLength(2));
    });

    test('two copies of a bound control filled show two values', () {
      final _Filled f = _fill(
        '${_p('{{#items}}')}${_sdt(_p('{{.}}'), pr: _bound)}'
        '${_p('{{/items}}')}${_p('end')}',
        <String, Object?>{
          'items': <Object?>['one', 'two'],
        },
      );
      expect(f.text, '[one]|[two]|end');
      expect(f.xml, isNot(contains('dataBinding')));
    });
  });

  test('a fill without a value for a control gives the input back', () {
    final Uint8List bytes = templateDocx(
      body:
          '${templateParagraph('${_sdt(_r('{{a}}'), pr: _bound)}'
          '${_sdt(complexMergeField(' MERGEFIELD a ', 'x'), pr: '<w:showingPlcHdr/>')}')}'
          '${_sdt('${_p('{{#items}}')}${_p('{{.}}')}${_p('{{/items}}')}', pr: _bound)}'
          '${_p('end')}',
    );
    final DocxResult result = DocxTemplate(bytes).fill(<String, Object?>{});
    expect(comparePackages(bytes, result.bytes), isEmpty);
  });

  test('undoing the fill of controls gives the input back', () {
    final DocxDocument doc = DocxDocument.open(
      templateDocx(
        body:
            '${templateParagraph('${_sdt(_r('{{a}}'), pr: _bound)}'
            '${_sdt(_r('{{#items}}{{.}}{{/items}}'), pr: '<w:showingPlcHdr/>')}')}'
            '${_sdt('${_p('{{#no}}')}${_p('{{.}}')}${_p('{{/no}}')}', pr: _bound)}'
            '${_p('end')}',
      ),
    );
    final Uint8List before = doc.save().bytes;
    final changes = fillTemplateWithChanges(
      doc,
      data,
      const FillSettings(locale: FormatLocale.enUS),
    ).changes;
    expect(comparePackages(before, doc.save().bytes), isNotEmpty);
    changeLogOf(doc).revertSet(changes);
    expect(comparePackages(before, doc.save().bytes), isEmpty);
  });
}
