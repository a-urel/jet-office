// Tests for `beginContentControlWrite`, what every write to a content control
// starts with: the placeholder state ends, and a data binding goes and is
// reported at each save. They build documents in memory, so they run on the
// web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, editsOf;
import 'package:jet_office/src/docx/model/blocks.dart' show copyBlocks;
import 'package:jet_office/src/docx/model/content_controls.dart'
    show beginContentControlWrite;
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import '../support/docx_builder.dart';
import '../support/localized_document.dart' show styleXml, stylesXmlOf;
import '../support/styles_documents.dart' show docxWithStyles;

const String _decls =
    'xmlns:w="${Ns.w}" xmlns:w15="http://schemas.microsoft.com/office/word/'
    '2012/wordml"';

/// A document of [body] whose style `YerTutucuMetni` has the name Word gives
/// the prompt's style, as a Turkish Word writes it, and `PlaceholderText`
/// another.
Uint8List _docx(String body) => docxWithStyles(
  styles: stylesXmlOf(<String>[
    styleXml('character', 'YerTutucuMetni', 'Placeholder Text'),
    styleXml('character', 'PlaceholderText', 'Mine'),
  ]),
  document:
      '<w:document $_decls><w:body>$body<w:p/><w:sectPr/></w:body>'
      '</w:document>',
);

String _styled(String text, String id) =>
    '<w:r><w:rPr><w:rStyle w:val="$id"/><w:b/></w:rPr><w:t>$text</w:t></w:r>';

String _sdt(String pr, String content) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

const String _prompt =
    '<w:placeholder><w:docPart w:val="X"/></w:placeholder><w:showingPlcHdr/>';
const String _bound =
    '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/>'
    '<w15:dataBinding w:xpath="/a" w:storeItemID="{0}"/>';

String _main(Uint8List bytes) =>
    utf8.decode(readXlsxBytes(bytes)['word/document.xml']!);

List<String> _bindingWarnings(DocxResult saved) => <String>[
  for (final DocxWarning w in saved.warnings)
    if (w.code == DocxWarningCode.contentControlBindingRemoved)
      '${w.detail} ${w.count} ${w.locations.join(', ')}',
];

ChangeSet _begin(DocxDocument doc, DocxContentControl control) =>
    editsOf(doc).transaction(() => beginContentControlWrite(control));

void main() {
  for (final bool inline in <bool>[true, false]) {
    group(inline ? 'an inline control' : 'a block control', () {
      DocxDocument open(String pr, String runs) => DocxDocument.open(
        _docx(
          inline
              ? '<w:p>${_sdt(pr, runs)}</w:p>'
              : _sdt(pr, '<w:p>$runs</w:p>'),
        ),
      );
      final String at = inline ? 'body/p[0]/sdt[0]' : 'body/sdt[0]';

      test('stops showing its prompt, whose style goes by its name', () {
        final DocxDocument doc = open(
          _prompt,
          '${_styled('a', 'YerTutucuMetni')}${_styled('b', 'PlaceholderText')}',
        );
        final Uint8List before = doc.save().bytes;
        final DocxContentControl control = doc.body.contentControls.single;
        expect(control.isShowingPlaceholder, isTrue);
        final ChangeSet set = _begin(doc, control);
        expect(control.isShowingPlaceholder, isFalse);
        final String xml = _main(doc.save().bytes);
        expect(xml, isNot(contains('showingPlcHdr')));
        expect(xml, contains('<w:docPart w:val="X"/>'));
        expect(xml, isNot(contains('YerTutucuMetni')));
        expect(xml, contains('<w:rStyle w:val="PlaceholderText"/>'));
        expect(RegExp('<w:b/>').allMatches(xml), hasLength(2));
        changeLogOf(doc).revertSet(set);
        expect(control.isShowingPlaceholder, isTrue);
        expect(comparePackages(before, doc.save().bytes), isEmpty);
      });

      test('whose placeholder state is written twice or cannot be read loses '
          'the style of the prompt too', () {
        for (final String pr in <String>[
          '<w:showingPlcHdr/><w:showingPlcHdr/>',
          '<w:showingPlcHdr w:val="maybe"/>',
        ]) {
          final DocxDocument doc = open(pr, _styled('a', 'YerTutucuMetni'));
          beginContentControlWrite(doc.body.contentControls.single);
          final String xml = _main(doc.save().bytes);
          expect(xml, isNot(contains('showingPlcHdr')), reason: pr);
          expect(xml, isNot(contains('YerTutucuMetni')), reason: pr);
        }
      });

      test('that shows its own content keeps the styles of its runs', () {
        final DocxDocument doc = open('', _styled('a', 'YerTutucuMetni'));
        final Uint8List before = doc.save().bytes;
        beginContentControlWrite(doc.body.contentControls.single);
        expect(_main(doc.save().bytes), _main(before));
        expect(comparePackages(before, doc.save().bytes), isEmpty);
      });

      test('loses its binding, warned at each save until undone', () {
        final DocxDocument doc = open(
          '<w:alias w:val="Adres"/><w:tag w:val="adres"/>$_bound<w:text/>',
          _styled('a', 'PlaceholderText'),
        );
        final Uint8List before = doc.save().bytes;
        final DocxContentControl control = doc.body.contentControls.single;
        expect(_bindingWarnings(doc.save()), isEmpty);
        final ChangeSet set = _begin(doc, control);
        expect(control.isBound, isFalse);
        expect(_main(doc.save().bytes), isNot(contains('dataBinding')));
        for (int i = 0; i < 2; i++) {
          expect(_bindingWarnings(doc.save()), <String>['adres 1 $at']);
        }
        expect(
          _bindingWarnings(DocxDocument.open(doc.save().bytes).save()),
          isEmpty,
        );
        changeLogOf(doc).revertSet(set);
        expect(control.isBound, isTrue);
        expect(_bindingWarnings(doc.save()), isEmpty);
        expect(comparePackages(before, doc.save().bytes), isEmpty);
      });

      test('is named by its title without a tag, and by nothing without '
          'both', () {
        for (final (String pr, String name) in <(String, String)>[
          ('<w:alias w:val="Adres"/>', 'Adres'),
          ('', 'null'),
        ]) {
          final DocxDocument doc = open('$pr$_bound', '');
          beginContentControlWrite(doc.body.contentControls.single);
          expect(_bindingWarnings(doc.save()), <String>['$name 1 $at']);
        }
      });
    });
  }

  test('a control inside keeps its own prompt and binding', () {
    final DocxDocument doc = DocxDocument.open(
      _docx(
        _sdt(
          '$_prompt$_bound',
          '<w:p>${_styled('a', 'YerTutucuMetni')}'
              '${_sdt('$_prompt$_bound', _styled('b', 'YerTutucuMetni'))}</w:p>'
              '<w:tbl><w:tr><w:tc><w:p>${_styled('c', 'YerTutucuMetni')}</w:p>'
              '</w:tc></w:tr></w:tbl>',
        ),
      ),
    );
    final List<DocxContentControl> controls = doc.body.contentControls.toList();
    beginContentControlWrite(controls.first);
    expect(controls.last.isShowingPlaceholder, isTrue);
    expect(controls.last.isBound, isTrue);
    final String xml = _main(doc.save().bytes);
    expect(RegExp('YerTutucuMetni').allMatches(xml), hasLength(1));
    beginContentControlWrite(controls.last);
    expect(_bindingWarnings(doc.save()), <String>[
      'null 2 body/sdt[0], body/sdt[0]/p[0]/sdt[0]',
    ]);
  });

  test('inline controls of a paragraph count in file order, held ones '
      'too', () {
    final DocxDocument doc = DocxDocument.open(
      _docx(
        '<w:p>${_sdt('', _sdt(_bound, ''))}'
        '<w:hyperlink w:anchor="a">${_sdt(_bound, '')}</w:hyperlink></w:p>',
      ),
    );
    doc.body.contentControls.skip(1).forEach(beginContentControlWrite);
    expect(_bindingWarnings(doc.save()), <String>[
      'null 2 body/p[0]/sdt[1], body/p[0]/sdt[2]',
    ]);
  });

  test('an inline control that stays opaque counts in the locations, one in '
      'an opaque inline does not', () {
    const String twice =
        '<w:sdt><w:sdtContent/><w:sdtContent/></w:sdt>'
        '<w:ins w:id="1"><w:sdt><w:sdtContent/></w:sdt></w:ins>';
    final DocxDocument doc = DocxDocument.open(
      _docx('<w:p>$twice${_sdt(_bound, '')}</w:p>'),
    );
    beginContentControlWrite(doc.body.contentControls.single);
    expect(_bindingWarnings(doc.save()), <String>['null 1 body/p[0]/sdt[1]']);
  });

  test('a copy of a bound control loses its binding alone', () {
    final DocxDocument doc = DocxDocument.open(_docx(_sdt(_bound, '<w:p/>')));
    doc.body.insertBlock(
      1,
      copyBlocks(doc.body.blocks.sublist(0, 1), maxDepth: 256).items.single,
    );
    final List<DocxContentControl> controls = doc.body.contentControls.toList();
    beginContentControlWrite(controls.last);
    expect(controls.first.isBound, isTrue);
    expect(_bindingWarnings(doc.save()), <String>['null 1 body/sdt[1]']);
  });

  test('a control taken out warns only when it is saved in a document', () {
    final DocxDocument doc = DocxDocument.open(_docx(_sdt(_bound, '<w:p/>')));
    final DocxBlock control = doc.body.blocks.first;
    doc.body.removeBlockAt(0);
    beginContentControlWrite(control as DocxContentControl);
    expect(_bindingWarnings(doc.save()), isEmpty);
    final DocxDocument other = DocxDocument();
    other.body.insertBlock(0, control);
    expect(_bindingWarnings(other.save()), <String>['null 1 body/sdt[0]']);
  });

  test('without styles that can be read, the prompt style is the id Word '
      'gives it', () {
    final DocxDocument doc = DocxDocument.open(
      buildDocx(
        document:
            '<w:document $_decls><w:body>${_sdt(_prompt, '<w:p>'
            '${_styled('a', 'PlaceholderText')}${_styled('b', 'X')}</w:p>')}'
            '<w:p/></w:body></w:document>',
      ),
    );
    beginContentControlWrite(doc.body.contentControls.single);
    final String xml = _main(doc.save().bytes);
    expect(xml, isNot(contains('PlaceholderText')));
    expect(xml, contains('<w:rStyle w:val="X"/>'));
  });
}
