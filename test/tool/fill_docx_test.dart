// Tests tool/fill_docx.dart: every document of a directory filled with the
// fixed Turkish data, for the Open XML SDK to validate. It reads and writes
// files, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:test/test.dart';

import '../../tool/fill_docx.dart';
import '../../tool/src/text_compare.dart' show docxFullText, docxStoriesText;
import '../docx/support/d8_documents.dart' show d8TemplateWithOwnStyle;
import '../docx/support/docx_builder.dart' show buildZip, rewriteDocxPart;
import '../docx/support/t3_documents.dart';
import '../docx/support/template_documents.dart';
import '../fixtures/docx_fixtures.dart';
import '../support/read_xlsx.dart';

void main() {
  late Directory temp;
  late Directory input;
  late Directory output;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('fill_docx_test');
    input = Directory('${temp.path}/in')..createSync();
    output = Directory('${temp.path}/out');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Uint8List fixture(String name) => docxFixtures()
      .singleWhere((DocxFixture f) => f.name == name)
      .build()
      .bytes;

  void put(String name, List<int> bytes) =>
      File('${input.path}/$name').writeAsBytesSync(bytes);

  int run({
    StringBuffer? out,
    StringBuffer? err,
    Uint8List Function(String name, Uint8List saved)? corruptForTest,
    Map<String, Object?> Function()? dataForTest,
  }) => runFillDocx(
    <String>[input.path, output.path],
    out: out ?? StringBuffer(),
    err: err ?? StringBuffer(),
    corruptForTest: corruptForTest,
    dataForTest: dataForTest,
  );

  List<String> written() => <String>[
    for (final FileSystemEntity e in output.listSync()) e.uri.pathSegments.last,
  ];

  test('fills the template and a document without tags: exit 0', () {
    put('t1_template.docx', fixture('t1_template'));
    put('d4_headers.docx', fixture('d4_headers'));
    put(r'~$t1_template.docx', <int>[1, 2]);
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    expect(err.toString(), isEmpty);
    expect(
      written(),
      unorderedEquals(<String>['t1_template.docx', 'd4_headers.docx']),
    );
    expect(out.toString(), contains('All 2 documents filled.'));
    final DocxDocument filled = DocxDocument.open(
      File('${output.path}/t1_template.docx').readAsBytesSync(),
    );
    final DocxFixture values = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't1_values',
    );
    // The tool fills with the data the t1_values fixture was filled with.
    expect(docxFullText(filled), values.expectedText);
    expect(docxStoriesText(filled), values.headerFooterText);
  });

  test('the data is the fixed Turkish set', () {
    final Map<String, Object?> data = fillDocxData();
    expect(data['tarih'], DateTime(2026, 11, 14));
    expect(data['tutar'], FormatDecimal('1234.56'));
    expect(data['miktar'], FormatDecimal('2.5'));
    expect((data['firma']! as Map<String, Object?>).keys, <String>[
      'unvan',
      'adres',
    ]);
    expect(data.keys, containsAll(<String>['Ad', 'Müşteri Adı', 'Tarih']));
    expect(dataHasPath(data, 'firma.unvan'), isTrue);
    expect(dataHasPath(data, 'firma.yok'), isFalse);
    expect(dataHasPath(data, 'tarih.gun'), isFalse);
  });

  test('fills the merge fields: exit 0', () {
    put('t1_merge_fields_template.docx', t1MergeFieldsTemplate());
    final StringBuffer out = StringBuffer();
    expect(run(out: out), 0, reason: '$out');
    final DocxDocument filled = DocxDocument.open(
      File('${output.path}/t1_merge_fields_template.docx').readAsBytesSync(),
    );
    final DocxFixture merge = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't1_merge_fields',
    );
    expect(docxFullText(filled), merge.expectedText);
    expect(DocxTemplate.tagsOf(filled), isEmpty);
  });

  test('reports a header changed where only an unfillable tag is', () {
    // `{{musteri.ad}}` in a tracked insertion is listed with a problem and
    // left as written, so its header may not change.
    put(
      'insertion.docx',
      templateWithHeader(
        headerInline: tagInInsertion('{{musteri.ad}}'),
        bodyInline: templateRun('{{firma.unvan}}'),
      ),
    );
    expect(run(), 0);
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/header1.xml',
          (String xml) => xml.replaceFirst('</w:hdr>', '<w:p/></w:hdr>'),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        'insertion.docx: a part outside the allowed set: '
        'word/header1.xml',
      ),
    );
  });

  test('bad arguments: exit 2', () {
    final StringBuffer err = StringBuffer();
    expect(runFillDocx(<String>[], out: StringBuffer(), err: err), 2);
    expect(err.toString(), contains('Usage'));
    expect(
      runFillDocx(
        <String>['${temp.path}/none', output.path],
        out: StringBuffer(),
        err: StringBuffer(),
      ),
      2,
    );
    // A directory without a .docx.
    expect(run(), 2);
  });

  test('a truncated copy: exit 1, named', () {
    final Uint8List bytes = fixture('t1_template');
    put('t1_template.docx', bytes);
    put('broken.docx', Uint8List.sublistView(bytes, 0, bytes.length ~/ 2));
    final StringBuffer out = StringBuffer();
    expect(run(out: out), 1);
    expect(out.toString(), contains('broken.docx: '));
    expect(out.toString(), isNot(contains('t1_template.docx: ')));
    expect(out.toString(), contains('1 of 2 documents failed.'));
  });

  test('reports a filled tag still in the text', () {
    put('t1_template.docx', fixture('t1_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst('Saygılarımızla.', '{{miktar}}'),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('t1_template.docx: '));
    expect(out.toString(), contains('{{miktar}}'));
  });

  test('reports a missing tag that was removed', () {
    put('t1_template.docx', fixture('t1_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst('{{yok}}', ''),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('{{yok}}'));
  });

  test('reports a merge field left whose name the data has', () {
    put('t1_merge_fields.docx', fixture('t1_merge_fields'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst(
            'Saygılarımızla.</w:t></w:r>',
            'Saygılarımızla.</w:t></w:r>'
                '<w:fldSimple w:instr=" MERGEFIELD Ad "><w:r><w:t>«Ad»</w:t>'
                '</w:r></w:fldSimple>',
          ),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('MERGEFIELD Ad'));
  });

  test('reports a part outside the allowed set', () {
    put('d4_headers.docx', fixture('d4_headers'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/header1.xml',
          (String xml) => xml.replaceFirst('Header one', 'Header two'),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('word/header1.xml'));
  });

  group('contents tables (D8)', () {
    /// A template whose headings the data changes, with a table of them, its
    /// first entry listing a tag, and a missing tag in the last heading.
    Uint8List template() {
      final DocxDocument doc = DocxDocument();
      void heading(String text, DocxBuiltInStyle style) =>
          doc.body.addParagraph(text).style = doc.styles.ensure(style);
      heading('{{firma.unvan}}', DocxBuiltInStyle.heading1);
      doc.body.addParagraph('{{#kalemler}}');
      heading('{{ad}}', DocxBuiltInStyle.heading1);
      doc.body.addParagraph('{{/kalemler}}');
      heading('{{yok}}', DocxBuiltInStyle.heading1);
      doc.body.addParagraph('Son');
      doc.body.insertTableOfContents(0, askWordToUpdate: false);
      return doc.save().bytes;
    }

    test('are updated, and Word asked: exit 0', () {
      put('contents.docx', template());
      final StringBuffer out = StringBuffer();
      expect(run(out: out), 0, reason: out.toString());
      final DocxDocument doc = DocxDocument.open(
        File('${output.path}/contents.docx').readAsBytesSync(),
      );
      expect(doc.updateFieldsOnOpen, isTrue);
      expect(doc.body.tablesOfContents.single.entries.last.text, '{{yok}}');
    });

    test('reports another setting changed', () {
      put('contents.docx', template());
      final StringBuffer out = StringBuffer();
      expect(
        run(
          out: out,
          corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
            saved,
            'word/settings.xml',
            (String xml) => xml.replaceFirst(
              '<w:updateFields',
              '<w:mirrorMargins/><w:updateFields',
            ),
          ),
        ),
        1,
      );
      expect(out.toString(), contains('word/settings.xml'));
    });

    test('reports an entry that is not its heading', () {
      put('contents.docx', template());
      final StringBuffer out = StringBuffer();
      expect(
        run(
          out: out,
          // The first time the company stands in the part is in its entry.
          corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
            saved,
            'word/document.xml',
            (String xml) => xml.replaceFirst('Acme A.Ş.', 'Başka A.Ş.'),
          ),
        ),
        1,
      );
      expect(out.toString(), contains('are not its headings'));
      expect(out.toString(), contains('Başka A.Ş.'));
    });

    test('one that was behind and whose headings stay: exit 0, and a setting '
        'that changes then is a problem', () {
      // Outside the headings: the fill changes none of them.
      final DocxDocument plain = DocxDocument();
      final DocxParagraph heading = plain.body.addParagraph('Eski')
        ..style = plain.styles.ensure(DocxBuiltInStyle.heading1);
      plain.body
        ..addParagraph('{{firma.unvan}}')
        ..insertTableOfContents(0, askWordToUpdate: false);
      (heading.inlines.whereType<DocxRun>().single).text = 'Yeni';
      put('behind.docx', plain.save().bytes);
      final StringBuffer out = StringBuffer();
      expect(run(out: out), 0, reason: out.toString());
      expect(
        run(
          out: out,
          corruptForTest: (String name, Uint8List saved) {
            final DocxDocument changed = DocxDocument.open(saved)
              ..updateFieldsOnOpen = true;
            return changed.save().bytes;
          },
        ),
        1,
      );
      expect(out.toString(), contains('word/settings.xml'));
    });

    test('a table the library does not update keeps its entries, with the '
        'warning: exit 0', () {
      put('word.docx', d8TemplateWithOwnStyle());
      final StringBuffer out = StringBuffer();
      expect(run(out: out), 0, reason: out.toString());
      final DocxDocument doc = DocxDocument.open(
        File('${output.path}/word.docx').readAsBytesSync(),
      );
      expect(
        doc.body.tablesOfContents.single.entries.first.text,
        'Taraflar: {{musteri.ad}}',
      );
    });

    test('reports a style the template had changed', () {
      put('contents.docx', template());
      final StringBuffer out = StringBuffer();
      expect(
        run(
          out: out,
          corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
            saved,
            'word/styles.xml',
            (String xml) => xml.replaceFirst('heading 1', 'heading 9'),
          ),
        ),
        1,
      );
      expect(out.toString(), contains('word/styles.xml'));
    });
  });

  test('reports a changed [Content_Types].xml', () {
    put('t1_template.docx', fixture('t1_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          '[Content_Types].xml',
          (String xml) => xml.replaceFirst(
            '</Types>',
            '<Default Extension="png" ContentType="image/png"/></Types>',
          ),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('[Content_Types].xml'));
  });

  test('fills sections and checks tags inside them', () {
    put('t2_template.docx', fixture('t2_template'));
    put('t2_nested_template.docx', fixture('t2_nested_template'));
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    final DocxDocument values = DocxDocument.open(
      File('${output.path}/t2_template.docx').readAsBytesSync(),
    );
    expect(docxFullText(values), t2ValuesText.join('\n'));
    final DocxDocument nested = DocxDocument.open(
      File('${output.path}/t2_nested_template.docx').readAsBytesSync(),
    );
    expect(docxFullText(nested), t2NestedText.join('\n'));
  });

  test('accepts missing names past the ten details a warning keeps', () {
    // fillDocxData() names none of the contract's parties, clauses or
    // payments: 13 missing tags of the main part, past the ten distinct
    // details the warning collector keeps per part and code; the rest
    // aggregate into one warning whose detail is null.
    put('t3_contract_template.docx', fixture('t3_contract_template'));
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    expect(out.toString(), contains('All 1 documents filled.'));
  });

  test('a filled tag left is still reported past the ten details', () {
    put('t3_contract_template.docx', fixture('t3_contract_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) =>
              xml.replaceFirst('HİZMET SÖZLEŞMESİ', '{{firma.unvan}}'),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('{{firma.unvan}} in /word/document.xml'));
  });

  test('reports a section tag the data names that is left', () {
    put('t2_template.docx', fixture('t2_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst('Durum: ', 'Durum: {{#odendi}}'),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        't2_template.docx: {{#odendi}} in /word/document.xml was not filled',
      ),
    );
  });

  test('reports a tag inside a section that is left', () {
    put('t2_template.docx', fixture('t2_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst('Kurulum', '{{aciklama}}'),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('{{aciklama}} in a section'));
  });

  test('reports an id written twice', () {
    put('t2_nested_template.docx', fixture('t2_nested_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceAllMapped(
            RegExp(r'<wp:docPr id="\d+"'),
            (Match m) => '<wp:docPr id="7"',
          ),
        ),
      ),
      1,
    );
    expect(out.toString(), contains('drawing id 7 written 2 times'));
  });

  test('accepts a filled placeholder', () {
    // fillDocxData() has `logo` and `imza`: the invoice's two placeholders
    // fill, a JPEG part, its relationship and its content type are added.
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    final Uint8List filled = File(
      '${output.path}/t3_invoice_template.docx',
    ).readAsBytesSync();
    expect(readXlsxBytes(filled)['word/media/image2.jpeg'], isNotNull);
    expect(
      DocxTemplate.tagsOf(
        DocxDocument.open(filled),
      ).where((DocxTemplateTag t) => t.kind == DocxTemplateTagKind.picture),
      isEmpty,
    );
  });

  test('accepts a placeholder kept with templateValueNotPicture', () {
    // `{{firma.unvan}}` is text, `{{yok_resim}}` is missing and the tracked
    // insertion's `{{logo}}` cannot be filled: each stays, the rest fill,
    // and the filled file is the t3_pictures fixture's text.
    put('t3_pictures_template.docx', fixture('t3_pictures_template'));
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    final DocxDocument filled = DocxDocument.open(
      File('${output.path}/t3_pictures_template.docx').readAsBytesSync(),
    );
    expect(docxFullText(filled), t3PicturesText.join('\n'));
    expect(
      <String>[
        for (final DocxTemplateTag t in DocxTemplate.tagsOf(filled)) t.text,
      ],
      <String>['{{firma.unvan}}', '{{yok_resim}}', '{{logo}}'],
    );
  });

  test('reports a kept placeholder that is gone', () {
    put('t3_pictures_template.docx', fixture('t3_pictures_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceAll(' descr="{{firma.unvan}}"', ''),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        'the placeholder {{firma.unvan}} in /word/document.xml was kept but '
        'is gone',
      ),
    );
  });

  test('reports a placeholder left with data', () {
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/document.xml',
          (String xml) => xml.replaceFirst(
            '<wp:docPr id="2" name="Picture 2"/>',
            '<wp:docPr id="2" name="Picture 2" descr="{{imza}}"/>',
          ),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains('the placeholder {{imza}} in /word/document.xml was not filled'),
    );
  });

  test("reports a placeholder that does not show the data's image", () {
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) {
          // The signature shows the template's PNG again.
          final Uint8List back = rewriteDocxPart(
            saved,
            'word/_rels/document.xml.rels',
            (String xml) => xml.replaceFirst(
              'Target="media/image2.jpeg"',
              'Target="media/image1.png"',
            ),
          );
          return back;
        },
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        'the placeholder {{imza}} in /word/document.xml does not show the '
        "data's image",
      ),
    );
  });

  test('accepts filled anchored placeholders', () {
    // The floating logo of the header and the square-wrapped picture of the
    // body fill; their media and image relationships are added.
    put('t3_anchored_template.docx', fixture('t3_anchored_template'));
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    expect(
      run(out: out, err: err),
      0,
      reason: '$out$err',
    );
    final DocxDocument filled = DocxDocument.open(
      File('${output.path}/t3_anchored_template.docx').readAsBytesSync(),
    );
    expect(DocxTemplate.tagsOf(filled), isEmpty);
  });

  test(
    "reports an anchored placeholder that does not show the data's image",
    () {
      put('t3_anchored_template.docx', fixture('t3_anchored_template'));
      final StringBuffer out = StringBuffer();
      expect(
        run(
          out: out,
          // The header's logo shows the template's PNG again.
          corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
            saved,
            'word/header1.xml',
            (String xml) =>
                xml.replaceFirst(RegExp(r'r:embed="[^"]+"'), 'r:embed="rId1"'),
          ),
        ),
        1,
      );
      expect(
        out.toString(),
        contains(
          'the placeholder {{logo}} in /word/header1.xml does not show the '
          "data's image",
        ),
      );
    },
  );

  test('reports a media part changed', () {
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) {
          final Map<String, Uint8List> parts = readXlsxBytes(saved);
          return buildZip(<String, List<int>>{
            ...parts,
            'word/media/image1.png': <int>[
              ...parts['word/media/image1.png']!,
              0,
            ],
          });
        },
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        'a part outside the allowed set: word/media/image1.png: bytes differ',
      ),
    );
  });

  test('reports a content type other than png or jpeg added', () {
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          '[Content_Types].xml',
          (String xml) => xml.replaceFirst(
            '</Types>',
            '<Default Extension="gif" ContentType="image/gif"/></Types>',
          ),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains('[Content_Types].xml: Default gif added that is not a png'),
    );
  });

  test('reports a relationship gained that is not an image', () {
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/_rels/header1.xml.rels',
          (String xml) => xml.replaceFirst(
            '</Relationships>',
            '<Relationship Id="rId99" Type="http://schemas.openxmlformats.org/'
                'officeDocument/2006/relationships/hyperlink" '
                'Target="https://example.com" TargetMode="External"/>'
                '</Relationships>',
          ),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains(
        'word/_rels/header1.xml.rels: relationship rId99 gained is not an '
        'image in media/',
      ),
    );
  });

  test('accepts a section that copies a chart: each copy its own chart '
      'part, relationships part and embedded workbook', () {
    put('c3_template.docx', fixture('c3_template'));
    put('c3_charts.docx', fixture('c3_charts'));
    final StringBuffer out = StringBuffer();
    expect(run(out: out), 0, reason: '$out');
    final Map<String, Uint8List> filled = readXlsxBytes(
      File('${output.path}/c3_template.docx').readAsBytesSync(),
    );
    expect(
      filled.keys.where(
        (String k) => RegExp(r'^word/charts/chart\d+\.xml$').hasMatch(k),
      ),
      hasLength(3),
    );
  });

  test('reports a chart part added that no copied chart names', () {
    put('c3_charts.docx', fixture('c3_charts'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) =>
            buildZip(<String, List<int>>{
              ...readXlsxBytes(saved),
              'word/charts/chart9.xml': readXlsxBytes(
                saved,
              )['word/charts/chart1.xml']!,
            }),
      ),
      1,
    );
    expect(
      out.toString(),
      contains('a part outside the allowed set: word/charts/chart9.xml'),
    );
  });

  test('reports a chart part the template had that changed', () {
    put('c3_template.docx', fixture('c3_template'));
    final StringBuffer out = StringBuffer();
    expect(
      run(
        out: out,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/charts/chart1.xml',
          (String xml) => xml.replaceFirst('tr-TR', 'de-DE'),
        ),
      ),
      1,
    );
    expect(
      out.toString(),
      contains('a part outside the allowed set: word/charts/chart1.xml'),
    );
  });

  test('accepts a placeholder whose value is null, kept silently', () {
    // `logo` is null: the header's placeholder stays with its alt text and
    // no warning, and the tool accepts that; removing its alt text is
    // reported.
    put('t3_invoice_template.docx', fixture('t3_invoice_template'));
    Map<String, Object?> data() => fillDocxData()..['logo'] = null;
    final StringBuffer out = StringBuffer();
    expect(
      run(out: out, dataForTest: data),
      0,
      reason: '$out',
    );
    final DocxDocument filled = DocxDocument.open(
      File('${output.path}/t3_invoice_template.docx').readAsBytesSync(),
    );
    expect(
      <String>[
        for (final DocxTemplateTag t in DocxTemplate.tagsOf(filled))
          if (t.kind == DocxTemplateTagKind.picture) '${t.part} ${t.text}',
      ],
      <String>['/word/header1.xml {{logo}}'],
    );
    final StringBuffer gone = StringBuffer();
    expect(
      run(
        out: gone,
        dataForTest: data,
        corruptForTest: (String name, Uint8List saved) => rewriteDocxPart(
          saved,
          'word/header1.xml',
          (String xml) => xml.replaceAll(' descr="{{logo}}"', ''),
        ),
      ),
      1,
    );
    expect(
      gone.toString(),
      contains(
        'the placeholder {{logo}} in /word/header1.xml was kept but is gone',
      ),
    );
  });

  group('control placeholders', () {
    String holder(String tag, String content, {String kind = '<w:text/>'}) =>
        '<w:sdt><w:sdtPr><w:tag w:val="$tag"/>$kind</w:sdtPr>'
        '<w:sdtContent>$content</w:sdtContent></w:sdt>';
    String line(String tag, {String kind = '<w:text/>'}) =>
        templateParagraph(holder(tag, templateRun('old'), kind: kind));
    String cell(String content) => '<w:tc>$content</w:tc>';
    const String list =
        '<w:dropDownList><w:listItem w:displayText="Ödendi" w:value="odendi"/>'
        '<w:listItem w:displayText="Bekliyor" w:value="bekliyor"/>'
        '</w:dropDownList>';
    const String box =
        '<w14:checkbox xmlns:w14="http://schemas.microsoft.com/office/word/'
        '2010/wordml"><w14:checked w14:val="0"/></w14:checkbox>';

    /// Every kind, a missing name, a value a list lacks, a repeated row and a
    /// footer.
    Uint8List everyKind() => templateDocx(
      picture: true,
      body: <String>[
        line('{{firma.unvan}}'),
        holder(
          '{{musteri.ad}}',
          templateParagraph(templateRun('{{bilinmeyen}}')),
          kind: '',
        ),
        line('{{tarih}}', kind: '<w:date/>'),
        line('{{durum}}', kind: list),
        line('{{musteri.ad}}', kind: list),
        line('{{onay}}', kind: box),
        line('{{yok}}'),
        templateParagraph(
          holder('{{logo}}', inlinePictureRun(), kind: '<w:picture/>'),
        ),
        '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/></w:tblPr><w:tblGrid>'
            '<w:gridCol w:w="3000"/><w:gridCol w:w="3000"/>'
            '<w:gridCol w:w="3000"/></w:tblGrid><w:tr>'
            '${cell(templateParagraph('${templateRun('{{#gorevler}}')}${holder('{{ad}}', templateRun('old'))}'))}'
            '${cell(holder('{{durum}}', templateParagraph(templateRun('old')), kind: list))}'
            '${cell(templateParagraph('${holder('{{onay}}', templateRun('old'), kind: box)}${templateRun('{{/gorevler}}')}'))}'
            '</w:tr></w:tbl>',
        templateParagraph(templateRun('son')),
      ].join(),
      footer: line('{{firma.adres}}'),
    );

    test('the data has a value for each kind', () {
      final Map<String, Object?> data = fillDocxData();
      expect(data['durum'], 'odendi');
      expect(data['onay'], isTrue);
      expect(data['gorevler'], hasLength(2));
    });

    test('are filled: exit 0', () {
      put('controls.docx', everyKind());
      final StringBuffer out = StringBuffer();
      expect(run(out: out), 0, reason: '$out');
      final DocxDocument filled = DocxDocument.open(
        File('${output.path}/controls.docx').readAsBytesSync(),
      );
      expect(
        <String>[
          for (final DocxTemplateTag t in DocxTemplate.tagsOf(filled)) t.text,
        ],
        <String>['{{musteri.ad}}', '{{yok}}'],
      );
      expect(filled.body.contentControls, hasLength(14));
    });

    /// What the run prints when [tag] is put back on the control the fill gave
    /// the bare name, or, with [removed], when a kept tag is gone.
    String corrupted(
      String tag, {
      bool removed = false,
      String part = 'word/document.xml',
    }) {
      put('controls.docx', everyKind());
      final StringBuffer out = StringBuffer();
      final String bare =
          '<w:tag w:val="${tag.substring(2, tag.length - 2)}"/>';
      final String braces = '<w:tag w:val="$tag"/>';
      expect(
        run(
          out: out,
          corruptForTest: (String name, Uint8List saved) =>
              rewriteDocxPart(saved, part, (String xml) {
                final String from = removed ? braces : bare;
                expect(xml, contains(from));
                return xml.replaceFirst(from, removed ? bare : braces);
              }),
        ),
        1,
      );
      return out.toString();
    }

    test('reports one left that the data names', () {
      for (final String tag in <String>[
        '{{firma.unvan}}',
        '{{tarih}}',
        '{{durum}}',
        '{{onay}}',
      ]) {
        expect(corrupted(tag), contains('$tag in /word/document.xml'));
      }
    });

    test('reports one left in a repeated row', () {
      expect(
        corrupted('{{ad}}'),
        contains('{{ad}} in a section in /word/document.xml was not filled'),
      );
    });

    test('reports a picture control left', () {
      expect(
        corrupted('{{logo}}'),
        contains('the placeholder {{logo}} in /word/document.xml'),
      );
    });

    test('reports a missing one that is gone', () {
      expect(
        corrupted('{{yok}}', removed: true),
        contains('{{yok}} is missing but is gone from /word/document.xml'),
      );
    });
  });
}
