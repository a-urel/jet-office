// Tests the outline level a paragraph style gives, its own or one it inherits
// (decision 0032, point 2). Web-safe.
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/model/styles.dart' show outlineLevelOfStyle;
import 'package:test/test.dart';

import '../support/localized_document.dart';
import '../support/styles_documents.dart';

String _based(String on) => '<w:basedOn w:val="$on"/>';

String _level(int level) => '<w:pPr><w:outlineLvl w:val="$level"/></w:pPr>';

void main() {
  final DocxStyles styles = DocxDocument.open(
    docxWithStyles(
      styles: stylesXmlOf(<String>[
        styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
        styleXml('paragraph', 'Balk2', 'heading 2', children: _level(1)),
        styleXml('paragraph', 'Madde', 'Madde', children: _based('Balk2')),
        styleXml('paragraph', 'Alt', 'Alt', children: _based('Madde')),
        styleXml(
          'paragraph',
          'TBal',
          'TOC Heading',
          children: '${_based('Balk2')}${_level(9)}',
        ),
        styleXml('paragraph', 'A', 'A', children: _based('B')),
        styleXml('paragraph', 'B', 'B', children: _based('A')),
        styleXml('paragraph', 'Kopuk', 'Kopuk', children: _based('Yok')),
        styleXml('character', 'Vurgu', 'Vurgu'),
      ]),
    ),
  ).styles;

  test('a style gives its own level, else the one it inherits', () {
    expect(outlineLevelOfStyle(styles, 'Balk2'), 1);
    expect(outlineLevelOfStyle(styles, 'Madde'), 1);
    expect(outlineLevelOfStyle(styles, 'Alt'), 1);
    expect(outlineLevelOfStyle(styles, 'TBal'), 9);
  });

  test('a style with none, a missing base and another type give null', () {
    for (final String? id in <String?>[
      null,
      'Normal',
      'Kopuk',
      'Yok',
      'Vurgu',
    ]) {
      expect(outlineLevelOfStyle(styles, id), isNull, reason: '$id');
    }
  });

  test('styles based on each other end the walk', () {
    expect(outlineLevelOfStyle(styles, 'A'), isNull);
    expect(outlineLevelOfStyle(styles, 'B'), isNull);
  });
}
