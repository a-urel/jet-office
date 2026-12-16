// Tests a content control as a placeholder of the template fill (plan D7,
// Rulings 19 to 21; decision 0030, point 7): one whose `w:tag` is a value tag
// in braces is filled by its kind and keeps the bare name. Documents are built
// in memory, so the tests run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/template/fill.dart';
import 'package:jet_office/src/opc/change_log.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../fixtures/m4_fixtures.dart' show png4x2;
import '../../support/read_xlsx.dart';
import '../support/template_documents.dart';

String _r(String text) => templateRun(text);

String _p(String text) => templateParagraph(_r(text));

String _sdt(String content, {String pr = ''}) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

/// A control of [content] whose `w:tag` is [tag] and whose kind element is
/// [kind].
String _holder(String tag, String content, {String kind = '<w:text/>'}) =>
    _sdt(content, pr: '<w:tag w:val="$tag"/>$kind');

/// A paragraph of one inline control holding the text `old`.
String _line(String tag, {String kind = '<w:text/>'}) =>
    templateParagraph(_holder(tag, _r('old'), kind: kind));

String _tbl(List<List<String>> rows) =>
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
    '${'<w:gridCol w:w="3000"/>' * rows.first.length}</w:tblGrid>'
    '${rows.map((List<String> r) => '<w:tr>${r.map((String c) => '<w:tc>$c</w:tc>').join()}</w:tr>').join()}'
    '</w:tbl>';

const String _items =
    '<w:listItem w:displayText="Choose" w:value=""/>'
    '<w:listItem w:displayText="Paid" w:value="p"/>'
    '<w:listItem w:displayText="p" w:value="x"/>'
    '<w:listItem w:displayText="One" w:value="1.00"/>';
const String _combo = '<w:comboBox>$_items</w:comboBox>';
const String _drop = '<w:dropDownList>$_items</w:dropDownList>';
const String _date =
    '<w:date w:fullDate="2020-01-02T00:00:00Z">'
    '<w:dateFormat w:val="dd.MM.yyyy"/><w:lid w:val="tr-TR"/></w:date>';
const String _checked =
    '<w14:checkbox><w14:checked w14:val="1"/></w14:checkbox>';
const String _unchecked =
    '<w14:checkbox><w14:checked w14:val="0"/></w14:checkbox>';
const String _bound = '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/>';

String _picture({String? descr}) => descr == null
    ? inlinePictureRun()
    : inlinePictureRun().replaceFirst(
        'name="Picture 7"',
        'name="Picture 7" descr="$descr"',
      );

typedef _Filled = ({
  List<(DocxWarningCode, String?)> warnings,
  List<DocxWarning> raw,
  String text,
  String xml,
  DocxDocument doc,
  Uint8List bytes,
});

_Filled _fill(
  String body,
  Map<String, Object?> data, {
  DocxTemplateOptions options = const DocxTemplateOptions(),
  String? footer,
}) {
  final DocxResult result = DocxTemplate(
    _doc(body, footer: footer),
  ).fill(data, options: options);
  final DocxDocument doc = DocxDocument.open(result.bytes);
  return (
    warnings: <(DocxWarningCode, String?)>[
      for (final DocxWarning w in result.warnings) (w.code, w.detail),
    ],
    raw: result.warnings,
    text: _text(doc.body.blocks),
    xml: utf8.decode(readXlsxBytes(result.bytes)['word/document.xml']!),
    doc: doc,
    bytes: result.bytes,
  );
}

/// The template of [body], with the prefix of check boxes declared.
Uint8List _doc(String body, {String? footer}) => templateDocx(
  body: body.replaceAll(
    '<w14:checkbox>',
    '<w14:checkbox xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml">',
  ),
  footer: footer,
  picture: true,
);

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

DocxContentControl _first(_Filled f) => f.doc.body.contentControls.first;

List<(DocxTemplateTagKind, String, String?, DocxWarningCode?)> _tags(
  String body,
) => <(DocxTemplateTagKind, String, String?, DocxWarningCode?)>[
  for (final DocxTemplateTag t in DocxTemplate(_doc(body)).tags)
    (t.kind, t.text, t.location, t.problem),
];

void main() {
  const DocxWarningCode missing = DocxWarningCode.templateValueMissing;
  const DocxWarningCode notText = DocxWarningCode.templateValueNotText;
  const DocxWarningCode notPicture = DocxWarningCode.templateValueNotPicture;
  const DocxWarningCode notInList = DocxWarningCode.templateValueNotInList;
  const DocxWarningCode limit = DocxWarningCode.templateLimitExceeded;
  final OfficeImage image = OfficeImage(png4x2);

  group('a text control', () {
    for (final (String what, String kind) in <(String, String)>[
      ('plain text', '<w:text/>'),
      ('rich text', '<w:richText/>'),
      ('no kind', ''),
      ('combo box', _combo),
    ]) {
      test('of $what takes the value and the bare name', () {
        final _Filled f = _fill(
          '${_line('{{firma.unvan}}', kind: kind)}'
          '${_holder(' {{firma.unvan}} ', '${_p('x')}${_p('y')}', kind: kind)}'
          '${_p('end')}',
          <String, Object?>{
            'firma': <String, Object?>{'unvan': 'Acme'},
          },
        );
        expect(f.warnings, isEmpty);
        expect(f.text, '[Acme]|[Acme]|end');
        expect(
          f.doc.body.contentControls.map((DocxContentControl c) => c.tag),
          <String>['firma.unvan', 'firma.unvan'],
        );
      });

      test('of $what keeps its content for a value that is not text', () {
        for (final Object? value in <Object?>[
          <Object?>[1],
          <String, Object?>{'x': 1},
          image,
        ]) {
          final Uint8List bytes = _doc(_line('{{a}}', kind: kind));
          final DocxResult r = DocxTemplate(
            bytes,
          ).fill(<String, Object?>{'a': value});
          expect(r.warnings.single.code, notText);
          expect(r.warnings.single.detail, '{{a}}');
          expect(comparePackages(bytes, r.bytes), isEmpty);
        }
      });

      test('of $what is emptied by null and the empty text', () {
        for (final Object? value in <Object?>[null, '']) {
          final _Filled f = _fill(
            '${_line('{{a}}', kind: kind)}'
            '${_holder('{{a}}', _p('x'), kind: kind)}${_p('end')}',
            <String, Object?>{'a': value},
          );
          expect(f.warnings, isEmpty);
          expect(f.text, '[]|[]|end');
          expect(_first(f).tag, 'a');
        }
      });
    }

    test('shows a value with the format of its tag', () {
      final _Filled f = _fill(
        '${_line('{{a:#,##0.00}}')}${_line('{{a}}')}${_line('{{d:yyyy}}')}',
        <String, Object?>{'a': 1234.5, 'd': DateTime(2026, 12, 16)},
        options: const DocxTemplateOptions(locale: FormatLocale.trTR),
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[1.234,50]|[1234,5]|[2026]');
      expect(_first(f).tag, 'a');
    });

    test('takes a text of two lines', () {
      final _Filled f = _fill(_line('{{a}}'), <String, Object?>{'a': 'x\ny'});
      expect(f.text, '[x\ny]');
      expect(f.xml, contains('w:multiLine="1"'));
    });

    test('that shows its prompt stops showing it, and a lock stays', () {
      final _Filled f = _fill(
        _line(
          '{{a}}',
          kind: '<w:lock w:val="sdtContentLocked"/><w:showingPlcHdr/><w:text/>',
        ),
        <String, Object?>{'a': 'X'},
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]');
      expect(f.xml, isNot(contains('showingPlcHdr')));
      expect(f.xml, contains('sdtContentLocked'));
    });
  });

  group('a drop-down control', () {
    test('takes the item by its value, then by its text', () {
      for (final (Object value, String shown) in <(Object, String)>[
        ('p', 'Paid'),
        ('Paid', 'Paid'),
        ('x', 'p'),
      ]) {
        final _Filled f = _fill(
          '${_line('{{a}}', kind: _drop)}'
          '${_holder('{{a}}', _p('old'), kind: _drop)}${_p('end')}',
          <String, Object?>{'a': value},
        );
        expect(f.warnings, isEmpty);
        expect(f.text, '[$shown]|[$shown]|end');
        expect(_first(f).tag, 'a');
      }
    });

    test('looks the formatted text up', () {
      final _Filled f = _fill(
        _line('{{a:0.00}}', kind: _drop),
        <String, Object?>{'a': 1},
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[One]');
    });

    test('does not change for a value it does not list', () {
      final Uint8List bytes = _doc(_line('{{a}}', kind: _drop));
      for (final (Object value, DocxWarningCode code)
          in <(Object, DocxWarningCode)>[
            ('nope', notInList),
            (<Object?>[1], notText),
          ]) {
        final DocxResult r = DocxTemplate(
          bytes,
        ).fill(<String, Object?>{'a': value});
        expect(
          r.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[(code, '{{a}}')],
        );
        expect(comparePackages(bytes, r.bytes), isEmpty);
      }
    });

    test('is emptied by null and the empty text without a warning', () {
      for (final Object? value in <Object?>[null, '']) {
        final _Filled f = _fill(_line('{{a}}', kind: _drop), <String, Object?>{
          'a': value,
        });
        expect(f.warnings, isEmpty);
        expect(f.text, '[]');
        expect(_first(f).tag, 'a');
      }
    });
  });

  group('a date control', () {
    test('takes a DateTime in its own format', () {
      final _Filled f = _fill(
        '${_line('{{a}}', kind: _date)}'
        '${_holder('{{a}}', _p('x'), kind: _date)}${_p('end')}',
        <String, Object?>{'a': DateTime(2026, 12, 16, 13)},
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[16.12.2026]|[16.12.2026]|end');
      expect(_first(f).date, DateTime.utc(2026, 12, 16));
      expect(_first(f).tag, 'a');
    });

    test('shows a DateTime in the format of the tag, which wins', () {
      final _Filled f = _fill(
        _line('{{a:d mmmm yyyy}}', kind: _date),
        <String, Object?>{'a': DateTime(2026, 12, 16)},
        options: const DocxTemplateOptions(locale: FormatLocale.deDE),
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[16 Dezember 2026]');
      expect(_first(f).date, DateTime.utc(2026, 12, 16));
      expect(f.xml, contains('w:dateFormat w:val="dd.MM.yyyy"'));
    });

    test('takes other text as text and has no date then', () {
      for (final (Object? value, String shown) in <(Object?, String)>[
        ('soon', 'soon'),
        (5, '5'),
        ('', ''),
        (null, ''),
      ]) {
        final _Filled f = _fill(_line('{{a}}', kind: _date), <String, Object?>{
          'a': value,
        });
        expect(f.warnings, isEmpty);
        expect(f.text, '[$shown]');
        expect(_first(f).date, isNull);
        expect(f.xml, isNot(contains('fullDate')));
        expect(_first(f).tag, 'a');
      }
    });

    test('takes a year w:fullDate cannot hold as text', () {
      final _Filled f = _fill(_line('{{a}}', kind: _date), <String, Object?>{
        'a': DateTime(12026, 1, 2),
      });
      expect(f.xml, isNot(contains('fullDate')));
      expect(_first(f).tag, 'a');
    });

    test('keeps its content for a value that is not text', () {
      final Uint8List bytes = _doc(_line('{{a}}', kind: _date));
      final DocxResult r = DocxTemplate(bytes).fill(<String, Object?>{
        'a': <Object?>[1],
      });
      expect(r.warnings.single.code, notText);
      expect(comparePackages(bytes, r.bytes), isEmpty);
    });
  });

  group('a check box control', () {
    test('is unchecked by what removes a section', () {
      for (final Object? value in <Object?>[null, false, '', <Object?>[]]) {
        final _Filled f = _fill(
          _line('{{a}}', kind: _checked),
          <String, Object?>{'a': value},
        );
        expect(f.warnings, isEmpty);
        expect(_first(f).isChecked, isFalse, reason: '$value');
        expect(f.text, '[☐]');
        expect(_first(f).tag, 'a');
      }
    });

    test('is checked by any other value', () {
      for (final Object? value in <Object?>[
        true,
        0,
        'no',
        <Object?>[null],
        <String, Object?>{},
        image,
      ]) {
        final _Filled f = _fill(
          '${_line('{{a}}', kind: _unchecked)}'
          '${_holder('{{a}}', _p('☐'), kind: _unchecked)}${_p('end')}',
          <String, Object?>{'a': value},
        );
        expect(f.warnings, isEmpty);
        expect(_first(f).isChecked, isTrue, reason: '$value');
        expect(f.text, '[☒]|[☒]|end');
      }
    });

    test('has no current item outside every section', () {
      final Uint8List bytes = _doc(_line('{{.}}', kind: _unchecked));
      for (final Map<String, Object?> data in <Map<String, Object?>>[
        <String, Object?>{},
        <String, Object?>{'a': 1},
      ]) {
        final DocxResult r = DocxTemplate(bytes).fill(data);
        expect(r.warnings.single.code, missing);
        expect(comparePackages(bytes, r.bytes), isEmpty);
      }
    });
  });

  group('a picture control', () {
    const String kind = '<w:picture/>';

    test('takes the image, inline and around a paragraph', () {
      final _Filled f = _fill(
        '${templateParagraph(_holder('{{logo}}', _picture(), kind: kind))}'
        '${_holder('{{logo}}', templateParagraph(_picture(descr: '{{x}}')), kind: kind)}'
        '${_p('end')}',
        <String, Object?>{
          'logo': DocxTemplatePicture(image, description: 'New'),
        },
      );
      expect(f.warnings, isEmpty);
      expect(RegExp('descr="New"').allMatches(f.xml), hasLength(2));
      expect(RegExp('<w:drawing').allMatches(f.xml), hasLength(2));
      expect(f.xml, isNot(contains('{{')));
      expect(_first(f).tag, 'logo');
      expect(_first(f).type, DocxContentControlType.picture);
    });

    test('stays for null, and for what is no picture with a warning', () {
      final Uint8List bytes = _doc(
        templateParagraph(_holder('{{logo}}', _picture(), kind: kind)),
      );
      for (final (Map<String, Object?> data, List<DocxWarningCode> codes)
          in <(Map<String, Object?>, List<DocxWarningCode>)>[
            (<String, Object?>{'logo': null}, <DocxWarningCode>[]),
            (<String, Object?>{'logo': 'x'}, <DocxWarningCode>[notPicture]),
            (
              <String, Object?>{
                'logo': OfficeImage(Uint8List.fromList(<int>[1, 2, 3])),
              },
              <DocxWarningCode>[notPicture],
            ),
            (<String, Object?>{}, <DocxWarningCode>[missing]),
          ]) {
        for (final bool remove in <bool>[false, true]) {
          final DocxResult r = DocxTemplate(
            bytes,
          ).fill(data, options: DocxTemplateOptions(removeMissing: remove));
          expect(r.warnings.map((DocxWarning w) => w.code), codes);
          expect(comparePackages(bytes, r.bytes), isEmpty);
        }
      }
    });

    test('without one picture, or with a format, is no placeholder', () {
      for (final (String tag, String content, DocxWarningCode code)
          in <(String, String, DocxWarningCode)>[
            ('{{logo}}', _r('x'), DocxWarningCode.templateTagNotTyped),
            (
              '{{logo}}',
              '${_picture()}${_picture()}',
              DocxWarningCode.templateTagNotTyped,
            ),
            ('{{logo:0}}', _picture(), DocxWarningCode.templateTagMalformed),
          ]) {
        final String body = templateParagraph(
          _holder(tag, content, kind: kind),
        );
        expect(_tags(body).single.$4, code);
        expect(
          _fill(body, <String, Object?>{'logo': image}).warnings.single.$1,
          code,
        );
      }
    });
  });

  group('a control of another kind', () {
    for (final (String what, String kind) in <(String, String)>[
      (
        'a gallery',
        '<w:docPartObj><w:docPartGallery w:val="Custom"/></w:docPartObj>',
      ),
      ('a group', '<w:group/>'),
      ('a citation', '<w:citation/>'),
      ('two kinds', '<w:text/><w:date/>'),
    ]) {
      test('such as $what is no placeholder', () {
        final String body =
            '${_holder('{{a}}', _p('x {{b}}'), kind: kind)}${_p('end')}';
        final _Filled f = _fill(body, <String, Object?>{'a': 'X', 'b': 'Y'});
        expect(f.warnings, <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagNotTyped, '{{a}}'),
        ]);
        expect(f.raw.single.locations, <String>['body/sdt[0]']);
        expect(f.text, '[x Y]|end');
        expect(_first(f).tag, '{{a}}');
      });
    }
  });

  group('a missing name', () {
    test('warns and leaves the control', () {
      for (final String kind in <String>[
        '<w:text/>',
        _combo,
        _drop,
        _date,
        _checked,
      ]) {
        final Uint8List bytes = _doc(_line('{{a}}', kind: kind));
        final DocxResult r = DocxTemplate(bytes).fill(<String, Object?>{});
        expect(
          r.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[(missing, '{{a}}')],
        );
        expect(comparePackages(bytes, r.bytes), isEmpty);
      }
    });

    test('with removeMissing empties a text, a list or a date', () {
      for (final String kind in <String>[
        '<w:text/>',
        '',
        _combo,
        _drop,
        _date,
      ]) {
        final _Filled f = _fill(
          _line('{{a}}', kind: kind),
          <String, Object?>{},
          options: const DocxTemplateOptions(removeMissing: true),
        );
        expect(f.warnings, <(DocxWarningCode, String?)>[(missing, '{{a}}')]);
        expect(f.text, '[]');
        expect(_first(f).date, isNull);
        expect(_first(f).tag, 'a');
      }
    });

    test('with removeMissing leaves a check box', () {
      final Uint8List bytes = _doc(_line('{{a}}', kind: _checked));
      final DocxResult r = DocxTemplate(bytes).fill(
        <String, Object?>{},
        options: const DocxTemplateOptions(removeMissing: true),
      );
      expect(r.warnings.single.code, missing);
      expect(comparePackages(bytes, r.bytes), isEmpty);
    });
  });

  group('what stands in a control placeholder', () {
    test('goes unreported when the control is filled', () {
      final _Filled f = _fill(
        '${templateParagraph('${_r('{{b}} ')}'
        '${_holder('{{a}}', '${_r('{{yok}} {{#x}}{{b}}{{/x}} {{/z}} {{bad')}${complexMergeField(' MERGEFIELD q ', 'v')}')}'
        '${_r(' {{b}}')}')}'
        '${_holder('{{a}}', '${_p('{{#b}}')}${_holder('{{b}}', _p('{{yok}}'))}${_p('{{/b}}')}${_tbl(<List<String>>[
          <String>[_p('{{yok}}')],
        ])}${_p('')}', kind: '')}'
        '${_p('end')}',
        <String, Object?>{'a': 'X', 'b': 'Y'},
      );
      expect(f.warnings, isEmpty);
      expect(f.text, 'Y [X] Y|[X]|end');
    });

    test('is filled as any other when the control is not', () {
      final _Filled f = _fill(
        '${templateParagraph(_holder('{{yok}}', _r('{{a}} {{#b}}({{.}}){{/b}}')))}'
        '${_holder('{{yok}}', '${_p('{{#b}}')}${_holder('{{.}}', _p('old'))}${_p('{{/b}}')}', kind: '')}'
        '${_p('end')}',
        <String, Object?>{
          'a': 'X',
          'b': <Object?>[1, 2],
        },
      );
      expect(f.warnings, <(DocxWarningCode, String?)>[(missing, '{{yok}}')]);
      expect(f.raw.single.locations, <String>['body/p[0]', 'body/sdt[0]']);
      expect(f.text, '[X (1)(2)]|[[1]|[2]]|end');
    });

    test('a section with one tag in a filled control is malformed', () {
      final _Filled f = _fill(
        '${templateParagraph(_holder('{{a}}', _r('{{#b}}')))}'
        '${_p('{{c}}')}${_p('{{/b}}')}${_p('end')}',
        <String, Object?>{
          'a': 'X',
          'b': <Object?>[1, 2],
          'c': 'Z',
        },
      );
      expect(f.warnings, <(DocxWarningCode, String?)>[
        (DocxWarningCode.templateSectionMalformed, '{{/b}}'),
      ]);
      expect(f.text, '[X]|Z|{{/b}}|end');
    });

    test('a section whose tags are in two filled controls goes', () {
      final _Filled f = _fill(
        '${templateParagraph(_holder('{{a}}', _r('{{#b}}')))}'
        '${_p('{{c}}')}${templateParagraph(_holder('{{a}}', _r('{{/b}}')))}'
        '${_p('end')}',
        <String, Object?>{
          'a': 'X',
          'b': <Object?>[1, 2],
          'c': 'Z',
        },
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]|Z|[X]|end');
    });
  });

  group('the tag of a control', () {
    test('that is a section tag is malformed', () {
      for (final String tag in <String>['{{#a}}', '{{^a}}', '{{/a}}']) {
        final String body = _line(tag);
        final Uint8List bytes = _doc(body);
        final DocxResult r = DocxTemplate(
          bytes,
        ).fill(<String, Object?>{'a': 'X'});
        expect(
          r.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateSectionMalformed, tag),
          ],
        );
        expect(comparePackages(bytes, r.bytes), isEmpty);
      }
    });

    test('that is more than one tag is malformed', () {
      for (final String tag in <String>['No {{a}}', '{{a}}{{b}}', '{{a']) {
        final _Filled f = _fill(_line(tag), <String, Object?>{'a': 'X'});
        expect(f.warnings, <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagMalformed, tag),
        ]);
        expect(f.text, '[old]');
      }
    });

    test('without braces is never read', () {
      for (final String tag in <String>['a', '{a}', '']) {
        final String body = _line(tag);
        expect(_tags(body), isEmpty);
        final Uint8List bytes = _doc(body);
        final DocxResult r = DocxTemplate(
          bytes,
        ).fill(<String, Object?>{'a': 'X'});
        expect(r.warnings, isEmpty);
        expect(comparePackages(bytes, r.bytes), isEmpty);
      }
    });

    test('in a field result is malformed', () {
      final String body = templateParagraph(
        tagInFieldResult('2').replaceFirst(_r('2'), _holder('{{a}}', _r('2'))),
      );
      expect(_tags(body).single.$4, DocxWarningCode.templateTagMalformed);
      expect(_fill(body, <String, Object?>{'a': 'X'}).text, '2');
    });

    test('of the current item has no name left', () {
      final _Filled f = _fill(
        '${templateParagraph('${_r('{{#a}}')}${_holder('{{.}}', _r('old'))}${_r('{{/a}}')}')}'
        '${_p('end')}',
        <String, Object?>{
          'a': <Object?>[1, 2],
        },
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[1][2]|end');
      expect(_first(f).tag, isNull);
    });
  });

  group('a section', () {
    test('repeats a row of a text, a list and a check box control', () {
      final _Filled f = _fill(
        '${_tbl(<List<String>>[
          <String>[templateParagraph('${_r('{{#rows}}')}${_holder('{{name}}', _r('n'), kind: '<w:id w:val="3"/><w:text/>')}'), _holder('{{state}}', _p('s'), kind: '<w:id w:val="4"/>$_drop'), templateParagraph('${_holder('{{ok}}', _r('☐'), kind: '<w:id w:val="5"/>$_unchecked')}${_holder('{{all}}', _r('o'), kind: '<w:id w:val="6"/><w:text/>')}${_r('{{/rows}}')}')],
        ])}${_p('end')}',
        <String, Object?>{
          'all': 'O',
          'name': 'outer',
          'rows': <Object?>[
            <String, Object?>{'name': 'A', 'state': 'p', 'ok': true},
            <String, Object?>{'state': 'x', 'ok': false},
          ],
        },
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[A],[Paid],[☒][O]/[outer],[p],[☐][O]|end');
      final List<DocxContentControl> controls = f.doc.body.contentControls
          .toList();
      expect(
        controls.map((DocxContentControl c) => c.id).toSet(),
        hasLength(8),
      );
    });

    test('with a tag in a control of its own rows fills it per copy', () {
      final _Filled f = _fill(
        '${_tbl(<List<String>>[
          <String>[templateParagraph(_holder('{{name}}', _r('{{#rows}}x'))), _p('{{name}}{{/rows}}')],
        ])}${_p('end')}',
        <String, Object?>{
          'name': 'outer',
          'rows': <Object?>[
            <String, Object?>{'name': 'A'},
            <String, Object?>{'name': 'B'},
          ],
        },
      );
      expect(f.warnings, isEmpty);
      expect(f.text, '[A],A/[B],B|end');
    });

    test('holds an empty control right before its end', () {
      final String body = templateParagraph(
        '${_r('{{#a}}')}${_holder('{{n}}', '')}${_r('{{/a}}')}',
      );
      expect(
        DocxTemplate(
          _doc(body),
        ).tags.map((DocxTemplateTag t) => (t.text, t.depth)),
        <(String, int)>[('{{#a}}', 0), ('{{n}}', 1), ('{{/a}}', 0)],
      );
      final _Filled f = _fill(body, <String, Object?>{
        'n': 'outer',
        'a': <Object?>[
          <String, Object?>{'n': 1},
          <String, Object?>{'n': 2},
        ],
      });
      expect(f.warnings, isEmpty);
      expect(f.text, '[1][2]');
    });

    test('copies a bound control, and each copy filled shows its value', () {
      for (final String body in <String>[
        templateParagraph(
          '${_r('{{#a}}')}${_holder('{{.}}', _r('x'), kind: _bound)}'
          '${_r('{{/a}}')}',
        ),
        '${_p('{{#a}}')}${_holder('{{.}}', _p('x'), kind: _bound)}'
            '${_p('{{/a}}')}${_p('end')}',
      ]) {
        final _Filled f = _fill(body, <String, Object?>{
          'a': <Object?>['one', 'two'],
        });
        expect(f.text.replaceAll(RegExp(r'\||end'), ''), '[one][two]');
        expect(f.xml, isNot(contains('dataBinding')));
        expect(
          f.warnings.map(((DocxWarningCode, String?) w) => w.$1).toSet(),
          <DocxWarningCode>{DocxWarningCode.contentControlBindingRemoved},
        );
      }
    });

    test('copies a bound control that is not filled with its binding', () {
      final _Filled f = _fill(
        '${_p('{{#a}}')}${_holder('{{yok}}', _p('x'), kind: _bound)}'
        '${_p('{{/a}}')}${_p('end')}',
        <String, Object?>{
          'a': <Object?>['one', 'two'],
        },
      );
      expect(f.text, '[x]|[x]|end');
      expect(RegExp('dataBinding').allMatches(f.xml), hasLength(2));
    });
  });

  test('a control around a filled one loses its prompt and binding', () {
    for (final String body in <String>[
      templateParagraph(
        _sdt(_holder('{{a}}', _r('x')), pr: '<w:showingPlcHdr/>$_bound'),
      ),
      '${_sdt(_holder('{{a}}', _p('x')), pr: '<w:showingPlcHdr/>$_bound')}'
          '${_p('end')}',
      '${_sdt(_line('{{a}}'), pr: '<w:showingPlcHdr/>$_bound')}${_p('end')}',
    ]) {
      final _Filled f = _fill(body, <String, Object?>{'a': 'X'});
      expect(f.text, startsWith('[[X]]'));
      expect(f.xml, isNot(contains('showingPlcHdr')));
      expect(f.xml, isNot(contains('dataBinding')));
    }
  });

  test('tags lists a control placeholder once', () {
    expect(
      _tags(
        '${_line('{{a:0.00}}')}'
        '${_holder('{{b}}', '${_p('x')}${_p('{{c}}')}', kind: '')}'
        '${_tbl(<List<String>>[
          <String>[_holder('{{d}}', templateParagraph(_picture()), kind: '<w:picture/>')],
        ])}'
        '${_sdt(_holder('{{.}}', _p('x')))}${_p('end')}',
      ),
      <(DocxTemplateTagKind, String, String?, DocxWarningCode?)>[
        (DocxTemplateTagKind.value, '{{a:0.00}}', 'body/p[0]', null),
        (DocxTemplateTagKind.value, '{{b}}', 'body/sdt[0]', null),
        (DocxTemplateTagKind.value, '{{c}}', 'body/sdt[0]/p[1]', null),
        (
          DocxTemplateTagKind.picture,
          '{{d}}',
          'body/tbl[0]/tr[0]/tc[0]/sdt[0]',
          null,
        ),
        (DocxTemplateTagKind.current, '{{.}}', 'body/sdt[1]/sdt[0]', null),
      ],
    );
    final DocxTemplateTag tag = DocxTemplate(
      _doc(_line('{{a:0.00}}')),
    ).tags.single;
    expect((tag.name, tag.format), ('a', '0.00'));
  });

  test('a control in a footer is listed and filled', () {
    final DocxTemplate template = DocxTemplate(
      _doc(_p('x'), footer: _line('{{a}}')),
    );
    expect(template.tags.single.location, endsWith('.xml/p[0]'));
    final DocxResult r = template.fill(<String, Object?>{'a': 'X'});
    expect(r.warnings, isEmpty);
    expect(DocxTemplate(r.bytes).tags, isEmpty);
  });

  group('maxTags', () {
    DocxTemplateOptions max(int n) => DocxTemplateOptions(maxTags: n);

    test('counts a control as one tag', () {
      final String body =
          '${_holder('{{a}}', _p('{{b}} {{b}} {{b}}'), kind: '')}'
          '${_line('{{a}}')}${_p('end')}';
      const Map<String, Object?> data = <String, Object?>{'a': 'X', 'b': 'Y'};
      final _Filled f = _fill(body, data, options: max(2));
      expect(f.warnings, isEmpty);
      expect(f.text, '[X]|[X]|end');
      final _Filled less = _fill(body, data, options: max(1));
      expect(less.warnings, <(DocxWarningCode, String?)>[(limit, '{{a}}')]);
      expect(less.text, '[X]|[old]|end');
    });

    test('counts each copy of a control', () {
      final String body =
          '${_p('{{#a}}')}${_line('{{.}}')}${_p('{{/a}}')}${_p('end')}';
      const Map<String, Object?> data = <String, Object?>{
        'a': <Object?>[1, 2, 3],
      };
      expect(_fill(body, data, options: max(3)).text, '[1]|[2]|[3]|end');
      final _Filled less = _fill(body, data, options: max(2));
      expect(less.warnings.first, (limit, '{{#a}}'));
      expect(less.text, startsWith('{{#a}}|'));
    });

    test('that stops a control says so for a section in it', () {
      final _Filled f = _fill(
        '${_p('{{b}}')}${_holder('{{a}}', _p('{{#b}}x{{/b}}'), kind: '')}'
        '${_p('end')}',
        <String, Object?>{'a': 'X', 'b': 'Y'},
        options: max(1),
      );
      expect(f.warnings, <(DocxWarningCode, String?)>[
        (limit, '{{a}}'),
        (limit, '{{#b}}'),
      ]);
      expect(f.text, 'Y|[{{#b}}x{{/b}}]|end');
    });
  });

  final String everyKind =
      '${_line('{{a}}')}${_line('{{a}}', kind: '<w:showingPlcHdr/>$_bound<w:text/>')}'
      '${_line('{{a}}', kind: _combo)}${_line('{{l}}', kind: _drop)}'
      '${_line('{{d}}', kind: _date)}${_line('{{c}}', kind: _checked)}'
      '${templateParagraph(_holder('{{p}}', _picture(), kind: '<w:picture/>'))}'
      '${_holder('{{a}}', '${_p('{{a}}')}${_tbl(<List<String>>[
        <String>[_p('x')],
      ])}${_p('')}', kind: _bound)}'
      '${_p('{{#s}}')}${_line('{{.}}')}${_p('{{/s}}')}${_p('end')}';

  test('fill({}) gives the template back', () {
    final Uint8List bytes = _doc(everyKind);
    final DocxResult r = DocxTemplate(bytes).fill(<String, Object?>{});
    expect(comparePackages(bytes, r.bytes), isEmpty);
  });

  test('undoing a fill gives the template back', () {
    final DocxDocument doc = DocxDocument.open(_doc(everyKind));
    final Uint8List before = doc.save().bytes;
    final ChangeSet changes = fillTemplateWithChanges(doc, <String, Object?>{
      'a': 'X',
      'l': 'p',
      'd': DateTime(2026),
      'c': false,
      'p': image,
      's': <Object?>[1, 2],
    }, const FillSettings()).changes;
    expect(DocxTemplate.tagsOf(doc), isEmpty);
    expect(comparePackages(before, doc.save().bytes), isNotEmpty);
    changeLogOf(doc).revertSet(changes);
    expect(comparePackages(before, doc.save().bytes), isEmpty);
  });
}
