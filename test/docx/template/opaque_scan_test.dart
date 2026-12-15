// Tests the scan of content the model keeps opaque for template tags and
// MERGEFIELD instructions (decision 0024, Ruling 14): text is joined per
// `w:p`, so a tag split over two paragraphs is no tag. Documents are built in
// memory, so they run on the web as well.
import 'dart:convert';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart';
import 'package:jet_office/src/docx/model/run_content.dart';
import 'package:jet_office/src/docx/template/opaque_scan.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:jet_office/src/opc/opaque_xml.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:test/test.dart';

import '../support/docx_builder.dart';
import '../support/t3_documents.dart' show placeholderRun;
import '../support/template_documents.dart' show textBoxAround, textBoxDrawing;

/// The body's first paragraph's first run's content of a document whose
/// one paragraph is a run of [runContent].
DocxRunContent _contentOf(String runContent) {
  final DocxDocument doc = DocxDocument.open(
    buildDocx(
      document:
          '<w:document xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}"><w:body>'
          '<w:p><w:r>$runContent</w:r></w:p></w:body></w:document>',
    ),
  );
  final DocxParagraph p = doc.body.blocks.first as DocxParagraph;
  return (p.inlines.first as DocxRun).content.first;
}

/// The texts of [finds].
List<String> _texts(List<OpaqueFind> finds) => <String>[
  for (final OpaqueFind f in finds) f.text,
];

List<String> _scan(String runContent) {
  final DocxRunContent c = _contentOf(runContent);
  return _texts(placeholdersIn(opaqueRunContentXml(c as DocxOpaqueRunContent)));
}

/// What the scan finds in the first block of [doc], a content control.
List<OpaqueFind> _controlScan(DocxDocument doc) =>
    placeholdersInControl(doc.body.blocks.first as DocxBlockContentControl);

/// [xml], an element, captured as it would be read.
OpaqueXml _capture(String xml) {
  final XmlPullReader r = XmlPullReader('<a $_decls>$xml</a>')
    ..next()
    ..next();
  return OpaqueXml.capture(r);
}

const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:mc="${Ns.mc}"';

void main() {
  group('placeholdersIn', () {
    test('a tag split over two paragraphs of a text box is no tag', () {
      expect(_scan(textBoxDrawing(<String>['{{a', '}}'])), isEmpty);
    });

    test('a tag in a text box paragraph is found', () {
      expect(_scan(textBoxDrawing(<String>['{{a}}'])), <String>['{{a}}']);
    });

    test('tags in two paragraphs, joined over runs, in order', () {
      final String drawing = textBoxDrawing(<String>['{{a']).replaceFirst(
        '<w:t>{{a</w:t></w:r>',
        '<w:t>{{a</w:t></w:r><w:r><w:t>}} {{b}}</w:t></w:r>',
      );
      expect(_scan(drawing), <String>['{{a}}', '{{b}}']);
    });

    test('a MERGEFIELD instruction is found', () {
      final DocxDocument doc = DocxDocument.open(
        buildDocx(
          document:
              '<w:document xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}"><w:body>'
              '<w:sdt><w:sdtContent><w:p><w:r>'
              '<w:instrText xml:space="preserve"> MERGEFIELD Ad </w:instrText>'
              '</w:r><w:r><w:instrText> PAGE </w:instrText></w:r></w:p>'
              '</w:sdtContent></w:sdt></w:body></w:document>',
        ),
      );
      expect(_texts(_controlScan(doc)), <String>[' MERGEFIELD Ad ']);
    });

    test('a w:fldSimple MERGEFIELD instruction is found', () {
      final DocxDocument doc = DocxDocument.open(
        buildDocx(
          document:
              '<w:document xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}"><w:body>'
              '<w:sdt><w:sdtContent><w:p>'
              '<w:fldSimple w:instr=" MERGEFIELD Soyad "><w:r><w:t>«Soyad»'
              '</w:t></w:r></w:fldSimple>'
              '<w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r>'
              '</w:fldSimple></w:p></w:sdtContent></w:sdt>'
              '</w:body></w:document>',
        ),
      );
      expect(_texts(_controlScan(doc)), <String>[' MERGEFIELD Soyad ']);
    });

    test('the fallback of mc:AlternateContent is not scanned twice', () {
      final String drawing = textBoxDrawing(<String>['{{a}}']);
      final String alternate =
          '<mc:AlternateContent xmlns:mc="${Ns.mc}"><mc:Choice Requires="wps">'
          '$drawing</mc:Choice><mc:Fallback><w:pict><w:p><w:r><w:t>{{a}}'
          '</w:t></w:r></w:p></w:pict></mc:Fallback></mc:AlternateContent>';
      expect(_scan(alternate), <String>['{{a}}']);
    });
  });

  group('placeholdersInControl', () {
    String t(String text) => '<w:r><w:t>$text</w:t></w:r>';
    String instr(String text) =>
        '<w:r><w:instrText xml:space="preserve">$text</w:instrText></w:r>';
    String sdt(String content) =>
        '<w:sdt><w:sdtPr/><w:sdtContent>$content</w:sdtContent></w:sdt>';
    const String tbl = '<w:tbl><w:tblPr/><w:tblGrid/>';
    final String field =
        '<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
        '${instr(' MERGE')}${instr('FIELD Ad ')}'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>${t('{{r}}')}'
        '<w:r><w:fldChar w:fldCharType="end"/></w:r>';
    final Map<String, String> contents = <String, String>{
      'paragraphs': '<w:p>${t('{{a')}${t('}}')}</w:p><w:p>${t('{{b}}')}</w:p>',
      'a tag over two paragraphs':
          '<w:p>${t('{{a')}</w:p><w:p>${t('}}')}</w:p>',
      'a nested control, a link and a tab':
          '<w:p>${t('{{a')}${sdt(t('}}{{c}}'))}<w:hyperlink w:anchor="x">'
          '${t('{{d')}</w:hyperlink><w:r><w:t>}}{{e</w:t><w:tab/>'
          '<w:t>}}</w:t></w:r></w:p>',
      'a control around blocks': '${sdt('<w:p>${t('{{a}}')}</w:p>')}<w:p/>',
      'a field': '<w:p>$field</w:p>',
      'a tracked insertion and deletion':
          '<w:p><w:ins w:id="1">${t('{{a}}')}</w:ins><w:del w:id="2"><w:r>'
          '<w:delText>{{no}}</w:delText></w:r></w:del></w:p>',
      'a table with a kept row':
          '$tbl<w:tr><w:tc><w:p>${t('{{a}}')}</w:p></w:tc>'
          '${sdt('<w:tc><w:p>${t('{{cell}}')}</w:p></w:tc>')}</w:tr>'
          '${sdt('<w:tr><w:tc><w:p>${t('{{row}}')}</w:p></w:tc></w:tr>')}'
          '</w:tbl><w:p/>',
      'a text box':
          '<w:p>${t('{{a}}')}<w:r>${textBoxDrawing(<String>['{{box}}'])}'
          '</w:r>${t('{{b}}')}</w:p>',
      'pictures':
          '<w:p>${placeholderRun(id: 2, cx: 100, cy: 100, rId: 'rId1', descr: '{{logo}}')}'
          '${placeholderRun(id: 3, cx: 100, cy: 100, rId: 'rId1', name: '{{seal}}')}'
          '</w:p>',
    };
    for (final MapEntry<String, String> e in contents.entries) {
      test('finds what the scan of its XML finds: ${e.key}', () {
        final String xml = sdt(e.value);
        final DocxDocument doc = DocxDocument.open(
          buildDocx(
            document:
                '<w:document $_decls><w:body>$xml<w:p/></w:body></w:document>',
          ),
        );
        List<Object?> facts(List<OpaqueFind> finds) => <Object?>[
          for (final OpaqueFind f in finds) f.toString(),
        ];
        final List<OpaqueFind> typed = _controlScan(doc);
        final List<OpaqueFind> scanned = placeholdersIn(_capture(xml));
        expect(_texts(typed), _texts(scanned));
        expect(facts(typed), facts(scanned));
        if (e.key != 'a tag over two paragraphs') expect(typed, isNotEmpty);
      });
    }
  });

  group('drawings', () {
    test('opaque scan reads descr and name of drawings', () {
      // A text box holding a placeholder by descr and one by name, in
      // document order with the text box's own text tag.
      String run(int id, {String? descr, String? name}) => placeholderRun(
        id: id,
        cx: 100,
        cy: 100,
        rId: 'rId1',
        descr: descr,
        name: name,
      );
      final String drawing = textBoxAround(
        '<w:p>${run(2, descr: '{{logo}}', name: '{{not}}')}</w:p>'
        '<w:p><w:r><w:t>{{a}}</w:t></w:r></w:p>'
        '<w:p>${run(3, descr: 'A seal', name: ' {{seal}} ')}</w:p>'
        '<w:p>${run(4, descr: 'Logo {{x}}')}</w:p>'
        '<w:p>${run(5, descr: 'No tag')}</w:p>',
      );
      final List<OpaqueFind> finds = placeholdersIn(
        opaqueRunContentXml(_contentOf(drawing) as DocxOpaqueRunContent),
      );
      expect(_texts(finds), <String>[
        '{{logo}}',
        '{{a}}',
        '{{seal}}',
        'Logo {{x}}',
      ]);
      expect(finds.map((OpaqueFind f) => f.picture?.tag?.path), <List<String>?>[
        <String>['logo'],
        null,
        <String>['seal'],
        null,
      ]);
      expect(finds.map((OpaqueFind f) => f.picture != null), <bool>[
        true,
        false,
        true,
        true,
      ]);
    });

    test('the alt text of a drawing in a footnote is found', () {
      final String run = placeholderRun(
        id: 1,
        cx: 1,
        cy: 1,
        rId: 'rId1',
        descr: '{{logo}}',
      );
      final DocxDocument doc = DocxDocument.open(
        buildDocx(
          extra: <String, List<int>>{
            'word/footnotes.xml': utf8.encode(
              '<w:footnotes xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}">'
              '<w:footnote w:id="1"><w:p>'
              '$run'
              '</w:p></w:footnote></w:footnotes>',
            ),
          },
        ),
      );
      final List<OpaqueFind> finds = placeholdersInPart(
        docxPackageOf(doc),
        '/word/footnotes.xml',
      );
      expect(_texts(finds), <String>['{{logo}}']);
      expect(finds.single.picture!.tag!.path, <String>['logo']);
    });
  });

  group('placeholdersInPart', () {
    test('a footnotes part is scanned per paragraph', () {
      final DocxDocument doc = DocxDocument.open(
        buildDocx(
          extra: <String, List<int>>{
            'word/footnotes.xml': utf8.encode(
              '<w:footnotes xmlns:w="${Ns.w}"><w:footnote w:id="1"><w:p>'
              '<w:r><w:t>{{not}}</w:t></w:r></w:p><w:p><w:r><w:t>{{x</w:t>'
              '</w:r></w:p><w:p><w:r><w:t>}}</w:t></w:r></w:p></w:footnote>'
              '</w:footnotes>',
            ),
          },
        ),
      );
      expect(
        _texts(placeholdersInPart(docxPackageOf(doc), '/word/footnotes.xml')),
        <String>['{{not}}'],
      );
    });

    test('a damaged part gives nothing', () {
      final DocxDocument doc = DocxDocument.open(
        buildDocx(
          extra: <String, List<int>>{
            'word/footnotes.xml': utf8.encode(
              '<w:footnotes xmlns:w="${Ns.w}"><w:footnote><w:p><w:r><w:t>'
              '{{not}}</w:t></w:r></w:p>',
            ),
          },
        ),
      );
      expect(
        _texts(placeholdersInPart(docxPackageOf(doc), '/word/footnotes.xml')),
        isEmpty,
      );
    });

    test('a part the package lacks gives nothing', () {
      final DocxDocument doc = DocxDocument.open(buildDocx());
      expect(
        _texts(placeholdersInPart(docxPackageOf(doc), '/word/endnotes.xml')),
        isEmpty,
      );
    });
  });
}
