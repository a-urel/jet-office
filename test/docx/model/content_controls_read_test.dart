// Tests reading content controls: a `w:sdt` where a block or an inline stands
// reads typed when its children are the ones the schema orders, else stays
// opaque; its content is read by the rules of what is around it and written
// back as read; it is one block or one inline and changes no text but a
// table cell's; and to a field around it it is what the opaque inline was.
// They build documents in memory, so they run on the web as well;
// `owner_files_test.dart` reads the owner's Word files.
import 'dart:convert';
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, editsOf;
import 'package:jet_office/src/docx/model/blocks.dart' show maxTableNesting;
import 'package:jet_office/src/docx/story_reader.dart';
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart';
import 'package:jet_office/src/xml/xml_pull_reader.dart';
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../../support/read_xlsx.dart';
import '../support/docx_builder.dart';

const String _decls =
    'xmlns:w="${Ns.w}" xmlns:r="${Ns.rel}" xmlns:w14="${Ns.w14}" '
    'xmlns:w15="${Ns.w15}" xmlns:mc="${Ns.mc}" mc:Ignorable="w14 w15"';

String _main(String body) =>
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<w:document $_decls><w:body>$body</w:body></w:document>';

/// A package whose body holds [body], with the main part's relationships
/// [rels] and the other [parts], a header and a footer part typed as Word
/// types them.
Uint8List _docx(
  String body, {
  String rels = '',
  Map<String, String> parts = const <String, String>{},
}) => buildDocx(
  document: _main(body),
  extra: <String, List<int>>{
    '[Content_Types].xml': utf8.encode(
      '<Types xmlns="$contentTypesNs">'
      '<Default Extension="rels" ContentType="${ContentType.relationships}"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="${ContentType.wmlDocument}"/>'
      '<Override PartName="/word/header1.xml" '
      'ContentType="${ContentType.wmlHeader}"/>'
      '<Override PartName="/word/footer1.xml" '
      'ContentType="${ContentType.wmlFooter}"/></Types>',
    ),
    'word/_rels/document.xml.rels': utf8.encode(
      '<Relationships xmlns="$packageRelsNs">$rels</Relationships>',
    ),
    for (final MapEntry<String, String> e in parts.entries)
      e.key: utf8.encode(e.value),
  },
);

String _r(String text) => '<w:r><w:t>$text</w:t></w:r>';
String _p(String inlines) => '<w:p>$inlines</w:p>';

/// A control of [content] with the `w:sdtPr` children [pr].
String _sdt(String content, {String pr = ''}) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

String _tag(String tag) => '<w:tag w:val="$tag"/>';

const String _begin = '<w:r><w:fldChar w:fldCharType="begin"/></w:r>';
const String _separate = '<w:r><w:fldChar w:fldCharType="separate"/></w:r>';
const String _end = '<w:r><w:fldChar w:fldCharType="end"/></w:r>';

String _instr(String text) =>
    '<w:r><w:instrText xml:space="preserve">$text</w:instrText></w:r>';

String _page(String result) =>
    '$_begin${_instr(' PAGE ')}$_separate${_r(result)}$_end';

DocxParagraph _first(DocxDocument doc) =>
    doc.body.blocks.whereType<DocxParagraph>().first;

String _saved(DocxDocument doc, [String name = 'word/document.xml']) =>
    utf8.decode(readXlsxBytes(Uint8List.fromList(doc.save().bytes))[name]!);

/// The classes of [items], for a short picture of a list.
List<String> _kinds(Iterable<Object> items) => <String>[
  for (final Object o in items) o.runtimeType.toString(),
];

void main() {
  group('a control', () {
    test('is one block and one inline; the paragraph\'s text is unchanged', () {
      final Uint8List input = _docx(
        '${_p('${_r('a')}${_sdt('${_r('b')}${_r('c')}', pr: _tag('in'))}'
        '${_r('d')}')}'
        '${_sdt('${_p(_r('e'))}${_p(_r('f'))}', pr: _tag('out'))}'
        '${_p(_r('g'))}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      expect(_kinds(doc.body.blocks), <String>[
        'DocxParagraph',
        'DocxBlockContentControl',
        'DocxParagraph',
      ]);
      final DocxParagraph p = _first(doc);
      expect(_kinds(p.inlines), <String>[
        'DocxRun',
        'DocxInlineContentControl',
        'DocxRun',
      ]);
      expect(p.text, 'abcd');
      final DocxInlineContentControl inline =
          p.inlines[1] as DocxInlineContentControl;
      expect(inline.tag, 'in');
      expect(inline.text, 'bc');
      expect(inline.inlines, hasLength(2));
      expect(() => inline.inlines.add(DocxRun()), throwsUnsupportedError);
      final DocxBlockContentControl block =
          doc.body.blocks[1] as DocxBlockContentControl;
      expect(block.tag, 'out');
      expect(block.text, 'e\nf');
      expect(block.blocks, hasLength(2));
      expect(() => block.blocks.clear(), throwsUnsupportedError);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('answers its properties', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          _p(
            _sdt(
              _r('Click'),
              pr:
                  '<w:alias w:val="Customer"/>${_tag('cust')}'
                  '<w:id w:val="-460735357"/><w:lock w:val="sdtLocked"/>'
                  '<w:showingPlcHdr/><w:dataBinding w:xpath="/a" '
                  'w:storeItemID="{0}"/><w:text/>',
            ),
          ),
        ),
      );
      final DocxContentControl c =
          _first(doc).inlines.single as DocxContentControl;
      expect(c.type, DocxContentControlType.plainText);
      expect(c.title, 'Customer');
      expect(c.tag, 'cust');
      expect(c.id, -460735357);
      expect(c.lock, DocxContentControlLock.control);
      expect(c.isShowingPlaceholder, isTrue);
      expect(c.isBound, isTrue);
      expect(c.text, 'Click');
      expect(c.items, isEmpty);
      expect(c.isChecked, isNull);
      expect(c.date, isNull);
    });

    test('has no w:sdtPr, or an empty w:sdtContent', () {
      final Uint8List input = _docx(
        '${_p('<w:sdt><w:sdtContent>${_r('a')}</w:sdtContent></w:sdt>'
        '<w:sdt><w:sdtPr/><w:sdtContent/></w:sdt>')}'
        '<w:sdt><w:sdtContent/></w:sdt>${_p('')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      final List<DocxContentControl> all = doc.body.contentControls.toList();
      expect(all, hasLength(3));
      expect(all[0].type, DocxContentControlType.richText);
      expect(<String>[for (final c in all) c.text], <String>['a', '', '']);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });
  });

  group('a w:sdt stays opaque', () {
    const String content = '<w:sdtContent><w:p/></w:sdtContent>';
    for (final (String name, String inner) in <(String, String)>[
      ('a w:sdt with two w:sdtContent stays opaque', '$content$content'),
      ('a w:sdt without w:sdtContent stays opaque', '<w:sdtPr/>'),
      ('a w:sdt with two w:sdtPr stays opaque', '<w:sdtPr/><w:sdtPr/>$content'),
      ('a w:sdt with w:sdtPr last stays opaque', '$content<w:sdtPr/>'),
      (
        'a w:sdt with w:sdtEndPr first stays opaque',
        '<w:sdtEndPr/><w:sdtPr/>$content',
      ),
      (
        'a w:sdt with two w:sdtEndPr stays opaque',
        '<w:sdtEndPr/><w:sdtEndPr/>$content',
      ),
      (
        'a w:sdt with a child of another name stays opaque',
        '<w:sdtPr/><w:x/>$content',
      ),
    ]) {
      test(name, () {
        final Uint8List input = _docx(
          '<w:sdt>$inner</w:sdt>'
          '${_p('<w:sdt>${inner.replaceAll('<w:p/>', _r('t'))}</w:sdt>')}',
        );
        final DocxDocument doc = DocxDocument.open(input);
        final DocxBlock block = doc.body.blocks.first;
        expect(block, isA<DocxOpaqueBlock>());
        expect((block as DocxOpaqueBlock).localName, 'sdt');
        final DocxInline inline = _first(doc).inlines.single;
        expect(inline, isA<DocxOpaqueInline>());
        expect(
          inline.text,
          't' * '<w:sdtContent>'.allMatches(inner).length,
          reason: 'the visible text is the paragraph\'s as before',
        );
        expect(doc.body.contentControls, isEmpty);
        expect(comparePackages(input, doc.save().bytes), isEmpty);
      });
    }

    test('around a row, around a cell and in a w:ins', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          '<w:tbl>${_sdt('<w:tr><w:tc>${_p(_r('a'))}</w:tc></w:tr>')}'
          '<w:tr>${_sdt('<w:tc>${_p(_r('b'))}</w:tc>')}</w:tr></w:tbl>'
          '${_p('<w:ins>${_sdt(_r('c'))}</w:ins>')}',
        ),
      );
      expect(doc.body.contentControls, isEmpty);
      expect((doc.body.blocks.first as DocxTable).rows.single.cells, isEmpty);
      expect(_first(doc).inlines.single, isA<DocxOpaqueInline>());
    });

    test('when nested in a typed one, and the one around is typed', () {
      final Uint8List input = _docx(
        _p(_sdt('${_r('a')}<w:sdt>${_r('x')}</w:sdt>${_sdt(_r('b'))}')),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxInlineContentControl c =
          _first(doc).inlines.single as DocxInlineContentControl;
      expect(_kinds(c.inlines), <String>[
        'DocxRun',
        'DocxOpaqueInline',
        'DocxInlineContentControl',
      ]);
      expect(doc.body.contentControls, hasLength(2));
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });
  });

  group('nesting', () {
    test('a control in a hyperlink and a hyperlink in a control', () {
      final Uint8List input = _docx(
        '${_p('<w:hyperlink w:anchor="a">${_r('x')}${_sdt(_r('y'))}'
        '</w:hyperlink>')}'
        '${_p(_sdt('<w:hyperlink w:anchor="b">${_r('z')}</w:hyperlink>'))}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxHyperlink link = _first(doc).inlines.single as DocxHyperlink;
      expect((link.inlines[1] as DocxInlineContentControl).text, 'y');
      expect(link.text, 'xy');
      final DocxInlineContentControl control =
          (doc.body.blocks[1] as DocxParagraph).inlines.single
              as DocxInlineContentControl;
      expect((control.inlines.single as DocxHyperlink).anchor, 'b');
      expect(control.text, 'z');
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('a hyperlink in a control in a hyperlink stays opaque', () {
      final Uint8List input = _docx(
        _p(
          '<w:hyperlink w:anchor="a">'
          '${_sdt('<w:hyperlink w:anchor="b">${_r('z')}</w:hyperlink>')}'
          '</w:hyperlink>',
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxHyperlink link = _first(doc).inlines.single as DocxHyperlink;
      final DocxInlineContentControl control =
          link.inlines.single as DocxInlineContentControl;
      expect(control.inlines.single, isA<DocxOpaqueInline>());
      expect(link.text, 'z');
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('contentControls gives every one in reading order', () {
      final Uint8List input = _docx(
        '${_sdt(
          '${_p(_sdt('${_r('a')}${_sdt(_r('b'), pr: _tag('3'))}', pr: _tag('2')))}'
          '${_sdt(_p(_r('c')), pr: _tag('4'))}',
          pr: _tag('1'),
        )}'
        '<w:tbl><w:tr><w:tc>${_sdt(_p(_sdt(_r('d'), pr: _tag('6'))), pr: _tag('5'))}'
        '${_p('')}</w:tc></w:tr></w:tbl>'
        '${_p('<w:hyperlink w:anchor="h">${_sdt(_r('e'), pr: _tag('7'))}'
        '</w:hyperlink>')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      expect(
        <String?>[for (final c in doc.body.contentControls) c.tag],
        <String>['1', '2', '3', '4', '5', '6', '7'],
      );
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('one inside a field\'s result is found', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          _p(
            '$_begin${_instr(' REF a ')}$_separate'
            '${_sdt(_r('x'), pr: _tag('f'))}$_end',
          ),
        ),
      );
      expect(doc.body.contentControls.single.tag, 'f');
    });

    test('a header and a footer hold them', () {
      final Uint8List input = _docx(
        '${_p(_r('a'))}<w:sectPr>'
        '<w:headerReference w:type="default" r:id="rId1"/>'
        '<w:footerReference w:type="default" r:id="rId2"/></w:sectPr>',
        rels:
            '<Relationship Id="rId1" Type="${RelType.header}" '
            'Target="header1.xml"/>'
            '<Relationship Id="rId2" Type="${RelType.footer}" '
            'Target="footer1.xml"/>',
        parts: <String, String>{
          'word/header1.xml':
              '<w:hdr $_decls>${_sdt(_p(_r('h')), pr: _tag('head'))}</w:hdr>',
          // As Word's page number gallery writes a footer.
          'word/footer1.xml':
              '<w:ftr $_decls><w:sdt><w:sdtPr><w:id w:val="499939265"/>'
              '<w:docPartObj><w:docPartGallery '
              'w:val="Page Numbers (Bottom of Page)"/><w:docPartUnique/>'
              '</w:docPartObj></w:sdtPr><w:sdtEndPr/><w:sdtContent>'
              '<w:p><w:pPr><w:framePr w:wrap="none" w:vAnchor="text" '
              'w:hAnchor="margin" w:xAlign="right" w:y="1"/></w:pPr>'
              '${_page('1')}</w:p></w:sdtContent></w:sdt>${_p('')}</w:ftr>',
        },
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxSection section = doc.sections.single;
      expect(section.header.contentControls.single.tag, 'head');
      final DocxBlockContentControl number =
          section.footer.contentControls.single as DocxBlockContentControl;
      expect(number.type, DocxContentControlType.docPart);
      expect(number.id, 499939265);
      final DocxParagraph p = number.blocks.single as DocxParagraph;
      expect((p.inlines.single as DocxField).name, 'PAGE');
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });
  });

  group('text', () {
    test('a cell\'s text has its control\'s paragraphs', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          '<w:tbl><w:tr><w:tc>${_p(_r('a'))}'
          '${_sdt('${_p(_r('b'))}${_sdt(_p(_r('c')))}')}${_p(_r('d'))}'
          '</w:tc></w:tr></w:tbl>',
        ),
      );
      final DocxTable table = doc.body.blocks.first as DocxTable;
      expect(table.rows.single.cells.single.text, 'a\nb\nc\nd');
    });

    test('a text too long names the paragraph in the control', () {
      Object? error;
      try {
        DocxDocument.open(
          _docx('${_p(_r('a'))}${_sdt('${_p(_r('a'))}${_p(_r('b' * 11))}')}'),
          limits: const DocxReadLimits(maxTextLength: 10),
        ).body.blocks;
      } on DocxReadException catch (e) {
        error = e;
      }
      expect(
        error,
        isA<DocxReadException>()
            .having((e) => e.reason, 'reason', DocxReadFailure.limitExceeded)
            .having((e) => e.message, 'message', contains('body/sdt[0]/p[1].')),
      );
    });

    test('a table in a control has its path, and counts in the nesting', () {
      // Every other table is in a control, so the tables reach their limit
      // before the controls reach theirs.
      String nested(int n) {
        if (n == 0) return _p('');
        final String table =
            '<w:tbl><w:tr><w:tc>${nested(n - 1)}${_p('')}</w:tc></w:tr>'
            '</w:tbl>';
        return n.isEven ? _sdt(table) : table;
      }

      const DocxReadLimits deep = DocxReadLimits(maxDepth: 2000);
      expect(
        DocxDocument.open(
          _docx(nested(maxTableNesting)),
          limits: deep,
        ).body.contentControls,
        hasLength(maxTableNesting ~/ 2),
      );
      expect(
        () => DocxDocument.open(
          _docx(nested(maxTableNesting + 1)),
          limits: deep,
        ).body.blocks,
        throwsA(
          isA<DocxReadException>().having(
            (e) => e.message,
            'message',
            contains('table nesting'),
          ),
        ),
      );
    });
  });

  group('sections', () {
    final Uint8List input = _docx(
      '${_p(_r('a'))}'
      '${_sdt('<w:p><w:pPr><w:sectPr/></w:pPr>${_r('b')}</w:p>')}',
    );

    test('a w:sectPr in a control starts none', () {
      final DocxDocument doc = DocxDocument.open(input);
      expect(doc.sections, hasLength(1));
      final DocxBlockContentControl c =
          doc.body.blocks.last as DocxBlockContentControl;
      expect((c.blocks.single as DocxParagraph).section, isNull);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('addSection after a last control adds a paragraph', () {
      final DocxDocument doc = DocxDocument.open(input);
      doc.body.addSection();
      expect(_kinds(doc.body.blocks), <String>[
        'DocxParagraph',
        'DocxBlockContentControl',
        'DocxParagraph',
      ]);
      expect((doc.body.blocks.last as DocxParagraph).section, isNotNull);
      expect(doc.sections, hasLength(2));
      expect(DocxDocument.open(doc.save().bytes).sections, hasLength(2));
    });
  });

  group('fields', () {
    test('a field whose end is in a control stays runs', () {
      final Uint8List input = _docx(
        _p(
          '$_begin${_instr(' PAGE ')}$_separate${_r('1')}'
          '${_sdt('$_end${_r('x')}')}',
        ),
      );
      final DocxDocument doc = DocxDocument.open(input);
      expect(_first(doc).inlines.whereType<DocxField>(), isEmpty);
      expect(_first(doc).inlines.last, isA<DocxInlineContentControl>());
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('one inside a control is grouped in it, one around it holds it', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          _p('$_begin${_instr(' REF a ')}$_separate${_sdt(_page('7'))}$_end'),
        ),
      );
      final DocxField outer = _first(doc).inlines.single as DocxField;
      final DocxInlineContentControl c =
          outer.result.single as DocxInlineContentControl;
      expect((c.inlines.single as DocxField).name, 'PAGE');
    });

    test('marks of a nested control count in the ones around it', () {
      // The inner control opens what the outer closes: the inner breaks a
      // field around it, the outer does not.
      final DocxDocument doc = DocxDocument.open(
        _docx(
          _p(
            '$_begin${_instr(' REF a ')}$_separate'
            '${_sdt('${_sdt('$_begin${_instr(' PAGE ')}')}$_end')}$_end',
          ),
        ),
      );
      expect(_first(doc).inlines.single, isA<DocxField>());
    });

    test('a control with a run in an instruction leaves the field runs', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(_p('$_begin${_sdt(_instr(' PAGE '))}$_separate${_r('1')}$_end')),
      );
      expect(_first(doc).inlines.whereType<DocxField>(), isEmpty);
    });
  });

  group('edits', () {
    test('a run inside is edited as one change, undone and saved', () {
      final Uint8List input = _docx(
        '${_p(_sdt('${_r('a')}${_sdt(_r('b'))}'))}'
        '${_sdt(_p(_r('c')))}${_p('')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      final DocxInlineContentControl outer =
          _first(doc).inlines.single as DocxInlineContentControl;
      final DocxInlineContentControl inner =
          outer.inlines[1] as DocxInlineContentControl;
      final ChangeSet first = editsOf(doc).transaction(() {
        (inner.inlines.single as DocxRun).text = 'B';
      });
      expect(first.changes, hasLength(1));
      final DocxBlockContentControl block =
          doc.body.blocks[1] as DocxBlockContentControl;
      final ChangeSet second = editsOf(doc).transaction(() {
        ((block.blocks.single as DocxParagraph).inlines.single as DocxRun)
                .text =
            'C';
      });
      expect(second.changes, hasLength(1));
      expect(_first(doc).text, 'aB');
      expect(block.text, 'C');
      final DocxDocument again = DocxDocument.open(doc.save().bytes);
      expect(
        <String>[for (final c in again.body.contentControls) c.text],
        <String>['aB', 'B', 'C'],
      );
      changeLogOf(doc)
        ..revertSet(second)
        ..revertSet(first);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('the number of a run in a warning goes on through a control', () {
      final DocxDocument doc = DocxDocument.open(
        _docx(
          '${_p('${_r('a')}${_sdt(_r('b'))}${_r('c')}')}'
          '${_sdt('<w:tbl><w:tr><w:tc>${_p(_r('d'))}</w:tc></w:tr></w:tbl>')}'
          '${_p('')}',
        ),
      );
      final DocxParagraph p = _first(doc);
      ((p.inlines[1] as DocxInlineContentControl).inlines.single as DocxRun)
              .text =
          'b\u0001';
      final DocxTable table =
          (doc.body.blocks[1] as DocxBlockContentControl).blocks.single
              as DocxTable;
      ((table.rows.single.cells.single.blocks.single as DocxParagraph)
                      .inlines
                      .single
                  as DocxRun)
              .text =
          'd\u0001';
      expect(doc.save().warnings.single.locations, <String>[
        'body/p[0]/r[1]',
        'body/sdt[0]/tbl[0]/tr[0]/tc[0]/p[0]/r[0]',
      ]);
    });
  });

  test('200 nested inline controls read in time linear in their size', () {
    int readAgain(int levels) {
      final String xml = '<w:body $_decls>${_p(_sdt('¤'))}</w:body>'.replaceAll(
        '¤',
        '${_open * (levels - 1)}${_r('x')}${_close * (levels - 1)}',
      );
      final XmlPullReader r = XmlPullReader(xml, maxDepth: 1000)
        ..next()
        ..next();
      final StoryReader reader = StoryReader(r, '/x', 1000, 1000);
      final BlockReader into = BlockReader('body', <DocxBlock>[]);
      reader.readBlock(into);
      int deep = 0;
      DocxInline? at = (into.blocks.single as DocxParagraph).inlines.single;
      while (at is DocxInlineContentControl) {
        deep++;
        at = at.inlines.single;
      }
      expect(deep, levels);
      return reader.charactersReadAgain;
    }

    final int hundred = readAgain(100);
    final int twoHundred = readAgain(200);
    expect(hundred, greaterThan(0));
    expect(twoHundred, lessThan(hundred * 2.1));
  });

  test('controls past the bound of nesting stay opaque in the last one', () {
    final String xml = '${_open * 300}${_r('x')}${_close * 300}';
    final Uint8List input = _docx(_p(xml));
    final DocxDocument doc = DocxDocument.open(
      input,
      limits: const DocxReadLimits(maxDepth: 1000),
    );
    expect(doc.body.contentControls, hasLength(maxReadControlNesting));
    expect(_first(doc).text, 'x');
    expect(comparePackages(input, doc.save().bytes), isEmpty);
  });

  test('a saved document holds an edited control as read but the edit', () {
    final DocxDocument doc = DocxDocument.open(
      _docx(
        _p(
          '<w:sdt w:rsid="1"><w:sdtPr>${_tag('t')}</w:sdtPr>'
          '<w:sdtEndPr><w:rPr><w:b/></w:rPr></w:sdtEndPr>'
          '<w:sdtContent>${_r('a')}</w:sdtContent></w:sdt>',
        ),
      ),
    );
    ((_first(doc).inlines.single as DocxInlineContentControl).inlines.single
                as DocxRun)
            .text =
        'b';
    expect(
      _saved(doc),
      contains(
        '<w:sdt w:rsid="1"><w:sdtPr><w:tag w:val="t"/></w:sdtPr>'
        '<w:sdtEndPr><w:rPr><w:b/></w:rPr></w:sdtEndPr>'
        '<w:sdtContent><w:r><w:t>b</w:t></w:r></w:sdtContent></w:sdt>',
      ),
    );
  });
}

const String _open = '<w:sdt><w:sdtContent>';
const String _close = '</w:sdtContent></w:sdt>';
