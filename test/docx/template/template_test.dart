// Tests the public `DocxTemplate` of decision 0024 (T1): fill a template
// twice, its tags, the copy it keeps of its bytes, the warnings of a fill and
// its save, the fill of a held document, and that data naming nothing gives
// every fixture back unchanged. The owner's Word files are in
// `template_owner_test.dart` (VM only). Documents are built in memory, so the
// tests run on the web as well.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:test/test.dart';

import '../../../tool/src/docx_ids.dart';
import '../../../tool/src/fill_data.dart';
import '../../../tool/src/images.dart';
import '../../../tool/src/part_compare.dart';
import '../../../tool/src/text_compare.dart' show docxFullText, docxStoriesText;
import '../../fixtures/docx_fixtures.dart';
import '../../fixtures/m4_fixtures.dart' show jpeg3x5, png4x2;
import '../../support/read_xlsx.dart';
import '../support/styles_documents.dart' show readDocxText;
import '../support/t3_documents.dart';
import '../support/template_documents.dart';

String _text(Uint8List bytes) => readDocxText(bytes).values.join('\n');

String _run(String text) => '<w:r><w:t xml:space="preserve">$text</w:t></w:r>';

Uint8List _template() => templateDocument(<String>[
  _run('Dear {{musteri.unvan}}, total {{tutar:0.00}}'),
  _run('{{#items}}{{.}}{{/items}} {{DOLDURULMAZ}}'),
]);

void main() {
  test('fill twice gives two documents with their own values', () {
    final DocxTemplate template = DocxTemplate(_template());
    final List<DocxTemplateTag> before = template.tags;
    final DocxResult a = template.fill(<String, Object?>{
      'musteri': <String, Object?>{'unvan': 'Acme'},
      'tutar': 1.5,
    });
    final DocxResult b = template.fill(<String, Object?>{
      'musteri': <String, Object?>{'unvan': 'Beta'},
      'tutar': 2,
    });
    final String ta = _text(a.bytes);
    final String tb = _text(b.bytes);
    expect(ta, contains('Dear Acme, total 1.50'));
    expect(tb, contains('Dear Beta, total 2.00'));
    expect(ta, isNot(contains('Beta')));
    expect(
      template.tags.map((DocxTemplateTag t) => t.text).toList(),
      before.map((DocxTemplateTag t) => t.text).toList(),
    );
    expect(template.tags, hasLength(before.length));
  });

  test('tags list kinds, names, formats and depth in reading order', () {
    final List<DocxTemplateTag> tags = DocxTemplate(_template()).tags;
    expect(
      tags.map((DocxTemplateTag t) => t.kind).toList(),
      <DocxTemplateTagKind>[
        DocxTemplateTagKind.value,
        DocxTemplateTagKind.value,
        DocxTemplateTagKind.section,
        DocxTemplateTagKind.current,
        DocxTemplateTagKind.sectionEnd,
        DocxTemplateTagKind.value,
      ],
    );
    expect(tags[0].name, 'musteri.unvan');
    expect(tags[1].name, 'tutar');
    expect(tags[1].format, '0.00');
    expect(tags[3].name, isNull);
    expect(tags[3].depth, 1);
    expect(tags[0].part, '/word/document.xml');
    expect(tags[0].location, 'body/p[0]');
    expect(tags[0].problem, isNull);
  });

  test('a malformed tag has the kind malformed and no name', () {
    final DocxTemplate template = DocxTemplate(
      templateDocument(<String>[_run('{{a b c')]),
    );
    final DocxTemplateTag tag = template.tags.single;
    expect(tag.kind, DocxTemplateTagKind.malformed);
    expect(tag.name, isNull);
    expect(tag.problem, isNotNull);
  });

  test('template bytes are copied', () {
    final Uint8List bytes = Uint8List.fromList(_template());
    final DocxTemplate template = DocxTemplate(bytes);
    bytes.fillRange(0, bytes.length, 0);
    final DocxResult result = template.fill(<String, Object?>{
      'musteri': <String, Object?>{'unvan': 'Acme'},
    });
    expect(_text(result.bytes), contains('Dear Acme'));
  });

  test('data naming nothing gives every fixture back', () {
    for (final fixture in docxFixtures()) {
      final Uint8List bytes = fixture.build().bytes;
      final DocxResult result = DocxTemplate(bytes).fill(<String, Object?>{});
      expect(
        comparePackages(bytes, result.bytes),
        isEmpty,
        reason: fixture.name,
      );
    }
  });

  test('t1_values: the fixed data fills the split, formatted, coloured, '
      'header, footer and table tags, and leaves {{yok}}', () {
    final DocxFixture fixture = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't1_values',
    );
    final DocxResult result = fixture.build();
    final DocxDocument doc = DocxDocument.open(result.bytes);
    final String text = docxFullText(doc);
    expect(text, fixture.expectedText);
    expect(text, contains('Firma: Acme A.Ş.'));
    expect(text, contains('Tarih: 14.11.2026'));
    expect(text, contains('Tutar: 1.234,56 ₺'));
    expect(text, contains('14.11.2026\t1.234,56 ₺'));
    expect(text, contains('Eksik: {{yok}}'));
    expect(text, isNot(contains('{{firma')));
    expect(docxStoriesText(doc), fixture.headerFooterText);
    expect(
      result.warnings.map((DocxWarning w) => (w.code, w.detail)).toList(),
      <(DocxWarningCode, String?)>[
        (DocxWarningCode.templateValueMissing, '{{yok}}'),
      ],
    );
    // The first brace's bold run keeps the filled value; the coloured tag
    // keeps its colour.
    final List<DocxParagraph> paragraphs = doc.body.blocks
        .whereType<DocxParagraph>()
        .toList();
    final DocxRun firma = paragraphs[0].inlines.whereType<DocxRun>().firstWhere(
      (DocxRun r) => r.text.contains('Acme'),
    );
    expect(firma.properties.bold, isTrue);
    final DocxRun musteri = paragraphs[4].inlines
        .whereType<DocxRun>()
        .firstWhere((DocxRun r) => r.text.contains('Ayşe'));
    expect(musteri.properties.color, DocxColor.rgb('C00000'));
  });

  test('t1_template lists its tags; t1_merge_fields fills every field', () {
    DocxFixture fixture(String name) =>
        docxFixtures().singleWhere((DocxFixture f) => f.name == name);
    final DocxTemplate template = DocxTemplate(
      fixture('t1_template').build().bytes,
    );
    expect(
      template.tags.map((DocxTemplateTag t) => (t.name, t.part)).toList(),
      <(String?, String)>[
        ('firma.unvan', '/word/document.xml'),
        ('firma.adres', '/word/document.xml'),
        ('tarih', '/word/document.xml'),
        ('tutar', '/word/document.xml'),
        ('musteri.ad', '/word/document.xml'),
        ('miktar', '/word/document.xml'),
        ('firma.unvan', '/word/document.xml'),
        ('musteri.ad', '/word/document.xml'),
        ('tarih', '/word/document.xml'),
        ('tutar', '/word/document.xml'),
        ('miktar', '/word/document.xml'),
        ('firma.adres', '/word/document.xml'),
        ('yok', '/word/document.xml'),
        ('firma.unvan', '/word/header1.xml'),
        ('tarih', '/word/footer1.xml'),
      ],
    );
    expect(
      template.tags.every((DocxTemplateTag t) => t.problem == null),
      isTrue,
    );
    final DocxFixture merge = fixture('t1_merge_fields');
    final DocxResult filled = merge.build();
    expect(filled.warnings, isEmpty);
    final DocxDocument doc = DocxDocument.open(filled.bytes);
    expect(docxFullText(doc), merge.expectedText);
    expect(DocxTemplate.tagsOf(doc), isEmpty);
  });

  test('t2_values: the invoice repeats its lines, shows paid, lists notes', () {
    final DocxFixture fixture = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't2_values',
    );
    final DocxResult result = fixture.build();
    final DocxDocument doc = DocxDocument.open(result.bytes);
    expect(docxFullText(doc), fixture.expectedText);
    expect(docxStoriesText(doc), fixture.headerFooterText);
    expect(
      result.warnings.map((DocxWarning w) => (w.code, w.detail)).toList(),
      unorderedEquals(<(DocxWarningCode, String?)>[
        (DocxWarningCode.templateValueMissing, '{{#yok}}'),
        (DocxWarningCode.templateRepeatDroppedAnnotation, '{{#kalemler}}'),
        (DocxWarningCode.templateRemovalDroppedAnnotation, '{{#iskonto}}'),
      ]),
    );
    final String xml = utf8.decode(
      readXlsxBytes(result.bytes)['word/document.xml']!,
    );
    expect(RegExp('w:name="kalem"').allMatches(xml), hasLength(1));
    expect(xml, isNot(contains('iskonto_aralik')));
    // The header row stays a header row.
    final DocxTable table = doc.body.blocks.whereType<DocxTable>().single;
    expect(table.rows.first.properties.repeatAsHeader, isTrue);
    expect(table.rows, hasLength(5));
  });

  test('t2_empty: no lines, unpaid, discount shown', () {
    final DocxFixture fixture = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't2_empty',
    );
    final DocxResult result = fixture.build();
    final DocxDocument doc = DocxDocument.open(result.bytes);
    expect(docxFullText(doc), fixture.expectedText);
    expect(docxStoriesText(doc), fixture.headerFooterText);
    expect(
      result.warnings.map((DocxWarning w) => (w.code, w.detail)).toList(),
      unorderedEquals(<(DocxWarningCode, String?)>[
        (DocxWarningCode.templateValueMissing, '{{#yok}}'),
        (DocxWarningCode.templateRemovalDroppedAnnotation, '{{^iskonto}}'),
      ]),
    );
  });

  test('t2_nested gives t2NestedText', () {
    final DocxFixture fixture = docxFixtures().singleWhere(
      (DocxFixture f) => f.name == 't2_nested',
    );
    final DocxResult result = fixture.build();
    final DocxDocument doc = DocxDocument.open(result.bytes);
    expect(docxFullText(doc), t2NestedText.join('\n'));
    expect(
      result.warnings.map((DocxWarning w) => (w.code, w.detail)).toList(),
      <(DocxWarningCode, String?)>[
        (DocxWarningCode.templateRepeatDroppedAnnotation, '{{#gruplar}}'),
      ],
    );
    final String xml = utf8.decode(
      readXlsxBytes(result.bytes)['word/document.xml']!,
    );
    // The comment stays with the first group; each group has its picture,
    // its insertion and its content control, with ids of their own.
    expect(RegExp('<w:commentReference').allMatches(xml), hasLength(1));
    expect(RegExp('<w:commentRangeStart').allMatches(xml), hasLength(1));
    List<String> ids(String pattern) => <String>[
      for (final Match m in RegExp(pattern).allMatches(xml)) m[1]!,
    ];
    expect(ids(r'<wp:docPr id="(\d+)"'), hasLength(2));
    expect(ids(r'<wp:docPr id="(\d+)"').toSet(), hasLength(2));
    expect(ids(r'<w:ins w:id="(-?\d+)"').toSet(), hasLength(2));
    expect(ids(r'<w:id w:val="(-?\d+)"').toSet(), hasLength(2));
  });

  test('t2 templates list their sections with no problem', () {
    for (final String name in <String>['t2_template', 't2_nested_template']) {
      final DocxTemplate template = DocxTemplate(
        docxFixtures()
            .singleWhere((DocxFixture f) => f.name == name)
            .build()
            .bytes,
      );
      final List<DocxTemplateTag> tags = template.tags;
      expect(
        tags.where((DocxTemplateTag t) => t.problem != null),
        isEmpty,
        reason: name,
      );
      expect(
        tags.where(
          (DocxTemplateTag t) => t.kind == DocxTemplateTagKind.section,
        ),
        isNotEmpty,
      );
    }
    final List<DocxTemplateTag> nested = DocxTemplate(t2NestedTemplate()).tags;
    expect(
      nested.firstWhere((DocxTemplateTag t) => t.text == '{{#acil}}').depth,
      2,
    );
    expect(
      nested.firstWhere((DocxTemplateTag t) => t.text == '{{baslik}}').depth,
      1,
    );
  });

  test('fill warnings are the fill\'s, then the save\'s', () {
    final DocxTemplate template = DocxTemplate(
      templateDocument(<String>[_run('{{yok}} {{var}}')]),
    );
    final DocxResult result = template.fill(<String, Object?>{
      'var': 'a\u0001b',
    });
    expect(
      result.warnings.map((DocxWarning w) => w.code).toList(),
      <DocxWarningCode>[
        DocxWarningCode.templateValueMissing,
        DocxWarningCode.invalidCharactersRemoved,
      ],
    );
  });

  test('options: locale and removeMissing', () {
    final DocxTemplate template = DocxTemplate(
      templateDocument(<String>[_run('[{{yok}}] {{n:#,##0.00}}')]),
    );
    final DocxResult result = template.fill(
      <String, Object?>{'n': FormatDecimal('1234.56')},
      options: const DocxTemplateOptions(
        locale: FormatLocale.trTR,
        removeMissing: true,
      ),
    );
    expect(_text(result.bytes), contains('[] 1.234,56'));
  });

  test('an unreadable file throws DocxReadException', () {
    expect(() => DocxTemplate(Uint8List(0)), throwsA(isA<DocxReadException>()));
  });

  test('a header that cannot be read throws and changes nothing', () {
    final Uint8List bytes = templateWithHeader(
      headerInline: '<w:r><w:t>{{a}}</w:r>',
      bodyInline: _run('{{a}}'),
    );
    final DocxDocument document = DocxDocument.open(bytes);
    expect(
      () => DocxTemplate.fillDocument(document, <String, Object?>{'a': 'A'}),
      throwsA(isA<DocxReadException>()),
    );
    final DocxParagraph p = document.body.blocks.first as DocxParagraph;
    expect(p.text, '{{a}}');
    expect(() => DocxTemplate(bytes), throwsA(isA<DocxReadException>()));
  });

  test('tags cannot be modified', () {
    final DocxTemplate template = DocxTemplate(_template());
    final DocxTemplateTag first = template.tags.first;
    expect(() => template.tags[0] = first, throwsUnsupportedError);
    final List<DocxTemplateTag> held = DocxTemplate.tagsOf(
      DocxDocument.open(_template()),
    );
    expect(() => held[0] = held[1], throwsUnsupportedError);
  });

  test('fillDocument fills in place and the document still edits', () {
    final DocxDocument document = DocxDocument.open(_template());
    final List<DocxWarning> warnings = DocxTemplate.fillDocument(
      document,
      <String, Object?>{
        'musteri': <String, Object?>{'unvan': 'Acme'},
      },
    );
    expect(
      warnings.map((DocxWarning w) => w.code),
      contains(DocxWarningCode.templateValueMissing),
    );
    expect(DocxTemplate.tagsOf(document), isNotEmpty);
    document.body.addParagraph('x');
    final String text = _text(document.save().bytes);
    expect(text, contains('Dear Acme'));
    expect(text, contains('x'));
  });

  test('options carry three limits with high defaults', () {
    const DocxTemplateOptions options = DocxTemplateOptions();
    expect(options.maxCopies, 100000);
    expect(options.maxSectionDepth, 32);
    expect(options.maxTags, 1000000);
    const DocxTemplateOptions set = DocxTemplateOptions(
      maxCopies: 1,
      maxSectionDepth: 2,
      maxTags: 3,
    );
    expect(set.maxCopies, 1);
    expect(set.maxSectionDepth, 2);
    expect(set.maxTags, 3);
  });

  test('a limit below 1 throws before anything changes', () {
    for (final DocxTemplateOptions options in <DocxTemplateOptions>[
      const DocxTemplateOptions(maxCopies: 0),
      const DocxTemplateOptions(maxSectionDepth: 0),
      const DocxTemplateOptions(maxTags: -1),
    ]) {
      final DocxDocument document = DocxDocument.open(_template());
      expect(
        () => DocxTemplate.fillDocument(document, <String, Object?>{
          'tutar': 1,
        }, options: options),
        throwsArgumentError,
      );
      expect(changeLogOf(document).hasChanges, isFalse);
      expect(
        () => DocxTemplate(
          _template(),
        ).fill(<String, Object?>{}, options: options),
        throwsArgumentError,
      );
    }
  });

  group('T3 proof', () {
    const DocxTemplateOptions trTR = DocxTemplateOptions(
      locale: FormatLocale.trTR,
    );

    List<(DocxWarningCode, String?)> warningsOf(DocxResult result) =>
        <(DocxWarningCode, String?)>[
          for (final DocxWarning w in result.warnings) (w.code, w.detail),
        ];

    test('the striped logo is a 240 by 80 PNG, the same every time', () {
      final Uint8List png = stripedPng();
      expect(png.sublist(0, 8), <int>[137, 80, 78, 71, 13, 10, 26, 10]);
      final ByteData data = ByteData.sublistView(png);
      expect(data.getUint32(16), 240);
      expect(data.getUint32(20), 80);
      expect(stripedPng(), png);
    });

    test('t3_invoice: fixed data fills the whole invoice', () {
      final DocxResult result = DocxTemplate(
        t3InvoiceTemplate(),
      ).fill(fillDocxInvoiceData(), options: trTR);
      final DocxDocument doc = DocxDocument.open(result.bytes);
      expect(docxFullText(doc), t3InvoiceText.join('\n'));
      expect(docxStoriesText(doc), t3InvoiceStories.join('\n'));
      expect(warningsOf(result), t3InvoiceWarnings);
      // The line table keeps its header row, one row per line, then the
      // three totals rows.
      final DocxTable table = doc.body.blocks.whereType<DocxTable>().single;
      expect(table.rows.first.properties.repeatAsHeader, isTrue);
      expect(table.rows, hasLength(1 + 12 + 3));
      // The comment on the invoice number stays with its range and
      // reference; the placeholders show the data's images.
      final Map<String, Uint8List> parts = readXlsxBytes(result.bytes);
      final String main = utf8.decode(parts['word/document.xml']!);
      expect(RegExp('<w:commentRangeStart').allMatches(main), hasLength(1));
      expect(RegExp('<w:commentReference').allMatches(main), hasLength(1));
      expect(main, isNot(contains('{{imza}}')));
      expect(utf8.decode(parts['word/header1.xml']!), isNot(contains('{{')));
      final DocxPicture imza = _picturesOf(doc.body.blocks).single;
      expect(imza.image!.bytes, jpeg3x5);
      // Stretched: the 3 by 1.2 cm box as it is.
      expect(imza.widthPt, closeTo(3 * 360000 / 12700, 1e-9));
      expect(imza.heightPt, closeTo(432000 / 12700, 1e-9));
      final DocxPicture logo = _picturesOf(
        doc.sections.single.header.blocks,
      ).single;
      // The data's red logo, not the template's blue one.
      expect(logo.image!.bytes, stripedPng(240, 80, 0xB22222));
      expect(logo.image!.bytes, isNot(stripedPng()));
      // Its ratio kept in the 4 by 1.5 cm box: 4 cm wide, a third as high.
      expect(logo.widthPt, closeTo(4 * 360000 / 12700, 1e-9));
      expect(logo.heightPt, closeTo(480000 / 12700, 1e-9));
      // The template's image stays; the logo and the signature each get a
      // media part of their own.
      expect(
        parts.keys.where((String k) => k.startsWith('word/media/')),
        unorderedEquals(<String>[
          'word/media/image1.png',
          'word/media/image2.jpeg',
          'word/media/image3.png',
        ]),
      );
      expect(parts['word/media/image1.png'], stripedPng());
    });

    test('t3_contract: fixed data fills the whole contract', () {
      final DocxResult result = DocxTemplate(
        t3ContractTemplate(),
      ).fill(fillDocxContractData(), options: trTR);
      final DocxDocument doc = DocxDocument.open(result.bytes);
      expect(docxFullText(doc), t3ContractText.join('\n'));
      expect(docxStoriesText(doc), t3ContractStories.join('\n'));
      expect(warningsOf(result), t3ContractWarnings);
      // Each clause's heading keeps the Heading2 style.
      final List<DocxParagraph> headings = <DocxParagraph>[
        for (final DocxBlock b in doc.body.blocks)
          if (b is DocxParagraph && b.style == 'Heading2') b,
      ];
      expect(headings, hasLength(5 + 1));
      final String main = utf8.decode(
        readXlsxBytes(result.bytes)['word/document.xml']!,
      );
      expect(main, contains('w:name="gizlilik"'));
      expect(RegExp('<w:ins ').allMatches(main), hasLength(1));
      // The signatures, named by `name`, show the data's images and are
      // renamed `Picture <id>`.
      expect(main, isNot(contains('{{imza')));
      expect(main, contains('name="Picture 3"'));
      expect(main, contains('name="Picture 4"'));
      final List<DocxPicture> signatures = _picturesOf(doc.body.blocks);
      expect(signatures, hasLength(2));
      expect(signatures[0].image!.bytes, jpeg3x5);
      expect(signatures[1].image!.bytes, stripedPng(160, 60));
      expect(main, isNot(contains('MERGEFIELD')));
    });

    test('t3_pictures: every kind of placeholder and picture value', () {
      final Uint8List template = t3PicturesTemplate();
      final DocxResult result = DocxTemplate(
        template,
      ).fill(fillDocxData(), options: trTR);
      final DocxDocument doc = DocxDocument.open(result.bytes);
      expect(docxFullText(doc), t3PicturesText.join('\n'));
      expect(docxStoriesText(doc), t3PicturesStories.join('\n'));
      expect(warningsOf(result), t3PicturesWarnings);
      final Map<String, Object?> data = fillDocxData();
      Uint8List image(Object? v) => switch (v) {
        DocxTemplatePicture() => v.image.bytes,
        OfficeImage() => v.bytes,
        _ => throw StateError('$v'),
      };
      final List<DocxPicture> pictures = _picturesOf(doc.body.blocks);
      final List<Map<String, Object?>> products = <Map<String, Object?>>[
        for (final Object? p in data['urunler']! as List<Object?>)
          p! as Map<String, Object?>,
      ];
      // Reading order: by name, wide, tall, cropped, SVG, the cell, three
      // products, the two text tags, then the two kept placeholders; the
      // tracked insertion's picture is opaque content, not a picture.
      expect(pictures, hasLength(13));
      final Uint8List logo = image(data['logo']);
      expect(pictures[0].image!.bytes, logo);
      expect(pictures[0].name, 'Picture 2');
      const double cm = 360000 / 12700;
      void sized(DocxPicture p, double w, double h, String what) {
        expect(p.widthPt, closeTo(w, 1e-6), reason: what);
        expect(p.heightPt, closeTo(h, 1e-6), reason: what);
      }

      sized(pictures[0], 4 * cm, 4 * cm / 3, 'by name');
      expect(pictures[1].image!.bytes, image(data['genis']));
      sized(pictures[1], 3 * cm, cm, 'wide');
      expect(pictures[2].image!.bytes, image(data['uzun']));
      sized(pictures[2], cm, 3 * cm, 'tall');
      expect(pictures[3].image!.bytes, logo);
      expect(pictures[4].image!.bytes, logo);
      expect(pictures[5].image!.bytes, jpeg3x5);
      sized(pictures[5], 4 * cm, cm, 'stretched');
      for (int i = 0; i < 3; i++) {
        expect(
          pictures[6 + i].image!.bytes,
          image(products[i]['resim']),
          reason: 'product $i',
        );
      }
      expect(pictures[9].image!.bytes, png4x2);
      sized(pictures[9], 60, 30, 'sized text tag');
      expect(pictures[10].image!.bytes, image(data['simge']));
      sized(pictures[10], 36, 12, 'text tag of a bare image');
      // The text value, the missing name and the tracked insertion keep the
      // template's image and alt text.
      expect(pictures[11].description, '{{firma.unvan}}');
      expect(pictures[12].description, '{{yok_resim}}');
      for (final DocxPicture kept in pictures.skip(11).take(2)) {
        expect(kept.image!.bytes, stripedPng());
      }
      expect(
        _picturesOf(doc.sections.single.header.blocks).single.image!.bytes,
        logo,
      );
      final Map<String, Uint8List> parts = readXlsxBytes(result.bytes);
      final String main = utf8.decode(parts['word/document.xml']!);
      // The crop stays; the SVG extension goes, its image part stays.
      expect(
        main,
        contains('<a:srcRect l="10000" t="5000" r="10000" b="5000"/>'),
      );
      expect(main, isNot(contains('svgBlip')));
      expect(main, isNot(contains('{{resim}}')));
      // One media part per distinct image: the template's PNG, which
      // Sandalye's equal picture shares, the SVG, and eight new ones.
      expect(
        parts.keys.where((String k) => k.startsWith('word/media/')),
        unorderedEquals(<String>[
          'word/media/image1.png',
          'word/media/image2.svg',
          for (int i = 3; i <= 10; i++)
            'word/media/image$i.${i == 6 ? 'jpeg' : 'png'}',
        ]),
      );
      expect(parts['word/media/image1.png'], stripedPng());
      expect(image(products[1]['resim']), stripedPng());
      expect(parts['word/media/image2.svg'], isNotNull);
      // Only the tracked insertion's drawing keeps `{{logo}}`, in its
      // `wp:docPr` and its `pic:cNvPr`.
      expect(RegExp(r'descr="\{\{logo\}\}"').allMatches(main), hasLength(2));
      expect(duplicateIds(result.bytes), isEmpty);
      expect(
        utf8.decode(parts['[Content_Types].xml']!),
        contains('<Default Extension="jpeg" ContentType="image/jpeg"/>'),
      );
      expect(
        comparePackages(
          template,
          DocxTemplate(template).fill(const <String, Object?>{}).bytes,
        ),
        isEmpty,
      );
    });

    test('t3_anchored: floating placeholders show the data at their '
        'top-left', () {
      final Uint8List template = t3AnchoredTemplate();
      final DocxResult result = DocxTemplate(
        template,
      ).fill(fillDocxData(), options: trTR);
      expect(result.warnings, isEmpty);
      final DocxDocument doc = DocxDocument.open(result.bytes);
      expect(docxFullText(doc), t3AnchoredText.join('\n'));
      expect(docxStoriesText(doc), t3AnchoredStories.join('\n'));
      final Map<String, Object?> data = fillDocxData();
      final Map<String, Uint8List> before = readXlsxBytes(template);
      final Map<String, Uint8List> after = readXlsxBytes(result.bytes);
      String anchorOf(Map<String, Uint8List> parts, String part) => RegExp(
        r'<wp:anchor\b[\s\S]*?</wp:anchor>',
      ).firstMatch(utf8.decode(parts['word/$part']!))!.group(0)!;
      Uint8List shown(String part) {
        final String embed = RegExp(
          r'r:embed="([^"]+)"',
        ).firstMatch(anchorOf(after, part))!.group(1)!;
        final String rels = utf8.decode(after['word/_rels/$part.rels']!);
        final String target = RegExp(
          '<Relationship [^>]*Id="$embed"[^>]*Target="([^"]+)"',
        ).firstMatch(rels)!.group(1)!;
        return after['word/$target']!;
      }

      for (final (String part, Object? value, String extent)
          in <(String, Object?, String)>[
            // The logo, 3:1, in a 4 by 1.5 cm box: 4 by 4/3 cm.
            (
              'header1.xml',
              data['logo'],
              '<wp:extent cx="1440000" cy="480000"/>',
            ),
            // The wide image, 3:1, in a 3 cm square: 3 by 1 cm.
            (
              'document.xml',
              data['genis'],
              '<wp:extent cx="1080000" cy="360000"/>',
            ),
          ]) {
        final String was = anchorOf(before, part);
        final String now = anchorOf(after, part);
        final String position = RegExp(
          r'<wp:simplePos[\s\S]*</wp:positionV>',
        ).firstMatch(was)!.group(0)!;
        expect(now, contains(position), reason: part);
        expect(now, contains(extent), reason: part);
        expect(now, isNot(contains('descr=')), reason: part);
        expect(
          shown(part),
          (value! as DocxTemplatePicture).image.bytes,
          reason: part,
        );
      }
      expect(anchorOf(after, 'document.xml'), contains('<wp:wrapSquare '));
      expect(anchorOf(after, 'header1.xml'), contains('<wp:wrapNone/>'));
      expect(DocxTemplate(result.bytes).tags, isEmpty);
      expect(duplicateIds(result.bytes), isEmpty);
      // The template's image stays.
      expect(after['word/media/image1.png'], stripedPng());
    });

    test('t3_removed_comment: a removed section takes its comment\'s range '
        'and reference', () {
      final DocxResult result = DocxTemplate(
        t3RemovedCommentTemplate(),
      ).fill(<String, Object?>{'ek': false}, options: trTR);
      expect(result.warnings, isEmpty);
      final Map<String, Uint8List> parts = readXlsxBytes(result.bytes);
      final String main = utf8.decode(parts['word/document.xml']!);
      expect(main, isNot(contains('w:commentRangeStart')));
      expect(main, isNot(contains('w:commentRangeEnd')));
      expect(main, isNot(contains('w:commentReference')));
      expect(
        utf8.decode(parts['word/comments.xml']!),
        contains('<w:comment w:id="0"'),
      );
      expect(
        docxFullText(DocxDocument.open(result.bytes)),
        t3RemovedCommentText.join('\n'),
      );
    });

    test('the T3 templates give themselves back with data naming nothing', () {
      for (final (String name, Uint8List bytes) in <(String, Uint8List)>[
        ('t3_invoice', t3InvoiceTemplate()),
        ('t3_contract', t3ContractTemplate()),
        ('t3_removed_comment', t3RemovedCommentTemplate()),
        ('t3_anchored', t3AnchoredTemplate()),
      ]) {
        final DocxResult result = DocxTemplate(
          bytes,
        ).fill(<String, Object?>{}, options: trTR);
        expect(comparePackages(bytes, result.bytes), isEmpty, reason: name);
      }
    });

    test('the T3 templates list their tags with no problem', () {
      for (final Uint8List bytes in <Uint8List>[
        t3InvoiceTemplate(),
        t3ContractTemplate(),
        t3RemovedCommentTemplate(),
      ]) {
        expect(
          DocxTemplate(
            bytes,
          ).tags.where((DocxTemplateTag t) => t.problem != null),
          isEmpty,
        );
      }
    });

    test('fillDocxInvoiceLines totals its lines in whole hundredths', () {
      final Map<String, Object?> data = fillDocxInvoiceLines(1000);
      expect(data['kalemler'], hasLength(1000));
      int cents(Object? v) =>
          int.parse((v! as FormatDecimal).digits.replaceAll('.', ''));
      int sum = 0;
      for (final Object? line in data['kalemler']! as List<Object?>) {
        sum += cents((line! as Map<String, Object?>)['tutar']);
      }
      expect(cents(data['ara_toplam']), sum);
      expect(
        cents(data['genel_toplam']),
        cents(data['ara_toplam']) + cents(data['kdv']),
      );
    });
  });
}

/// The pictures of [blocks] in reading order: in runs, hyperlinks and
/// table cells.
List<DocxPicture> _picturesOf(List<DocxBlock> blocks) {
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

  void walk(List<DocxBlock> list) {
    for (final DocxBlock block in list) {
      if (block is DocxParagraph) {
        inlines(block.inlines);
      } else if (block is DocxTable) {
        for (final DocxTableRow row in block.rows) {
          for (final DocxTableCell cell in row.cells) {
            walk(cell.blocks);
          }
        }
      }
    }
  }

  walk(blocks);
  return out;
}
