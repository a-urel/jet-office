// Tests of what writes a table of contents: `DocxBody.insertTableOfContents`
// and `DocxTableOfContents.updateEntries` (decisions 0032 and 0033). The
// created form is compared with Word's own in
// `table_of_contents_owner_test.dart`. The documents are built in memory, so
// these tests run on the web as well.
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/model/blocks.dart' show copyBlocks;
import 'package:jet_office/src/docx/model/template_copies.dart' show CopyResult;
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/content_control_documents.dart' show mainXml;
import '../support/localized_document.dart';
import '../support/styles_documents.dart';

/// Turkish styles: `Balk1` to `Balk3` are the headings, `T1` and `T2` the
/// entries of two levels; there is no `toc 3`.
final String _styles = stylesXmlOf(<String>[
  styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
  for (int i = 1; i <= 3; i++)
    styleXml(
      'paragraph',
      'Balk$i',
      'heading $i',
      children: '<w:pPr><w:outlineLvl w:val="${i - 1}"/></w:pPr>',
    ),
  styleXml('paragraph', 'T1', 'toc 1'),
  styleXml('paragraph', 'T2', 'toc 2'),
]);

const String _a4 =
    '<w:pgSz w:w="11906" w:h="16838"/>'
    '<w:pgMar w:top="1417" w:right="1417" w:bottom="1417" w:left="1417" '
    'w:header="708" w:footer="708" w:gutter="0"/>';

const String _landscape =
    '<w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/>'
    '<w:pgMar w:top="1417" w:right="1417" w:bottom="1417" w:left="1417" '
    'w:header="708" w:footer="708" w:gutter="0"/>';

Uint8List _docx(String body, {String section = _a4}) => docxWithStyles(
  document:
      '<w:document xmlns:w="${Ns.w}"><w:body>$body'
      '<w:p><w:r><w:t>Son</w:t></w:r></w:p>'
      '<w:sectPr>$section</w:sectPr></w:body></w:document>',
  styles: _styles,
);

String _run(String content) => '<w:r>$content</w:r>';

String _text(String text) => _run('<w:t xml:space="preserve">$text</w:t>');

String _p(String inner, [String? style, String pPr = '']) =>
    '<w:p><w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}$pPr'
    '</w:pPr>$inner</w:p>';

String _h(String text, [int level = 1, String? bookmark]) => _p(
  bookmark == null
      ? _text(text)
      : '<w:bookmarkStart w:id="${bookmark.hashCode % 900}" '
            'w:name="$bookmark"/>${_text(text)}'
            '<w:bookmarkEnd w:id="${bookmark.hashCode % 900}"/>',
  'Balk$level',
);

String _mark(String type) => _run('<w:fldChar w:fldCharType="$type"/>');

const String _toc = r'TOC \o "1-3" \h \z \u';

String _begin([String instruction = _toc]) =>
    '${_mark('begin')}'
    '${_run('<w:instrText xml:space="preserve">$instruction</w:instrText>')}'
    '${_mark('separate')}';

final String _end = _mark('end');

String _link(String text, String anchor, [String page = '7']) =>
    '<w:hyperlink w:anchor="$anchor" w:history="1">${_text(text)}'
    '${_run('<w:tab/>')}${_begin(' PAGEREF $anchor \\h ')}${_text(page)}'
    '$_end</w:hyperlink>';

const String _tabs =
    '<w:tabs><w:tab w:val="left" w:pos="440"/>'
    '<w:tab w:val="right" w:leader="dot" w:pos="5000"/></w:tabs>';

/// A table of one stale entry, its `end` in a paragraph of its own, then two
/// headings.
final String _stale =
    '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1', _tabs)}${_p(_end)}'
    '${_h('Kapsam')}${_h('Süre', 2)}';

DocxTableOfContents _tableOf(DocxDocument doc) =>
    doc.body.tablesOfContents.single;

/// `level|text|page` of each entry.
List<String> _entries(DocxTableOfContents table) => <String>[
  for (final DocxContentsEntry e in table.entries)
    '${e.level}|${e.text}|${e.pageText ?? ''}',
];

/// `style: text` of each paragraph of the body, in any depth.
List<String> _paragraphs(DocxDocument doc) {
  final List<String> out = <String>[];
  void walk(List<DocxBlock> blocks) {
    for (final DocxBlock block in blocks) {
      switch (block) {
        case DocxParagraph():
          out.add('${block.style ?? ''}: ${block.text}');
        case DocxTable():
          for (final DocxTableRow row in block.rows) {
            for (final DocxTableCell cell in row.cells) {
              walk(cell.blocks);
            }
          }
        case DocxBlockContentControl():
          walk(block.blocks);
        case DocxOpaqueBlock():
          break;
      }
    }
  }

  walk(doc.body.blocks);
  return out;
}

/// Updates the one table of [body], and checks that the entries read back
/// after a save, that a second update changes nothing, that every entry leads
/// to a bookmark and that undo gives the input back. Returns the document read
/// again.
DocxDocument _updated(
  String body,
  List<String> entries, {
  String section = _a4,
}) {
  final Uint8List input = _docx(body, section: section);
  final DocxDocument doc = DocxDocument.open(input);
  final DocxTableOfContents table = _tableOf(doc);
  expect(table.canUpdate, isTrue);
  final ChangeLog log = changeLogOf(doc);
  final ChangeSet set = log.transaction(
    () => expect(table.updateEntries(), isTrue),
  );
  expect(_entries(table), entries);
  final int revision = log.revision;
  expect(table.updateEntries(), isFalse, reason: 'a second update');
  expect(log.revision, revision);
  final DocxResult saved = doc.save();
  expect(saved.warnings, isEmpty);
  final DocxDocument again = DocxDocument.open(saved.bytes);
  final DocxTableOfContents read = _tableOf(again);
  expect(_entries(read), entries);
  expect(read.updateEntries(), isFalse, reason: 'an update of the saved file');
  final String xml = mainXml(saved.bytes);
  for (final DocxContentsEntry e in read.entries) {
    expect(xml, contains('w:name="${e.anchor}"'));
  }
  log.revertSet(set);
  expect(comparePackages(input, doc.save().bytes), isEmpty);
  log.reapplySet(set);
  expect(_entries(table), entries);
  expect(comparePackages(saved.bytes, doc.save().bytes), isEmpty);
  return again;
}

void main() {
  test('a copy of a table is a table of its own', () {
    // The copies a section makes shared the `begin` mark, which is what a table
    // is found by, so only the last of them was seen.
    final DocxDocument doc = DocxDocument.open(_docx(_stale));
    final CopyResult<DocxBlock> copy = copyBlocks(
      doc.body.blocks.sublist(0, 2),
      maxDepth: 256,
    );
    for (int i = 0; i < copy.items.length; i++) {
      doc.body.insertBlock(2 + i, copy.items[i]);
    }
    final List<DocxTableOfContents> tables = doc.body.tablesOfContents;
    expect(tables, hasLength(2));
    expect(tables.first == tables.last, isFalse);
    expect(tables.last.updateEntries(), isTrue);
    expect(_entries(tables.first), <String>['1|Eski|7']);
    expect(_entries(tables.last), <String>['1|Kapsam|', '2|Süre|']);
  });

  group('insertTableOfContents', () {
    test('a created table, saved and reopened, has its entries', () {
      final Uint8List input = _docx(
        '${_h('Kapsam')}${_h('Süre', 2)}${_h('Ayrıntı', 3)}${_h('Bedel')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      late final DocxTableOfContents table;
      final ChangeSet set = changeLogOf(doc).transaction(() {
        table = doc.body.insertTableOfContents(0, title: 'İçindekiler');
      });
      const List<String> entries = <String>[
        '1|Kapsam|',
        '2|Süre|',
        '3|Ayrıntı|',
        '1|Bedel|',
      ];
      expect(table, _tableOf(doc));
      expect(table.instruction, _toc);
      expect(_entries(table), entries);
      expect(table.canUpdate, isTrue);
      expect(table.updateEntries(), isFalse);
      expect(doc.updateFieldsOnOpen, isTrue);
      expect(_paragraphs(doc).take(6), <String>[
        'TOCHeading: İçindekiler',
        'T1: Kapsam\t',
        'T2: Süre\t',
        'TOC3: Ayrıntı\t',
        'T1: Bedel\t',
        ': ',
      ]);
      final DocxResult saved = doc.save();
      expect(saved.warnings, isEmpty);
      final DocxDocument again = DocxDocument.open(saved.bytes);
      expect(_entries(_tableOf(again)), entries);
      expect(
        _tableOf(again).entries.map((DocxContentsEntry e) => e.anchor),
        <String>[for (int i = 1; i <= 4; i++) '_Toc10000000$i'],
      );
      final DocxContentControl control =
          again.body.blocks.first as DocxBlockContentControl;
      expect(control.type, DocxContentControlType.docPart);
      expect(control.id, isNotNull);
      expect(again.updateFieldsOnOpen, isTrue);
      changeLogOf(doc).revertSet(set);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('an entry holds a PAGEREF with no text', () {
      final DocxDocument doc = DocxDocument.open(_docx(_h('Kapsam')));
      doc.body.insertTableOfContents(0);
      final String xml = mainXml(doc.save().bytes);
      final String link = xml.substring(
        xml.indexOf('<w:hyperlink'),
        xml.indexOf('</w:hyperlink>'),
      );
      expect(link, contains('w:anchor="_Toc100000001" w:history="1"'));
      expect(link, contains(r' PAGEREF _Toc100000001 \h '));
      expect(RegExp('<w:t[ >]').allMatches(link), hasLength(1));
    });

    test('levels, no title, and Word not asked', () {
      final DocxDocument doc = DocxDocument.open(
        _docx('${_h('Kapsam')}${_h('Süre', 2)}'),
      );
      final DocxTableOfContents table = doc.body.insertTableOfContents(
        1,
        maxLevel: 1,
        askWordToUpdate: false,
      );
      expect(table.instruction, r'TOC \o "1-1" \h \z \u');
      expect(_entries(table), <String>['1|Kapsam|']);
      expect(doc.updateFieldsOnOpen, isFalse);
      expect(doc.body.blocks[1], isA<DocxBlockContentControl>());
      expect(_paragraphs(doc).where((String p) => p.contains('TOC')), isEmpty);
    });

    test('a document without headings, then one with', () {
      final DocxDocument doc = DocxDocument();
      final DocxTableOfContents table = doc.body.insertTableOfContents(0);
      expect(table.entries, isEmpty);
      expect(table.canUpdate, isTrue);
      expect(table.updateEntries(), isFalse);
      final DocxDocument empty = DocxDocument.open(doc.save().bytes);
      expect(_tableOf(empty).entries, isEmpty);
      for (final DocxDocument d in <DocxDocument>[doc, empty]) {
        d.body.addParagraph('Sonradan').style = 'Heading1';
        expect(_tableOf(d).entries, isEmpty, reason: 'until it is updated');
        expect(_tableOf(d).updateEntries(), isTrue);
        expect(_entries(_tableOf(d)), <String>['1|Sonradan|']);
        final DocxDocument again = DocxDocument.open(d.save().bytes);
        expect(_entries(_tableOf(again)), <String>['1|Sonradan|']);
      }
    });

    test('two tables share the bookmark of a heading', () {
      final DocxDocument doc = DocxDocument.open(
        _docx('${_h('Kapsam')}${_h('Süre', 2)}'),
      );
      doc.body.insertTableOfContents(0);
      doc.body.insertTableOfContents(0, maxLevel: 1);
      final List<DocxTableOfContents> tables = doc.body.tablesOfContents;
      expect(tables.map((DocxTableOfContents t) => t.entries.length), <int>[
        1,
        2,
      ]);
      expect(
        tables.first.entries.single.anchor,
        tables.last.entries.first.anchor,
      );
      expect(
        'w:bookmarkStart'.allMatches(mainXml(doc.save().bytes)),
        hasLength(2),
      );
    });

    test('refuses a bad index or level, and changes nothing', () {
      final Uint8List input = _docx(_stale);
      final DocxDocument doc = DocxDocument.open(input);
      void refused(void Function() insert, Matcher error) {
        expect(insert, throwsA(error));
        expect(changeLogOf(doc).hasChanges, isFalse);
      }

      final DocxBody body = doc.body;
      for (final int index in <int>[-1, body.blocks.length + 1]) {
        refused(() => body.insertTableOfContents(index), isRangeError);
      }
      for (final int level in <int>[0, 10]) {
        refused(
          () => body.insertTableOfContents(0, maxLevel: level),
          isRangeError,
        );
      }
      // Between the marks of the table that is there.
      refused(() => body.insertTableOfContents(1), isArgumentError);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });
  });

  group('the tab of the page number', () {
    double? tabOf(DocxDocument doc) {
      final DocxBlock first = doc.body.blocks.first;
      final DocxParagraph p =
          (first is DocxBlockContentControl ? first.blocks.first : first)
              as DocxParagraph;
      final DocxTabStop tab = p.properties.tabs!.single;
      expect(tab.alignment, DocxTabAlignment.right);
      expect(tab.leader, DocxTabLeader.dot);
      return tab.positionPt * 20;
    }

    double? created(String section, [String before = '']) {
      final DocxDocument doc = DocxDocument.open(
        _docx('$before${_h('Kapsam')}', section: section),
      );
      doc.body.insertTableOfContents(0);
      return tabOf(doc);
    }

    test('follows the section, a landscape one and one with columns too', () {
      expect(created(_a4), 9062);
      expect(created(_landscape), 13994);
      expect(
        created(
          _landscape,
          _p(_text('İlk'), null, '<w:sectPr>$_a4</w:sectPr>'),
        ),
        9062,
        reason: 'the section the table stands in, not the last one',
      );
      expect(
        created('$_a4<w:cols w:num="2" w:space="708"/>'),
        (9072 - 708) / 2 - 10,
      );
      expect(
        created(
          '$_a4<w:cols w:num="2" w:equalWidth="0">'
          '<w:col w:w="3000" w:space="708"/><w:col w:w="5364"/></w:cols>',
        ),
        2990,
      );
    });

    test('an update sets it, with the left tab of the numbers gone', () {
      expect(tabOf(_updated(_stale, <String>['1|Kapsam|', '2|Süre|'])), 9062);
    });

    test('in a cell it follows the cell, or stays', () {
      double at(String width) {
        final DocxDocument doc = DocxDocument.open(
          _docx(
            '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
            '<w:tr><w:tc><w:tcPr>$width</w:tcPr>'
            '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1', _tabs)}'
            '${_p(_end)}</w:tc></w:tr></w:tbl>${_h('Kapsam')}',
          ),
        );
        expect(_tableOf(doc).updateEntries(), isTrue);
        final DocxTable table = doc.body.blocks.first as DocxTable;
        final DocxParagraph p =
            table.rows.first.cells.first.blocks.first as DocxParagraph;
        return p.properties.tabs!.single.positionPt * 20;
      }

      expect(at('<w:tcW w:w="4000" w:type="dxa"/>'), 4000 - 216 - 10);
      expect(at('<w:tcW w:w="0" w:type="auto"/>'), 5000);
    });
  });

  group('updateEntries', () {
    test('update drops the old page numbers', () {
      final DocxDocument doc = _updated(_stale, <String>[
        '1|Kapsam|',
        '2|Süre|',
      ]);
      expect(_paragraphs(doc), <String>[
        'T1: Kapsam\t',
        'T2: Süre\t',
        ': ',
        'Balk1: Kapsam',
        'Balk2: Süre',
        ': Son',
      ]);
    });

    test('an up-to-date table is not touched', () {
      final Uint8List input = _docx(
        '${_p('${_begin()}${_link('Kapsam', 'yer')}', 'T1')}${_p(_end)}'
        '${_h('Kapsam', 1, 'yer')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      expect(_tableOf(doc).updateEntries(), isFalse);
      expect(changeLogOf(doc).hasChanges, isFalse);
      expect(_entries(_tableOf(doc)), <String>['1|Kapsam|7']);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('an entry whose link leads elsewhere is stale', () {
      _updated(
        '${_p('${_begin()}${_link('Kapsam', 'yok')}', 'T1')}${_p(_end)}'
        '${_h('Kapsam', 1, 'yer')}',
        <String>['1|Kapsam|'],
      );
    });

    test(r'a field without \h gets no link', () {
      final DocxDocument doc = _updated(
        '${_p('${_begin(r'TOC \o "1-3"')}${_text('Eski')}', 'T1')}${_p(_end)}'
        '${_h('Kapsam')}',
        <String>['1|Kapsam|'],
      );
      expect(mainXml(doc.save().bytes), isNot(contains('w:hyperlink')));
      expect(_tableOf(doc).instruction, r'TOC \o "1-3"');
    });

    test('a table without a control gets none; one with keeps it', () {
      const List<String> entries = <String>['1|Kapsam|', '2|Süre|'];
      expect(
        _updated(_stale, entries).body.blocks.whereType<DocxContentControl>(),
        isEmpty,
      );
      final DocxDocument doc = _updated(
        '<w:sdt><w:sdtPr><w:docPartObj><w:docPartGallery w:val="Other"/>'
        '</w:docPartObj></w:sdtPr><w:sdtContent>${_p(_text('Başlık'))}'
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1')}${_p(_end)}'
        '${_p(_text('Not'))}</w:sdtContent></w:sdt>'
        '${_h('Kapsam')}${_h('Süre', 2)}',
        entries,
      );
      expect(
        (doc.body.blocks.first as DocxBlockContentControl).blocks,
        hasLength(5),
      );
      expect(mainXml(doc.save().bytes), contains('w:val="Other"'));
      expect(_paragraphs(doc).take(5), <String>[
        ': Başlık',
        'T1: Kapsam\t',
        'T2: Süre\t',
        ': ',
        ': Not',
      ]);
    });

    test('an entry takes the paragraph of the old one of its level', () {
      final DocxDocument doc = _updated(
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1', '<w:spacing w:after="60"/><w:ind w:left="300"/><w:rPr><w:b/></w:rPr>')}'
        '${_p(_end)}${_h('Kapsam')}${_h('Süre', 2)}${_h('Bedel')}',
        <String>['1|Kapsam|', '2|Süre|', '1|Bedel|'],
      );
      expect(
        <double?>[
          for (final DocxBlock b in doc.body.blocks.take(3))
            (b as DocxParagraph).properties.indentation?.leftPt,
        ],
        <double?>[15, null, 15],
      );
    });

    test('no heading is left: one empty paragraph, then entries again', () {
      final DocxDocument doc = _updated(
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1')}'
        '${_p(_link('Eski 2', '_Toc2'), 'T1')}${_p(_end)}',
        <String>[],
      );
      expect(_paragraphs(doc), <String>[': ', ': Son']);
      expect(_tableOf(doc).canUpdate, isTrue);
    });

    test('a field that never had a result gets one', () {
      _updated(
        '${_p('${_mark('begin')}${_run('<w:instrText>$_toc</w:instrText>')}$_end')}'
        '${_h('Kapsam')}',
        <String>['1|Kapsam|'],
      );
    });

    test('the end mark in the last entry stays there', () {
      // As LibreOffice and Google Docs write it.
      final DocxDocument doc = _updated(
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1')}'
        '${_p('${_link('Eski 2', '_Toc2')}$_end', 'T1')}'
        '${_h('Kapsam')}${_h('Süre', 2)}${_h('Bedel')}',
        <String>['1|Kapsam|', '2|Süre|', '1|Bedel|'],
      );
      expect(_paragraphs(doc).take(4), <String>[
        'T1: Kapsam\t',
        'T2: Süre\t',
        'T1: Bedel\t',
        'Balk1: Kapsam',
      ]);
      // One paragraph holding the whole field, and the last entry of another
      // level than the paragraph had.
      expect(
        _paragraphs(
          _updated(
            '${_p('${_begin()}${_link('Eski', '_Toc1')}$_end', 'T1')}'
            '${_h('Kapsam')}${_h('Süre', 2)}',
            <String>['1|Kapsam|', '2|Süre|'],
          ),
        ).take(3),
        <String>['T1: Kapsam\t', 'T2: Süre\t', 'Balk1: Kapsam'],
      );
    });

    test('what stands beside the marks stays', () {
      // Text before in a heading, text after in another.
      expect(
        _paragraphs(
          _updated(
            '${_p('${_text('Baş')}${_begin()}${_link('Eski', '_Toc1')}', 'Balk1')}'
            '${_p('$_end${_text('Son')}', 'Balk2')}',
            <String>['1|Baş|', '2|Son|'],
          ),
        ),
        <String>['Balk1: Baş', 'T1: Baş\t', 'T2: Son\t', 'Balk2: Son', ': Son'],
      );
      // Marks and text that share a run.
      expect(
        _paragraphs(
          _updated(
            '${_p(_run('<w:rPr><w:b/></w:rPr><w:t>Baş</w:t><w:fldChar w:fldCharType="begin"/><w:instrText>$_toc</w:instrText><w:fldChar w:fldCharType="separate"/><w:t>Eski</w:t>'), 'Balk1')}'
            '${_p(_run('<w:t>Eski</w:t><w:fldChar w:fldCharType="end"/><w:t>Son</w:t>'), 'Balk1')}',
            <String>['1|Baş|', '1|Son|'],
          ),
        ),
        <String>['Balk1: Baş', 'T1: Baş\t', 'T1: Son\t', 'Balk1: Son', ': Son'],
      );
      // The whole field in one paragraph, text on one side.
      expect(
        _paragraphs(
          _updated(
            _p('${_text('Baş')}${_begin()}${_text('Eski')}$_end', 'Balk1'),
            <String>['1|Baş|'],
          ),
        ).take(2),
        <String>['Balk1: Baş', 'T1: Baş\t'],
      );
      // A bookmark around the table is moved with the marks, not dropped.
      final String xml = mainXml(
        _updated(
          '${_p('<w:bookmarkStart w:id="5" w:name="tablo"/>${_begin()}${_link('Eski', '_Toc1')}', 'T1')}'
          '${_p('$_end<w:bookmarkEnd w:id="5"/>')}${_h('Kapsam')}',
          <String>['1|Kapsam|'],
        ).save().bytes,
      );
      expect(
        xml.indexOf('w:name="tablo"'),
        lessThan(xml.indexOf('w:fldCharType="begin"')),
      );
      expect(xml, contains('<w:bookmarkEnd w:id="5"/>'));
    });

    test('a bookmark that ends past the table keeps both its marks', () {
      final String xml = mainXml(
        _updated(
          '${_p('${_begin()}<w:bookmarkStart w:id="5" w:name="uzun"/>${_link('Eski', '_Toc1')}', 'T1')}'
          '${_p(_end)}${_h('Kapsam')}${_p('<w:bookmarkEnd w:id="5"/>')}',
          <String>['1|Kapsam|'],
        ).save().bytes,
      );
      expect(xml, contains('w:name="uzun"'));
      expect(xml, contains('<w:bookmarkEnd w:id="5"/>'));
    });

    test('a heading that holds the section break', () {
      final DocxDocument doc = _updated(
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1')}${_p(_end)}'
        '${_p(_text('Kapsam'), 'Balk1', '<w:sectPr>$_landscape</w:sectPr>')}',
        <String>['1|Kapsam|'],
      );
      expect(doc.sections, hasLength(2));
      expect(
        (doc.body.blocks.first as DocxParagraph)
                .properties
                .tabs!
                .single
                .positionPt *
            20,
        13994,
      );
    });

    test('a section break at the end of the table stays one break', () {
      final DocxDocument doc = _updated(
        '${_p('${_begin()}${_link('Eski', '_Toc1')}$_end', 'T1', '$_tabs'
            '<w:sectPr>$_landscape</w:sectPr>')}${_h('Kapsam')}${_h('Amaç')}',
        <String>['1|Kapsam|', '1|Amaç|'],
      );
      expect(doc.sections, hasLength(2));
      expect('<w:sectPr>'.allMatches(mainXml(doc.save().bytes)), hasLength(2));
      expect(_paragraphs(doc).take(3), <String>[
        'T1: Kapsam\t',
        'T1: Amaç\t',
        'T1: ',
      ]);
    });

    test('half a bookmark between the paragraphs stays on its side of the '
        'other half', () {
      const String start = '<w:bookmarkStart w:id="5" w:name="yarim"/>';
      const String end = '<w:bookmarkEnd w:id="5"/>';
      for (final String body in <String>[
        // It starts in the table and ends after it, in its last paragraph.
        '${_p('${_text('Baş')}${_begin()}')}$start'
            '${_p('${_text('Eski')}$_end$end', 'T1')}',
        // It starts before the table, in its first paragraph, and ends in it.
        '${_p('$start${_begin()}')}${_p(_text('Eski'), 'T1')}$end${_p(_end)}',
      ]) {
        for (final String heading in <String>['', _h('Kapsam')]) {
          final String xml = mainXml(
            _updated('$body$heading', <String>[
              if (heading.isNotEmpty) '1|Kapsam|',
            ]).save().bytes,
          );
          final int from = xml.indexOf('w:name="yarim"');
          expect(from, isNonNegative);
          expect(xml.indexOf(end), greaterThan(from), reason: body);
        }
      }
    });

    test('refuses what it cannot rebuild, and changes nothing', () {
      for (final String body in <String>[
        // A section break inside the table.
        '${_p('${_begin()}${_link('Eski', '_Toc1')}', 'T1')}'
            '${_p('', null, '<w:sectPr>$_a4</w:sectPr>')}${_p(_end)}',
        // Text on both sides of a field in one paragraph.
        _p('${_text('a')}${_begin()}${_text('Eski')}$_end${_text('b')}'),
        // A mark inside a hyperlink.
        '${_p('<w:hyperlink w:anchor="x">${_begin()}</w:hyperlink>')}'
            '${_p(_end)}',
        // A switch that is only kept.
        '${_p('${_begin(r'TOC \o "1-3" \b yer')}${_text('Eski')}')}'
            '${_p(_end)}',
      ]) {
        final Uint8List input = _docx('$body${_h('Kapsam')}');
        final DocxDocument doc = DocxDocument.open(input);
        final DocxTableOfContents table = _tableOf(doc);
        expect(table.canUpdate, isFalse, reason: body);
        expect(table.updateEntries, throwsStateError);
        expect(changeLogOf(doc).hasChanges, isFalse);
        expect(comparePackages(input, doc.save().bytes), isEmpty);
      }
    });
  });
}
