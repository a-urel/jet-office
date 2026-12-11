// Tests picture placeholders and picture values (decision 0026): an inline
// picture whose alternative text (`wp:docPr/@descr`, else `@name`) is exactly
// one value tag is listed as a picture in reading order and filled with its
// value's image in the picture's box; an alt text with `{{` that is not such
// a tag is malformed; a placeholder in opaque content (a text box, a content
// control, a tracked insertion) is reported, not filled. A text tag whose
// value is a picture becomes an inline picture in the tag's start run.
// Documents are built in memory, so the tests run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/template/fill.dart';
import 'package:jet_office/src/docx/template/pictures.dart';
import 'package:jet_office/src/opc/change_log.dart' show ChangeSet;
import 'package:jet_office/src/opc/ooxml.dart' show Ns, RelType;
import 'package:test/test.dart';

import '../../../tool/src/anchored_images.dart';
import '../../../tool/src/docx_ids.dart';
import '../../../tool/src/part_compare.dart';
import '../../fixtures/m4_fixtures.dart' show png4x2;
import '../../support/read_xlsx.dart';
import '../../xlsx/read/support/zip_builder.dart' show buildZip;
import '../support/docx_builder.dart' show packageRelsNs;
import '../support/drawings_document.dart' show pngOfSize;
import '../support/t3_documents.dart';
import '../support/template_documents.dart';

/// A run of [text].
String _run(String text) => templateRun(text);

/// A placeholder run of [descr] and [name] (`Picture 2` by default).
String _placeholder({String? descr, String? name}) => placeholderRun(
  id: 2,
  cx: 1440000,
  cy: 720000,
  rId: 'rId14',
  descr: descr,
  name: name,
);

/// A template whose body is one paragraph of [inner] runs.
Uint8List _body(String inner) =>
    templateDocx(body: '<w:p>$inner</w:p>', picture: true);

/// The tags listed for [bytes].
List<DocxTemplateTag> _tags(Uint8List bytes) => DocxTemplate(bytes).tags;

/// The one tag listed for [bytes].
DocxTemplateTag _only(Uint8List bytes) => _tags(bytes).single;

/// The warnings of filling [bytes] with an image for `logo`, `a` and `b`.
List<DocxWarning> _fillWarnings(Uint8List bytes) {
  final OfficeImage image = OfficeImage(png4x2);
  return DocxTemplate(
    bytes,
  ).fill(<String, Object?>{'logo': image, 'a': image, 'b': image}).warnings;
}

void main() {
  group('placeholderAltText', () {
    test('descr that is a value tag makes a placeholder', () {
      final PlaceholderAltText? alt = placeholderAltText(
        descr: '{{logo}}',
        name: 'Picture 2',
      );
      expect(alt, isNotNull);
      expect(alt!.text, '{{logo}}');
      expect(alt.tag!.path, <String>['logo']);
      final DocxTemplateTag tag = _only(_body(_placeholder(descr: '{{logo}}')));
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.name, 'logo');
      expect(tag.problem, isNull);
    });

    test('name makes one when descr holds no {{', () {
      expect(
        placeholderAltText(descr: 'A logo', name: '{{logo}}')!.tag!.path,
        <String>['logo'],
      );
      expect(placeholderAltText(descr: null, name: '{{a.b}}')!.text, '{{a.b}}');
      final DocxTemplateTag tag = _only(
        _body(_placeholder(descr: 'A logo', name: '{{logo}}')),
      );
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.name, 'logo');
      expect(tag.text, '{{logo}}');
    });

    test('descr wins over name', () {
      final DocxTemplateTag tag = _only(
        _body(_placeholder(descr: '{{logo}}', name: '{{imza}}')),
      );
      expect(tag.name, 'logo');
      expect(tag.text, '{{logo}}');
    });

    test('a malformed descr blocks the name', () {
      final PlaceholderAltText alt = placeholderAltText(
        descr: '{{a:0}}',
        name: '{{logo}}',
      )!;
      expect(alt.tag, isNull);
      expect(alt.text, '{{a:0}}');
      final Uint8List bytes = _body(
        _placeholder(descr: '{{a:0}}', name: '{{logo}}'),
      );
      final DocxTemplateTag tag = _only(bytes);
      expect(tag.kind, DocxTemplateTagKind.malformed);
      expect(tag.name, isNull);
      expect(tag.text, '{{a:0}}');
      expect(tag.problem, DocxWarningCode.templateTagMalformed);
      expect(
        _fillWarnings(bytes).map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagMalformed, '{{a:0}}'),
        ],
      );
    });

    test('{{.}} makes one', () {
      expect(placeholderAltText(descr: '{{.}}', name: '')!.tag!.path, isEmpty);
      final DocxTemplateTag tag = _only(_body(_placeholder(descr: '{{.}}')));
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.name, isNull);
      expect(tag.text, '{{.}}');
      expect(tag.problem, isNull);
    });

    test('spaces and line breaks around the tag are trimmed', () {
      final PlaceholderAltText alt = placeholderAltText(
        descr: '\n  {{ logo }}\t\r\n ',
        name: '',
      )!;
      expect(alt.text, '{{ logo }}');
      expect(alt.tag!.path, <String>['logo']);
      // In the file, as character references the attribute keeps.
      final DocxTemplateTag tag = _only(
        _body(_placeholder(descr: '&#10;&#xA0; {{logo}}&#9;&#13;&#10; ')),
      );
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.text, '{{logo}}');
    });

    test('U+FFFC is taken out before the scan, as from the listed text', () {
      // The scan's stand-in for content without text never reaches a tag:
      // the text listed is the text scanned.
      final PlaceholderAltText alt = placeholderAltText(
        descr: '{{logo}}\uFFFC',
        name: '',
      )!;
      expect(alt.text, '{{logo}}');
      expect(alt.tag!.path, <String>['logo']);
      final PlaceholderAltText split = placeholderAltText(
        descr: '{{lo\uFFFCgo}}',
        name: '',
      )!;
      expect(split.text, '{{logo}}');
      expect(split.tag!.path, <String>['logo']);
    });

    test('title is not read', () {
      expect(placeholderAltText(descr: null, name: 'Picture 2'), isNull);
      final String run = _placeholder().replaceFirst(
        '<wp:docPr id="2" name="Picture 2"',
        '<wp:docPr id="2" name="Picture 2" title="{{logo}}"',
      );
      expect(run, contains('title="{{logo}}"'));
      expect(_tags(_body(run)), isEmpty);
    });

    test('an alt text without {{ is no placeholder', () {
      expect(placeholderAltText(descr: 'A logo }}', name: 'logo'), isNull);
      expect(_tags(_body(_placeholder(descr: 'A logo'))), isEmpty);
    });
  });

  group('a malformed alt text', () {
    for (final (String what, String descr) in <(String, String)>[
      ('a format', '{{logo:0.00}}'),
      ('text around', 'Logo {{logo}}'),
      ('a section tag', '{{#logo}}'),
      ('two tags', '{{a}}{{b}}'),
    ]) {
      test('$what is malformed and warns templateTagMalformed', () {
        expect(placeholderAltText(descr: descr, name: '')!.tag, isNull);
        final Uint8List bytes = _body(_placeholder(descr: descr));
        final DocxTemplateTag tag = _only(bytes);
        expect(tag.kind, DocxTemplateTagKind.malformed);
        expect(tag.text, descr);
        expect(tag.problem, DocxWarningCode.templateTagMalformed);
        expect(
          _fillWarnings(bytes).map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateTagMalformed, descr),
          ],
        );
      });
    }
  });

  group('the listing', () {
    test('shows a placeholder as picture, in reading order', () {
      final List<DocxTemplateTag> tags = _tags(
        _body(
          '${_run('{{a}} ')}${_placeholder(descr: '{{logo}}')}'
          '${_run(' {{b}}')}',
        ),
      );
      expect(tags.map((DocxTemplateTag t) => t.text), <String>[
        '{{a}}',
        '{{logo}}',
        '{{b}}',
      ]);
      final DocxTemplateTag picture = tags[1];
      expect(picture.kind, DocxTemplateTagKind.picture);
      expect(picture.name, 'logo');
      expect(picture.format, isNull);
      expect(picture.part, '/word/document.xml');
      expect(picture.location, 'body/p[0]');
      expect(picture.problem, isNull);
      expect(picture.depth, 0);
      expect(tags[0].kind, DocxTemplateTagKind.value);
      expect(tags[2].kind, DocxTemplateTagKind.value);
    });

    test('lists a header placeholder with the header part', () {
      final List<DocxTemplateTag> tags = _tags(
        templateDocx(
          body: '<w:p>${_run('{{a}}')}</w:p>',
          header: '<w:p>${_placeholder(descr: '{{logo}}')}</w:p>',
        ),
      );
      expect(tags, hasLength(2));
      final DocxTemplateTag picture = tags[1];
      expect(picture.kind, DocxTemplateTagKind.picture);
      expect(picture.part, '/word/header1.xml');
      expect(picture.location, 'header1.xml/p[0]');
    });

    test('lists placeholders in cells and nested cells', () {
      String cell(String inner) =>
          '<w:tc><w:tcPr><w:tcW w:w="4000" w:type="dxa"/></w:tcPr>$inner'
          '</w:tc>';
      String table(String cellInner) =>
          '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr>'
          '<w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid><w:tr>'
          '${cell(cellInner)}</w:tr></w:tbl>';
      final String nested = table('<w:p>${_placeholder(descr: '{{b}}')}</w:p>');
      final List<DocxTemplateTag> tags = _tags(
        templateDocx(
          body:
              '${table('<w:p>${_placeholder(descr: '{{a}}')}</w:p>$nested'
              '<w:p/>')}<w:p/>',
          picture: true,
        ),
      );
      expect(
        tags.map((DocxTemplateTag t) => (t.kind, t.name, t.location)),
        <(DocxTemplateTagKind, String?, String?)>[
          (DocxTemplateTagKind.picture, 'a', 'body/tbl[0]/tr[0]/tc[0]/p[0]'),
          (
            DocxTemplateTagKind.picture,
            'b',
            'body/tbl[0]/tr[0]/tc[0]/tbl[0]/tr[0]/tc[0]/p[0]',
          ),
        ],
      );
    });

    test('counts the sections around a placeholder', () {
      final List<DocxTemplateTag> tags = _tags(
        _body(
          '${_run('{{#items}}')}${_placeholder(descr: '{{.}}')}'
          '${_run('{{/items}}')}',
        ),
      );
      expect(tags.map((DocxTemplateTag t) => (t.kind, t.depth)), <Object>[
        (DocxTemplateTagKind.section, 0),
        (DocxTemplateTagKind.picture, 1),
        (DocxTemplateTagKind.sectionEnd, 0),
      ]);
    });
  });

  group('a placeholder the fill cannot reach', () {
    for (final (String what, String inner, DocxWarningCode code)
        in <(String, String, DocxWarningCode)>[
          (
            'a text box',
            '<w:r>${textBoxAround('<w:p>${_placeholder(descr: '{{logo}}')}'
            '</w:p>')}</w:r>',
            DocxWarningCode.templateTagNotTyped,
          ),
          (
            'a content control',
            '<w:sdt><w:sdtPr><w:alias w:val="Logo"/></w:sdtPr><w:sdtContent>'
                '${_placeholder(descr: '{{logo}}')}</w:sdtContent></w:sdt>',
            DocxWarningCode.templateTagInContentControl,
          ),
          (
            'a tracked insertion',
            '<w:ins w:id="1" w:author="Ada" w:date="2026-01-01T00:00:00Z">'
                '${_placeholder(descr: '{{logo}}')}</w:ins>',
            DocxWarningCode.templateTagInRevision,
          ),
        ]) {
      test('in $what is reported, not filled', () {
        final Uint8List bytes = _body(inner);
        final DocxTemplateTag tag = _only(bytes);
        expect(tag.kind, DocxTemplateTagKind.picture);
        expect(tag.name, 'logo');
        expect(tag.text, '{{logo}}');
        expect(tag.problem, code);
        expect(tag.location, 'body/p[0]');
        final DocxResult filled = DocxTemplate(
          bytes,
        ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
        expect(
          filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[(code, '{{logo}}')],
        );
      });
    }

    test('in a field result is malformed', () {
      final Uint8List bytes = _body(
        tagInFieldResult('x').replaceFirst(
          '<w:r w:rsidR="00A1B2C3"><w:t xml:space="preserve">x</w:t></w:r>',
          _placeholder(descr: '{{logo}}'),
        ),
      );
      final DocxTemplateTag tag = _only(bytes);
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.problem, DocxWarningCode.templateTagMalformed);
      expect(
        _fillWarnings(bytes).map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagMalformed, '{{logo}}'),
        ],
      );
    });
  });

  group('anchored', () {
    test('an anchored placeholder shows the image at its top-left', () {
      final Uint8List template = _body(
        _floating(descr: '{{logo}}', posH: 914400, posV: 457200),
      );
      // Found as an anchored picture, not by the scan of opaque content.
      final DocxParagraph p =
          DocxDocument.open(template).body.blocks.first as DocxParagraph;
      final DocxRunContent content = (p.inlines.first as DocxRun).content
          .firstWhere((DocxRunContent c) => c is DocxOpaqueRunContent);
      expect(
        anchoredPictureOf(content as DocxOpaqueRunContent, 256)?.description,
        '{{logo}}',
      );
      final DocxTemplateTag tag = _only(template);
      expect(tag.kind, DocxTemplateTagKind.picture);
      expect(tag.name, 'logo');
      expect(tag.problem, isNull);
      final Uint8List png = pngOfSize(100, 100);
      final DocxResult filled = DocxTemplate(
        template,
      ).fill(<String, Object?>{'logo': OfficeImage(png)});
      expect(filled.warnings, isEmpty);
      final String before = _anchors(template).single;
      final String after = _anchors(filled.bytes).single;
      // The position stays as written: the picture shrinks toward its
      // top-left corner.
      final String position = RegExp(
        r'<wp:simplePos[\s\S]*</wp:positionV>',
      ).firstMatch(before)!.group(0)!;
      expect(position, contains('914400'));
      expect(after, contains(position));
      expect(after, contains('<wp:extent cx="540000" cy="540000"/>'));
      expect(after, contains('<a:ext cx="540000" cy="540000"/>'));
      expect(after, contains('<wp:wrapNone/>'));
      expect(after, isNot(contains('descr=')));
      expect(_anchoredImages(filled.bytes).single, png);
      expect(DocxTemplate(filled.bytes).tags, isEmpty);
      expect(duplicateIds(filled.bytes), isEmpty);
    });

    test('wrap polygon and relative size kept', () {
      const String polygon =
          '<wp:wrapTight wrapText="bothSides"><wp:wrapPolygon edited="0">'
          '<wp:start x="0" y="0"/><wp:lineTo x="0" y="21600"/>'
          '<wp:lineTo x="21600" y="21600"/><wp:lineTo x="21600" y="0"/>'
          '<wp:lineTo x="0" y="0"/></wp:wrapPolygon></wp:wrapTight>';
      final DocxResult tight = DocxTemplate(
        _body(_floating(descr: '{{logo}}', wrap: polygon)),
      ).fill(<String, Object?>{'logo': OfficeImage(pngOfSize(100, 100))});
      expect(tight.warnings, isEmpty);
      final String wrapped = _anchors(tight.bytes).single;
      expect(wrapped, contains(polygon));
      expect(wrapped, contains('<wp:extent cx="540000" cy="540000"/>'));
      // Sized relative to the page: the box stays, as with stretch.
      final Uint8List png = pngOfSize(100, 100);
      final DocxResult relative = DocxTemplate(
        _body(_floating(descr: '{{logo}}', sizeRel: true)),
      ).fill(<String, Object?>{'logo': OfficeImage(png)});
      expect(relative.warnings, isEmpty);
      final String sized = _anchors(relative.bytes).single;
      expect(sized, contains('<wp:extent cx="1440000" cy="540000"/>'));
      expect(sized, contains('<a:ext cx="1440000" cy="540000"/>'));
      expect(sized, contains('<wp14:pctWidth>20000</wp14:pctWidth>'));
      expect(_anchoredImages(relative.bytes).single, png);
    });

    test('stretch fills the box of a plain anchor exactly', () {
      final Uint8List png = pngOfSize(100, 100);
      final DocxResult filled =
          DocxTemplate(
            _body(_floating(descr: '{{logo}}')),
          ).fill(<String, Object?>{
            'logo': DocxTemplatePicture(
              OfficeImage(png),
              fit: DocxTemplatePictureFit.stretch,
            ),
          });
      expect(filled.warnings, isEmpty);
      final String after = _anchors(filled.bytes).single;
      expect(after, contains('<wp:extent cx="1440000" cy="540000"/>'));
      expect(after, contains('<a:ext cx="1440000" cy="540000"/>'));
      expect(_anchoredImages(filled.bytes).single, png);
    });

    test('keepRatio keeps the side that would overflow, either one', () {
      // The box is 1440000 by 540000 EMU, 8:3. A tall image keeps the
      // height and narrows; an image wider than 8:3 keeps the width and
      // flattens.
      for (final (Uint8List png, String extent) in <(Uint8List, String)>[
        (pngOfSize(100, 300), 'cx="180000" cy="540000"'),
        (pngOfSize(400, 100), 'cx="1440000" cy="360000"'),
      ]) {
        final DocxResult filled = DocxTemplate(
          _body(_floating(descr: '{{logo}}')),
        ).fill(<String, Object?>{'logo': OfficeImage(png)});
        expect(filled.warnings, isEmpty, reason: extent);
        final String after = _anchors(filled.bytes).single;
        expect(after, contains('<wp:extent $extent/>'), reason: extent);
        expect(after, contains('<a:ext $extent/>'), reason: extent);
        expect(_anchoredImages(filled.bytes).single, png, reason: extent);
      }
    });

    test("an anchor whose extent does not read takes the image's size", () {
      final Uint8List template = _body(
        _floating(descr: '{{logo}}').replaceFirst(
          '<wp:extent cx="1440000" cy="540000"/>',
          '<wp:extent cx="abc" cy="540000"/>',
        ),
      );
      expect(_only(template).problem, isNull);
      // 100 by 40 pixels at 96 dpi: 75 by 30 points.
      final Uint8List png = pngOfSize(100, 40);
      final DocxResult filled = DocxTemplate(
        template,
      ).fill(<String, Object?>{'logo': OfficeImage(png)});
      expect(filled.warnings, isEmpty);
      final String after = _anchors(filled.bytes).single;
      expect(after, contains('<wp:extent cx="952500" cy="381000"/>'));
      expect(after, contains('<a:ext cx="952500" cy="381000"/>'));
      expect(_anchoredImages(filled.bytes).single, png);
    });

    test('an anchor with two graphics or a chart, inline or anchored, is not '
        'filled and warns', () {
      final String twoGraphics = _floating(descr: '{{logo}}').replaceFirst(
        '</a:graphic>',
        '</a:graphic><a:graphic><a:graphicData uri="$_picUri"/></a:graphic>',
      );
      String chartOf(String run) => run.replaceFirst(
        RegExp(r'<a:graphicData uri="[^"]*">[\s\S]*</a:graphicData>'),
        '<a:graphicData uri="$_chartUri"><c:chart xmlns:c="$_chartUri" '
        'r:id="rIdC"/></a:graphicData>',
      );
      for (final (String what, String run) in <(String, String)>[
        ('two graphics', twoGraphics),
        ('an anchored chart', chartOf(_floating(descr: '{{logo}}'))),
        ('an inline chart', chartOf(_boxed(descr: '{{logo}}'))),
      ]) {
        final Uint8List template = _withChartPart(_body(run));
        if (what != 'two graphics') {
          // A chart is a chart drawing, not opaque content (C3).
          final DocxParagraph p =
              DocxDocument.open(template).body.blocks.first as DocxParagraph;
          expect(
            p.inlines.whereType<DocxRun>().single.content.single,
            isA<DocxChartDrawing>(),
            reason: what,
          );
        }
        final DocxTemplateTag tag = _only(template);
        expect(tag.kind, DocxTemplateTagKind.picture, reason: what);
        expect(tag.problem, DocxWarningCode.templateTagNotTyped, reason: what);
        final DocxResult filled = DocxTemplate(
          template,
        ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
        expect(
          filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateTagNotTyped, '{{logo}}'),
          ],
          reason: what,
        );
        expect(comparePackages(template, filled.bytes), isEmpty, reason: what);
      }
    });

    test('an anchor inside mc:AlternateContent is reported, not filled', () {
      final String run = _floating(descr: '{{logo}}');
      final String drawing = RegExp(
        r'<w:drawing[\s\S]*</w:drawing>',
      ).firstMatch(run)!.group(0)!;
      final Uint8List template = _body(
        run.replaceFirst(
          drawing,
          '<mc:AlternateContent xmlns:mc="${Ns.mc}">'
          '<mc:Choice Requires="wp14">$drawing</mc:Choice>'
          '<mc:Fallback/></mc:AlternateContent>',
        ),
      );
      expect(_only(template).problem, DocxWarningCode.templateTagNotTyped);
      final DocxResult filled = DocxTemplate(
        template,
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      expect(
        filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagNotTyped, '{{logo}}'),
        ],
      );
      expect(comparePackages(template, filled.bytes), isEmpty);
    });

    test('a malformed alt text warns templateTagMalformed', () {
      final Uint8List template = _body(_floating(descr: 'Logo {{logo}}'));
      expect(_only(template).problem, DocxWarningCode.templateTagMalformed);
      expect(
        _fillWarnings(template).map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateTagMalformed, 'Logo {{logo}}'),
        ],
      );
    });

    test('a bad value or a missing name keeps it, as inline', () {
      for (final (Map<String, Object?> data, DocxWarningCode code)
          in <(Map<String, Object?>, DocxWarningCode)>[
            (
              <String, Object?>{'logo': 'text'},
              DocxWarningCode.templateValueNotPicture,
            ),
            (
              <String, Object?>{'logo': OfficeImage(Uint8List(3))},
              DocxWarningCode.templateValueNotPicture,
            ),
            (<String, Object?>{}, DocxWarningCode.templateValueMissing),
          ]) {
        final Uint8List template = _body(_floating(descr: '{{logo}}'));
        final DocxResult filled = DocxTemplate(template).fill(data);
        expect(
          filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[(code, '{{logo}}')],
        );
        expect(comparePackages(template, filled.bytes), isEmpty);
      }
    });

    test('a name that held the tag becomes Picture <id>, in a header', () {
      final Uint8List template = templateDocx(
        body: '<w:p>${_run('Gövde')}</w:p>',
        header: '<w:p>${_floating(name: '{{logo}}', id: 7)}</w:p>',
        picture: true,
      );
      final Uint8List withRels = _withHeaderImage(template);
      final Uint8List png = pngOfSize(30, 10);
      final DocxResult filled = DocxTemplate(
        withRels,
      ).fill(<String, Object?>{'logo': OfficeImage(png)});
      expect(filled.warnings, isEmpty);
      final String header = _anchors(filled.bytes, part: 'header1.xml').single;
      expect(header, contains('<wp:docPr id="7" name="Picture 7"/>'));
      expect(header, contains('<pic:cNvPr id="7" name="Picture 7"/>'));
      expect(_anchoredImages(filled.bytes, part: 'header1.xml').single, png);
    });

    for (final String name in <String>['{{logo}}', '{{imza}}']) {
      test('a name holding $name beside descr {{logo}} is renamed', () {
        final DocxResult filled = DocxTemplate(
          _body(_floating(descr: '{{logo}}', name: name, id: 7)),
        ).fill(<String, Object?>{'logo': OfficeImage(pngOfSize(30, 10))});
        expect(filled.warnings, isEmpty);
        final String anchor = _anchors(filled.bytes).single;
        expect(anchor, contains('name="Picture 7"'));
        expect(anchor, isNot(contains('{{')));
        expect(DocxTemplate(filled.bytes).tags, isEmpty);
      });
    }

    test('undo restores it; save, save gives the same bytes', () {
      final Uint8List template = _body(
        '${_run('{{a}} ')}${_floating(descr: '{{logo}}')}',
      );
      final DocxDocument doc = DocxDocument.open(template);
      final ({List<DocxWarning> warnings, ChangeSet changes}) fill =
          fillTemplateWithChanges(doc, <String, Object?>{
            'a': 'x',
            'logo': OfficeImage(pngOfSize(30, 10)),
          }, const FillSettings());
      expect(fill.warnings, isEmpty);
      final Uint8List once = doc.save().bytes;
      expect(doc.save().bytes, once);
      expect(_anchoredImages(once).single, pngOfSize(30, 10));
      // The held document lists the filled picture as no placeholder.
      expect(DocxTemplate.tagsOf(doc), isEmpty);
      changeLogOf(doc).undo(fill.changes);
      expect(comparePackages(template, doc.save().bytes), isEmpty);
    });

    test("a copy's anchored placeholder gets a fresh id", () {
      final Uint8List template = _body(
        '${_run('{{#resimler}}')}${_floating(descr: '{{.}}')}'
        '${_run('{{/resimler}}')}',
      );
      final List<Uint8List> pngs = <Uint8List>[
        pngOfSize(10, 10, rgb: 0xFF0000),
        pngOfSize(20, 10, rgb: 0x00FF00),
        pngOfSize(10, 20, rgb: 0x0000FF),
      ];
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'resimler': <Object?>[for (final Uint8List p in pngs) OfficeImage(p)],
      });
      expect(filled.warnings, isEmpty);
      expect(_anchoredImages(filled.bytes), pngs);
      final List<String> ids = <String>[
        for (final RegExpMatch m in RegExp(
          r'<wp:docPr id="(\d+)"',
        ).allMatches(_main(filled.bytes)))
          m.group(1)!,
      ];
      expect(ids, hasLength(3));
      expect(ids.toSet(), hasLength(3));
      expect(duplicateIds(filled.bytes), isEmpty);
      // fill({}) gives the template back.
      expect(
        comparePackages(
          template,
          DocxTemplate(template).fill(<String, Object?>{}).bytes,
        ),
        isEmpty,
      );
    });
  });

  group('placeholder fill', () {
    test('a placeholder shows the image, its ratio kept in the box', () {
      final Uint8List png = pngOfSize(100, 100);
      final DocxResult filled = DocxTemplate(
        _body(_boxed(descr: '{{logo}}')),
      ).fill(<String, Object?>{'logo': OfficeImage(png)});
      expect(filled.warnings, isEmpty);
      final DocxPicture picture = _pictures(filled.bytes).single;
      expect(picture.widthPt, closeTo(1.5 * _cmPt, 1e-9));
      expect(picture.heightPt, closeTo(1.5 * _cmPt, 1e-9));
      expect(picture.image!.bytes, png);
      expect(_main(filled.bytes), contains('<a:ext cx="540000" cy="540000"/>'));
    });

    test('stretch fills the box exactly', () {
      final Uint8List png = pngOfSize(100, 100);
      final DocxResult filled = DocxTemplate(_body(_boxed(descr: '{{logo}}')))
          .fill(<String, Object?>{
            'logo': DocxTemplatePicture(
              OfficeImage(png),
              fit: DocxTemplatePictureFit.stretch,
            ),
          });
      final DocxPicture picture = _pictures(filled.bytes).single;
      expect(picture.image!.bytes, png);
      expect(picture.widthPt, closeTo(4 * _cmPt, 1e-9));
      expect(picture.heightPt, closeTo(1.5 * _cmPt, 1e-9));
    });

    test('a box with a zero side takes the image\'s own size', () {
      final DocxResult filled = DocxTemplate(
        _body(_boxed(descr: '{{logo}}', cx: 0)),
      ).fill(<String, Object?>{'logo': OfficeImage(pngOfSize(100, 40))});
      final DocxPicture picture = _pictures(filled.bytes).single;
      expect(picture.widthPt, 75);
      expect(picture.heightPt, 30);
    });

    test('the alt text becomes the description, or goes', () {
      final DocxTemplate template = DocxTemplate(
        _body(_boxed(descr: '{{logo}}')),
      );
      final OfficeImage image = OfficeImage(pngOfSize(100, 100));
      final DocxResult described = template.fill(<String, Object?>{
        'logo': DocxTemplatePicture(image, description: 'Firma logosu'),
      });
      expect(_pictures(described.bytes).single.description, 'Firma logosu');
      expect(_main(described.bytes), isNot(contains('{{logo}}')));
      final DocxResult bare = template.fill(<String, Object?>{'logo': image});
      expect(_pictures(bare.bytes).single.description, isNull);
      expect(_main(bare.bytes), isNot(contains('descr=')));
      // A name that did not hold the tag stays.
      expect(_pictures(bare.bytes).single.name, 'Picture 2');
      final DocxResult scrubbed = template.fill(<String, Object?>{
        'logo': DocxTemplatePicture(image, description: 'a\u0001b'),
      });
      expect(_pictures(scrubbed.bytes).single.description, 'ab');
      expect(
        scrubbed.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.invalidCharactersRemoved, '{{logo}}'),
        ],
      );
    });

    test('a name that held the tag becomes Picture <id>', () {
      final DocxResult filled = DocxTemplate(
        _body(_boxed(descr: 'Firma logosu', name: '{{logo}}')),
      ).fill(<String, Object?>{'logo': OfficeImage(pngOfSize(100, 100))});
      expect(filled.warnings, isEmpty);
      final DocxPicture picture = _pictures(filled.bytes).single;
      expect(picture.name, 'Picture 2');
      expect(picture.description, isNull);
      final String main = _main(filled.bytes);
      expect(main, isNot(contains('{{logo}}')));
      expect(main, contains('<pic:cNvPr id="2" name="Picture 2"'));
    });

    for (final String name in <String>['{{logo}}', '{{imza}}']) {
      test('a name holding $name beside descr {{logo}} is renamed', () {
        final DocxResult filled = DocxTemplate(
          _body(_boxed(descr: '{{logo}}', name: name)),
        ).fill(<String, Object?>{'logo': OfficeImage(pngOfSize(100, 100))});
        expect(filled.warnings, isEmpty);
        final DocxPicture picture = _pictures(filled.bytes).single;
        expect(picture.name, 'Picture 2');
        expect(picture.description, isNull);
        expect(_main(filled.bytes), isNot(contains('{{')));
        expect(DocxTemplate(filled.bytes).tags, isEmpty);
      });
    }

    for (final (String what, Object? value) in <(String, Object?)>[
      ('a text value', 'logo.png'),
      ('a list', <Object?>[1, 2]),
      ('a map', <String, Object?>{'a': 1}),
      ('a number', 42),
      ('true', true),
      ('a date', DateTime.utc(2026, 11, 14)),
    ]) {
      test('$what warns templateValueNotPicture and keeps the picture', () {
        _expectKept(
          <String, Object?>{'logo': value},
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateValueNotPicture, '{{logo}}'),
          ],
        );
      });
    }

    for (final (String what, List<int> bytes) in <(String, List<int>)>[
      ('three bytes', <int>[1, 2, 3]),
      ('a GIF', <int>[...'GIF89a'.codeUnits, 1, 0, 1, 0, 0, 0, 0]),
      ('a PNG cut short', pngOfSize(4, 4).sublist(0, 20)),
    ]) {
      test('an image that is not PNG or JPEG warns templateValueNotPicture: '
          '$what', () {
        final OfficeImage image = OfficeImage(Uint8List.fromList(bytes));
        _expectKept(
          <String, Object?>{'logo': image},
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateValueNotPicture, '{{logo}}'),
          ],
        );
        _expectKept(
          <String, Object?>{
            'logo': DocxTemplatePicture(image, description: 'a\u0001b'),
          },
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateValueNotPicture, '{{logo}}'),
          ],
        );
      });
    }

    test('missing keeps the picture and warns; removeMissing keeps it too', () {
      const List<(DocxWarningCode, String?)> missing =
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateValueMissing, '{{logo}}'),
          ];
      _expectKept(const <String, Object?>{}, missing);
      _expectKept(
        const <String, Object?>{},
        missing,
        options: const DocxTemplateOptions(removeMissing: true),
      );
    });

    test('null keeps it silently', () {
      _expectKept(const <String, Object?>{
        'logo': null,
      }, const <(DocxWarningCode, String?)>[]);
    });

    test('placeholders in a header, a cell, a nested cell and a hyperlink '
        'are filled', () {
      final String nested = _table(
        '<w:p>${_boxed(descr: '{{c}}', id: 4)}</w:p>',
      );
      final Uint8List bytes = templateDocx(
        body:
            '${_table('<w:p>${_boxed(descr: '{{b}}', id: 3)}</w:p>$nested'
            '<w:p/>')}'
            '<w:p><w:hyperlink w:anchor="x">${_boxed(descr: '{{d}}', id: 5)}'
            '</w:hyperlink></w:p>',
        header: '<w:p>${_boxed(descr: '{{a}}')}</w:p>',
        picture: true,
      );
      final List<Uint8List> pngs = <Uint8List>[
        for (int i = 1; i <= 4; i++) pngOfSize(i * 10, 10),
      ];
      final DocxResult filled = DocxTemplate(bytes).fill(<String, Object?>{
        'a': OfficeImage(pngs[0]),
        'b': OfficeImage(pngs[1]),
        'c': OfficeImage(pngs[2]),
        'd': OfficeImage(pngs[3]),
      });
      expect(filled.warnings, isEmpty);
      final List<DocxPicture> pictures = _pictures(filled.bytes);
      expect(pictures, hasLength(4));
      // The header's first, then the body in reading order.
      for (int i = 0; i < 4; i++) {
        expect(pictures[i].image!.bytes, pngs[i], reason: 'picture $i');
      }
    });

    test("a repeated row fills each copy's placeholder from its item", () {
      String cell(String inner) =>
          '<w:tc><w:tcPr><w:tcW w:w="3000" w:type="dxa"/></w:tcPr>$inner'
          '</w:tc>';
      final String table =
          '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr>'
          '<w:tblGrid><w:gridCol w:w="3000"/><w:gridCol w:w="3000"/>'
          '<w:gridCol w:w="3000"/></w:tblGrid><w:tr>'
          '${cell('<w:p>${_run('{{#urunler}}{{ad}}')}</w:p>')}'
          '${cell('<w:p>${_boxed(descr: '{{resim}}')}</w:p>')}'
          '${cell('<w:p>${_run('{{/urunler}}')}</w:p>')}'
          '</w:tr></w:tbl>';
      final Uint8List template = templateDocx(
        body: '$table<w:p>${_run('son')}</w:p>',
        picture: true,
      );
      final List<Uint8List> pngs = <Uint8List>[
        pngOfSize(10, 10, rgb: 0xFF0000),
        pngOfSize(20, 10, rgb: 0x00FF00),
        pngOfSize(10, 20, rgb: 0x0000FF),
      ];
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'urunler': <Object?>[
          for (int i = 0; i < 3; i++)
            <String, Object?>{'ad': 'Ürün $i', 'resim': OfficeImage(pngs[i])},
        ],
      });
      expect(filled.warnings, isEmpty);
      final List<DocxPicture> pictures = _pictures(filled.bytes);
      expect(pictures, hasLength(3));
      for (int i = 0; i < 3; i++) {
        expect(pictures[i].image!.bytes, pngs[i], reason: 'copy $i');
      }
      final List<String> ids = <String>[
        for (final RegExpMatch m in RegExp(
          r'<wp:docPr id="(\d+)"',
        ).allMatches(_main(filled.bytes)))
          m.group(1)!,
      ];
      expect(ids, hasLength(3));
      expect(ids.toSet(), hasLength(3));
      expect(duplicateIds(filled.bytes), isEmpty);
    });

    test('a placeholder past maxTags stays with templateLimitExceeded', () {
      final Uint8List template = _body(
        '${_run('{{a}} ')}${_boxed(descr: '{{logo}}')}',
      );
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'a': 'x',
        'logo': OfficeImage(pngOfSize(9, 9)),
      }, options: const DocxTemplateOptions(maxTags: 1));
      expect(
        filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateLimitExceeded, '{{logo}}'),
        ],
      );
      expect(_pictures(filled.bytes).single.image!.bytes, png4x2);
    });

    test('one change set, undone whole', () {
      final Uint8List template = _body(
        '${_run('{{a}} ')}${_boxed(descr: '{{logo}}')}',
      );
      final DocxDocument doc = DocxDocument.open(template);
      final ({List<DocxWarning> warnings, ChangeSet changes}) fill =
          fillTemplateWithChanges(doc, <String, Object?>{
            'a': 'x',
            'logo': OfficeImage(pngOfSize(30, 10)),
          }, const FillSettings());
      expect(fill.warnings, isEmpty);
      expect(_pictures(doc.save().bytes).single.image!.bytes, isNot(png4x2));
      changeLogOf(doc).undo(fill.changes);
      expect(comparePackages(template, doc.save().bytes), isEmpty);
    });

    test('a built placeholder of a held document is filled in its box', () {
      final DocxDocument doc = DocxDocument();
      doc.body
          .addParagraph('Logo: ')
          .addPicture(
            OfficeImage(png4x2),
            widthPt: 100,
            heightPt: 50,
            description: '{{logo}}',
          );
      final Uint8List before = doc.save().bytes;
      final Uint8List png = pngOfSize(100, 100);
      final ({List<DocxWarning> warnings, ChangeSet changes}) fill =
          fillTemplateWithChanges(doc, <String, Object?>{
            'logo': OfficeImage(png),
          }, const FillSettings());
      expect(fill.warnings, isEmpty);
      final DocxPicture filled = _pictures(doc.save().bytes).single;
      expect(filled.image!.bytes, png);
      // The box is kept: the square image takes its height.
      expect(filled.widthPt, 50);
      expect(filled.heightPt, 50);
      expect(filled.description, isNull);
      changeLogOf(doc).undo(fill.changes);
      final DocxPicture undone = _pictures(doc.save().bytes).single;
      expect(undone.image!.bytes, png4x2);
      expect(undone.description, '{{logo}}');
      expect(comparePackages(before, doc.save().bytes), isEmpty);
    });

    test('a description empty after scrubbing is removed', () {
      final DocxResult filled = DocxTemplate(_body(_boxed(descr: '{{logo}}')))
          .fill(<String, Object?>{
            'logo': DocxTemplatePicture(
              OfficeImage(pngOfSize(10, 10)),
              description: '\u0001\u0002',
            ),
          });
      expect(_pictures(filled.bytes).single.description, isNull);
      expect(_main(filled.bytes), isNot(contains('descr=')));
      expect(
        filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.invalidCharactersRemoved, '{{logo}}'),
        ],
      );
    });

    test('a {{.}} placeholder in a block over a list of images shows each', () {
      final Uint8List template = templateDocx(
        body:
            '<w:p>${_run('{{#logolar}}')}</w:p>'
            '<w:p>${_boxed(descr: '{{.}}')}</w:p>'
            '<w:p>${_run('{{/logolar}}')}</w:p>'
            '<w:p>${_run('son')}</w:p>',
        picture: true,
      );
      final List<Uint8List> pngs = <Uint8List>[
        pngOfSize(10, 10, rgb: 0xFF0000),
        pngOfSize(20, 10, rgb: 0x00FF00),
      ];
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'logolar': <Object?>[for (final Uint8List p in pngs) OfficeImage(p)],
      });
      expect(filled.warnings, isEmpty);
      final List<DocxPicture> pictures = _pictures(filled.bytes);
      expect(pictures, hasLength(2));
      for (int i = 0; i < 2; i++) {
        expect(pictures[i].image!.bytes, pngs[i], reason: 'copy $i');
      }
      expect(_main(filled.bytes), isNot(contains('{{.}}')));
      expect(duplicateIds(filled.bytes), isEmpty);
    });

    test("the template's picture is unchanged after a fill", () {
      final Uint8List bytes = _body(_boxed(descr: '{{logo}}'));
      final DocxTemplate template = DocxTemplate(bytes);
      final Uint8List one = pngOfSize(10, 10, rgb: 0x112233);
      final Uint8List two = pngOfSize(10, 10, rgb: 0x445566);
      final DocxResult first = template.fill(<String, Object?>{
        'logo': OfficeImage(one),
      });
      final DocxResult second = template.fill(<String, Object?>{
        'logo': OfficeImage(two),
      });
      expect(_pictures(first.bytes).single.image!.bytes, one);
      expect(_pictures(second.bytes).single.image!.bytes, two);
      // The template's image stays in the filled file (its part is kept).
      expect(readXlsxBytes(second.bytes)['word/media/image1.png'], png4x2);
      expect(comparePackages(bytes, template.fill(const {}).bytes), isEmpty);
      expect(template.tags.single.kind, DocxTemplateTagKind.picture);
    });
  });

  _textTagGroup();
}

void _textTagGroup() {
  group('picture in a text tag', () {
    test('a tag becomes an inline picture in its start run after the text '
        'before', () {
      final Uint8List template = _body(
        '${templateRun('Logo: {{lo', rPr: '<w:b/>')}'
        '${_run('g')}${_run('o}} sonu')}',
      );
      final DocxResult filled = DocxTemplate(
        template,
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      expect(filled.warnings, isEmpty);
      final DocxParagraph p =
          DocxDocument.open(filled.bytes).body.blocks.first as DocxParagraph;
      final List<DocxRun> runs = p.inlines.cast<DocxRun>();
      expect(runs, hasLength(2));
      expect(runs[0].properties.bold, isTrue);
      expect(runs[0].content, hasLength(2));
      expect((runs[0].content[0] as DocxText).text, 'Logo: ');
      final DocxPicture picture = runs[0].content[1] as DocxPicture;
      expect(picture.image!.bytes, png4x2);
      expect(runs[1].text, ' sonu');
      expect(runs[1].properties.bold, isNot(isTrue));
      expect(p.text, 'Logo:  sonu');
      expect(_main(filled.bytes), isNot(contains('{{')));
      expect(duplicateIds(filled.bytes), isEmpty);
    });

    test('a tag inside one run keeps the text after it', () {
      final DocxResult filled = DocxTemplate(
        _body(_run('a {{logo}} b')),
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      final DocxRun run =
          (DocxDocument.open(filled.bytes).body.blocks.first as DocxParagraph)
                  .inlines
                  .single
              as DocxRun;
      expect(run.content, hasLength(3));
      expect((run.content[0] as DocxText).text, 'a ');
      expect(run.content[1], isA<DocxPicture>());
      expect((run.content[2] as DocxText).text, ' b');
    });

    test('size from widthPt and heightPt, else pixels at 96 dpi', () {
      final DocxTemplate template = DocxTemplate(_body(_run('{{logo}}')));
      final OfficeImage image = OfficeImage(png4x2);
      final DocxPicture wide = _pictures(
        template.fill(<String, Object?>{
          'logo': DocxTemplatePicture(image, widthPt: 30),
        }).bytes,
      ).single;
      expect(wide.widthPt, 30);
      expect(wide.heightPt, 15);
      final DocxPicture tall = _pictures(
        template.fill(<String, Object?>{
          'logo': DocxTemplatePicture(image, heightPt: 10),
        }).bytes,
      ).single;
      expect(tall.widthPt, 20);
      expect(tall.heightPt, 10);
      final DocxPicture both = _pictures(
        template.fill(<String, Object?>{
          'logo': DocxTemplatePicture(image, widthPt: 7, heightPt: 9),
        }).bytes,
      ).single;
      expect(both.widthPt, 7);
      expect(both.heightPt, 9);
      final DocxPicture own = _pictures(
        template.fill(<String, Object?>{'logo': image}).bytes,
      ).single;
      expect(own.widthPt, 3);
      expect(own.heightPt, 1.5);
      expect(own.name, startsWith('Picture '));
    });

    test('the description goes on the picture, scrubbed of forbidden '
        'characters with invalidCharactersRemoved', () {
      final DocxTemplate template = DocxTemplate(_body(_run('{{logo}}')));
      final OfficeImage image = OfficeImage(png4x2);
      final DocxResult described = template.fill(<String, Object?>{
        'logo': DocxTemplatePicture(image, description: 'Firma logosu'),
      });
      expect(described.warnings, isEmpty);
      expect(_pictures(described.bytes).single.description, 'Firma logosu');
      final DocxResult scrubbed = template.fill(<String, Object?>{
        'logo': DocxTemplatePicture(image, description: 'a\u0001b'),
      });
      expect(_pictures(scrubbed.bytes).single.description, 'ab');
      expect(
        scrubbed.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.invalidCharactersRemoved, '{{logo}}'),
        ],
      );
      final DocxResult emptied = template.fill(<String, Object?>{
        'logo': DocxTemplatePicture(image, description: '\u0001'),
      });
      expect(_pictures(emptied.bytes).single.description, isNull);
      expect(_main(emptied.bytes), isNot(contains('descr=')));
    });

    test('a computed side past 1584 pt keeps the tag, '
        'templateValueNotPicture', () {
      final Uint8List template = _body(_run('{{logo}}'));
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'logo': DocxTemplatePicture(
          OfficeImage(pngOfSize(1, 2)),
          widthPt: 1584,
          description: 'a\u0001b',
        ),
      });
      expect(
        filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
        <(DocxWarningCode, String?)>[
          (DocxWarningCode.templateValueNotPicture, '{{logo}}'),
        ],
      );
      expect(comparePackages(template, filled.bytes), isEmpty);
    });

    test('a format on a picture tag is ignored', () {
      final DocxResult filled = DocxTemplate(
        _body(_run('{{logo:0.00}}')),
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      expect(filled.warnings, isEmpty);
      expect(_pictures(filled.bytes).single.image!.bytes, png4x2);
      expect(_main(filled.bytes), isNot(contains('{{')));
    });

    test('{{.}} in a repeated block of pictures places each', () {
      final Uint8List template = templateDocx(
        body:
            '<w:p>${_run('{{#logolar}}')}</w:p>'
            '<w:p>${_run('Logo {{.}}')}</w:p>'
            '<w:p>${_run('{{/logolar}}')}</w:p>'
            '<w:p>${_run('son')}</w:p>',
      );
      final List<Uint8List> pngs = <Uint8List>[
        pngOfSize(10, 10, rgb: 0xFF0000),
        pngOfSize(20, 10, rgb: 0x00FF00),
        pngOfSize(10, 20, rgb: 0x0000FF),
      ];
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'logolar': <Object?>[for (final Uint8List p in pngs) OfficeImage(p)],
      });
      expect(filled.warnings, isEmpty);
      final List<DocxPicture> pictures = _pictures(filled.bytes);
      expect(pictures, hasLength(3));
      for (int i = 0; i < 3; i++) {
        expect(pictures[i].image!.bytes, pngs[i], reason: 'copy $i');
      }
      expect(duplicateIds(filled.bytes), isEmpty);
      expect(_main(filled.bytes), isNot(contains('{{')));
    });

    test('{{.}} in an inline section places each picture in its paragraph', () {
      final Uint8List template = templateDocx(
        body:
            '<w:p>${_run('{{#logolar}}Logo {{.}} {{/logolar}}')}</w:p>'
            '<w:p>${_run('son')}</w:p>',
      );
      final List<Uint8List> pngs = <Uint8List>[
        pngOfSize(10, 10, rgb: 0xFF0000),
        pngOfSize(20, 10, rgb: 0x00FF00),
      ];
      final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
        'logolar': <Object?>[for (final Uint8List p in pngs) OfficeImage(p)],
      });
      expect(filled.warnings, isEmpty);
      final DocxDocument doc = DocxDocument.open(filled.bytes);
      expect(doc.body.blocks, hasLength(2));
      final DocxParagraph first = doc.body.blocks.first as DocxParagraph;
      expect(first.text, 'Logo  Logo  ');
      final List<DocxPicture> pictures = <DocxPicture>[
        for (final DocxInline i in first.inlines)
          if (i is DocxRun) ...i.content.whereType<DocxPicture>(),
      ];
      expect(pictures, hasLength(2));
      for (int i = 0; i < 2; i++) {
        expect(pictures[i].image!.bytes, pngs[i], reason: 'copy $i');
      }
      expect(duplicateIds(filled.bytes), isEmpty);
      expect(_main(filled.bytes), isNot(contains('{{')));
    });

    test('a tag in a hyperlink takes the picture inside the link', () {
      final DocxResult filled = DocxTemplate(
        _body('<w:hyperlink w:anchor="x">${_run('{{logo}}')}</w:hyperlink>'),
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      expect(filled.warnings, isEmpty);
      final DocxParagraph p =
          DocxDocument.open(filled.bytes).body.blocks.first as DocxParagraph;
      final DocxHyperlink link = p.inlines.single as DocxHyperlink;
      expect(
        (link.inlines.single as DocxRun).content.single,
        isA<DocxPicture>(),
      );
    });

    test('a merge field with a picture value stays, templateValueNotText', () {
      final Uint8List template = _body(
        '<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
        '<w:r><w:instrText xml:space="preserve"> MERGEFIELD logo '
        '</w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
        '<w:r><w:t>«logo»</w:t></w:r>'
        '<w:r><w:fldChar w:fldCharType="end"/></w:r>',
      );
      final DocxResult filled = DocxTemplate(
        template,
      ).fill(<String, Object?>{'logo': OfficeImage(png4x2)});
      expect(filled.warnings.map((DocxWarning w) => w.code), <DocxWarningCode>[
        DocxWarningCode.templateValueNotText,
      ]);
      expect(comparePackages(template, filled.bytes), isEmpty);
    });

    for (final (String what, List<int> bytes) in <(String, List<int>)>[
      ('three bytes', <int>[1, 2, 3]),
      ('a GIF', <int>[...'GIF89a'.codeUnits, 1, 0, 1, 0, 0, 0, 0]),
      ('a PNG cut short', pngOfSize(4, 4).sublist(0, 20)),
    ]) {
      test('a bad image keeps the tag, templateValueNotPicture: $what', () {
        final Uint8List template = _body(_run('{{logo}}'));
        final DocxResult filled = DocxTemplate(template).fill(<String, Object?>{
          'logo': OfficeImage(Uint8List.fromList(bytes)),
        }, options: const DocxTemplateOptions(removeMissing: true));
        expect(
          filled.warnings.map((DocxWarning w) => (w.code, w.detail)),
          <(DocxWarningCode, String?)>[
            (DocxWarningCode.templateValueNotPicture, '{{logo}}'),
          ],
        );
        expect(comparePackages(template, filled.bytes), isEmpty);
      });
    }

    test('one change set, undone whole', () {
      final Uint8List template = _body(
        '${templateRun('Logo: {{lo', rPr: '<w:b/>')}${_run('go}} sonu')}',
      );
      final DocxDocument doc = DocxDocument.open(template);
      final ({List<DocxWarning> warnings, ChangeSet changes}) fill =
          fillTemplateWithChanges(doc, <String, Object?>{
            'logo': OfficeImage(pngOfSize(30, 10)),
          }, const FillSettings());
      expect(fill.warnings, isEmpty);
      expect(_pictures(doc.save().bytes), hasLength(1));
      changeLogOf(doc).undo(fill.changes);
      expect(comparePackages(template, doc.save().bytes), isEmpty);
    });
  });
}

/// Points per centimetre.
const double _cmPt = 72 / 2.54;

/// A placeholder run of [descr] and [name] in a box of [cx] by [cy] EMU (4 cm
/// by 1.5 cm by default), of the drawing id [id].
String _boxed({
  String? descr,
  String? name,
  int id = 2,
  int cx = 1440000,
  int cy = 540000,
}) => placeholderRun(
  id: id,
  cx: cx,
  cy: cy,
  rId: 'rId14',
  descr: descr,
  name: name,
);

/// [docx] with a chart part, `word/charts/chart1.xml`, that the main
/// part's relationship `rIdC` names.
Uint8List _withChartPart(Uint8List docx) {
  final Map<String, Uint8List> parts = readXlsxBytes(docx);
  String text(String name) => utf8.decode(parts[name]!);
  return buildZip(<String, List<int>>{
    ...parts,
    '[Content_Types].xml': utf8.encode(
      text('[Content_Types].xml').replaceFirst(
        '</Types>',
        '<Override PartName="/word/charts/chart1.xml" ContentType="'
            'application/vnd.openxmlformats-officedocument.drawingml.chart+xml'
            '"/></Types>',
      ),
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      text('word/_rels/document.xml.rels').replaceFirst(
        '</Relationships>',
        '<Relationship Id="rIdC" Type="http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships/chart" '
            'Target="charts/chart1.xml"/></Relationships>',
      ),
    ),
    'word/charts/chart1.xml': utf8.encode(
      '<c:chartSpace xmlns:c="$_chartUri"/>',
    ),
  });
}

/// A table of one cell holding [inner] blocks.
String _table(String inner) =>
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr>'
    '<w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid><w:tr><w:tc><w:tcPr>'
    '<w:tcW w:w="4000" w:type="dxa"/></w:tcPr>$inner</w:tc></w:tr></w:tbl>';

/// The main part of [docx] as text.
String _main(Uint8List docx) =>
    utf8.decode(readXlsxBytes(docx)['word/document.xml']!);

/// Fills the placeholder `{{logo}}` with [data] and checks it warns
/// [expected] and leaves the picture as the template has it.
void _expectKept(
  Map<String, Object?> data,
  List<(DocxWarningCode, String?)> expected, {
  DocxTemplateOptions options = const DocxTemplateOptions(),
}) {
  final Uint8List template = _body(_boxed(descr: '{{logo}}'));
  final DocxResult filled = DocxTemplate(template).fill(data, options: options);
  expect(filled.warnings.map((DocxWarning w) => (w.code, w.detail)), expected);
  expect(comparePackages(template, filled.bytes), isEmpty);
}

/// Every inline picture of [docx] in reading order: the first section's
/// header, then the body, cells and hyperlinks included.
List<DocxPicture> _pictures(Uint8List docx) {
  final DocxDocument doc = DocxDocument.open(docx);
  final List<DocxPicture> out = <DocxPicture>[];
  void inlines(List<DocxInline> list) {
    for (final DocxInline inline in list) {
      if (inline is DocxRun) {
        out.addAll(inline.content.whereType<DocxPicture>());
      } else if (inline is DocxHyperlink) {
        inlines(inline.inlines);
      }
    }
  }

  void blocks(List<DocxBlock> list) {
    for (final DocxBlock block in list) {
      if (block is DocxParagraph) {
        inlines(block.inlines);
      } else if (block is DocxTable) {
        for (final DocxTableRow row in block.rows) {
          for (final DocxTableCell cell in row.cells) {
            blocks(cell.blocks);
          }
        }
      }
    }
  }

  blocks(doc.sections.first.header.blocks);
  blocks(doc.body.blocks);
  return out;
}

/// The DrawingML picture namespace.
const String _picUri =
    'http://schemas.openxmlformats.org/drawingml/2006/picture';

/// The DrawingML chart namespace.
const String _chartUri =
    'http://schemas.openxmlformats.org/drawingml/2006/chart';

/// An anchored placeholder run of [descr] and [name] in a box of 4 cm by
/// 1.5 cm, of the drawing id [id], at [posH] and [posV] EMU, wrapped by
/// [wrap], sized relative to the page when [sizeRel].
String _floating({
  String? descr,
  String? name,
  int id = 3,
  int posH = 0,
  int posV = 0,
  String wrap = '<wp:wrapNone/>',
  bool sizeRel = false,
}) => anchoredPlaceholderRun(
  id: id,
  cx: 1440000,
  cy: 540000,
  rId: 'rId14',
  descr: descr,
  name: name,
  posH: posH,
  posV: posV,
  wrap: wrap,
  sizeRel: sizeRel,
);

/// [docx] with a relationships part for its header whose `rId14` names
/// `word/media/image1.png`.
Uint8List _withHeaderImage(Uint8List docx) {
  final Map<String, Uint8List> parts = readXlsxBytes(docx);
  return buildZip(<String, List<int>>{
    ...parts,
    'word/_rels/header1.xml.rels': utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
      '<Relationships xmlns="$packageRelsNs">'
      '<Relationship Id="rId14" Type="${RelType.image}" '
      'Target="media/image1.png"/></Relationships>',
    ),
  });
}

/// Every `wp:anchor` of the part `word/<part>` of [docx], as written.
List<String> _anchors(Uint8List docx, {String part = 'document.xml'}) =>
    <String>[
      for (final RegExpMatch m in RegExp(
        r'<wp:anchor\b[\s\S]*?</wp:anchor>',
      ).allMatches(utf8.decode(readXlsxBytes(docx)['word/$part']!)))
        m.group(0)!,
    ];

/// The image bytes each `wp:anchor` of `word/<part>` of [docx] shows
/// (`anchoredImages`).
List<Uint8List> _anchoredImages(
  Uint8List docx, {
  String part = 'document.xml',
}) => anchoredImages(readXlsxBytes(docx), 'word/$part');
