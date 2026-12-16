// Tests reading tables of contents (decision 0032, points 1 and 2): which
// `TOC` fields `DocxBody.tablesOfContents` lists, what an entry gives, when a
// table can be updated, and that reading changes nothing. The documents are
// built in memory, so these tests run on the web as well; what the owner's
// Word file holds is in `table_of_contents_owner_test.dart`.
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/opc/change_log.dart' show ChangeLog, ChangeSet;
import 'package:jet_office/src/opc/ooxml.dart' show Ns;
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/localized_document.dart';
import '../support/styles_documents.dart';

const String _full = r' TOC \o "1-3" \h \z \u ';

/// The styles of a Turkish Word file: `Balk1` and `Balk2` are the headings,
/// `T1` and `T2` the entries, `Madde` a custom style based on `heading 2`.
final String _styles = stylesXmlOf(<String>[
  styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
  for (int i = 1; i <= 2; i++) ...<String>[
    styleXml(
      'paragraph',
      'Balk$i',
      'heading $i',
      children: '<w:pPr><w:outlineLvl w:val="${i - 1}"/></w:pPr>',
    ),
    styleXml('paragraph', 'T$i', i == 1 ? 'toc 1' : 'TOC 2'),
  ],
  styleXml(
    'paragraph',
    'Madde',
    'Madde',
    children: '<w:basedOn w:val="Balk2"/>',
  ),
]);

Uint8List _docx(String body, {String? styles}) => docxWithStyles(
  document:
      '<w:document xmlns:w="${Ns.w}" xmlns:mc="${Ns.mc}"><w:body>$body'
      '<w:p><w:r><w:t>Son</w:t></w:r></w:p><w:sectPr/></w:body></w:document>',
  styles: styles ?? _styles,
);

DocxDocument _open(String body, {String? styles}) =>
    DocxDocument.open(_docx(body, styles: styles));

List<DocxTableOfContents> _tables(String body) =>
    _open(body).body.tablesOfContents;

String _mark(String type, [String attributes = '']) =>
    '<w:fldChar w:fldCharType="$type"$attributes/>';

String _run(String content) => '<w:r>$content</w:r>';

String _text(String text) => _run('<w:t xml:space="preserve">$text</w:t>');

String _instruction(String text) =>
    _run('<w:instrText xml:space="preserve">$text</w:instrText>');

String _p(String inner, [String? style]) =>
    '<w:p>${style == null ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}'
    '$inner</w:p>';

String _begin([String instruction = _full, String attributes = '']) =>
    '${_run(_mark('begin', attributes))}${_instruction(instruction)}'
    '${_run(_mark('separate'))}';

final String _end = _run(_mark('end'));

String _field(String instruction, String result) =>
    '${_begin(instruction)}$result$_end';

/// What Word writes of an entry after its first mark: a link to [anchor] with
/// [text], a tab and the page.
String _entry(String text, String anchor, String page) =>
    '<w:hyperlink w:anchor="$anchor" w:history="1">${_text(text)}'
    '${_run('<w:tab/>')}'
    '${_field(' PAGEREF $anchor \\h ', _text(page))}</w:hyperlink>';

/// A table as Word writes it: the first entry beside the `begin`, and the
/// `end` in a paragraph of its own.
String _loose({String instruction = _full, String attributes = ''}) =>
    '${_p('${_begin(instruction, attributes)}${_entry('Giriş', '_Toc1', '2')}', 'T1')}'
    '${_p(_entry('Kapsam', '_Toc2', '3'), 'T2')}'
    '${_p(_end)}';

String _cell(String blocks) =>
    '<w:tc><w:tcPr><w:tcW w:w="0" w:type="auto"/></w:tcPr>$blocks</w:tc>';

String _table(String rows) =>
    '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="100"/></w:tblGrid>$rows'
    '</w:tbl>';

String _sdt(String content, {String pr = ''}) =>
    '<w:sdt><w:sdtPr>$pr</w:sdtPr><w:sdtContent>$content</w:sdtContent>'
    '</w:sdt>';

/// What each entry gives, as one line.
List<String> _lines(DocxTableOfContents table) => <String>[
  for (final DocxContentsEntry e in table.entries)
    '${e.level}|${e.text}|${e.pageText}|${e.anchor}',
];

const List<String> _looseLines = <String>[
  '1|Giriş|2|_Toc1',
  '2|Kapsam|3|_Toc2',
];

void main() {
  group('which fields are listed', () {
    test('a document without one lists none', () {
      expect(_tables(_p(_field(' PAGE ', _text('1')))), isEmpty);
      expect(DocxDocument().body.tablesOfContents, isEmpty);
    });

    test('a field over paragraphs is listed with its entries', () {
      final DocxTableOfContents table = _tables(_loose()).single;
      expect(table.instruction, _full);
      expect(_lines(table), _looseLines);
      expect(table.canUpdate, isTrue);
    });

    test('an empty one in one paragraph is listed', () {
      for (final String field in <String>[
        _p(_field(_full, '')),
        _p('${_run(_mark('begin'))}${_instruction(_full)}$_end'),
      ]) {
        final DocxTableOfContents table = _tables(field).single;
        expect(table.instruction, _full);
        expect(table.entries, isEmpty);
        expect(table.canUpdate, isTrue);
      }
    });

    test('marks and instruction sharing a run, as some producers write', () {
      final String first = _run(
        '${_mark('begin')}<w:instrText>TOC \\o "1-3" \\h</w:instrText>'
        '${_mark('separate')}',
      );
      final DocxTableOfContents table = _tables(
        '${_p('$first${_entry('Giriş', '_Toc1', '2')}', 'T1')}'
        '${_p('${_entry('Kapsam', '_Toc2', '3')}$_end', 'T2')}',
      ).single;
      expect(_lines(table), _looseLines);
      expect(table.canUpdate, isTrue);
    });

    test('an instruction in several runs is joined', () {
      final String first =
          '${_run(_mark('begin'))}${_instruction(' TOC ')}'
          '${_instruction(r'\o "1-')}${_instruction(r'3" \h ')}'
          '${_run(_mark('separate'))}';
      final DocxTableOfContents table = _tables(
        '${_p('$first${_entry('Giriş', '_Toc1', '2')}', 'T1')}${_p(_end)}',
      ).single;
      expect(table.instruction, r' TOC \o "1-3" \h ');
      expect(table.canUpdate, isTrue);
    });

    test('the gallery form is found whatever its gallery is called', () {
      for (final String gallery in <String>[
        'Table of Contents',
        'İçindekiler Tablosu',
      ]) {
        final List<DocxTableOfContents> tables = _tables(
          _sdt(
            '${_p(_text('İçindekiler'))}${_loose()}',
            pr:
                '<w:docPartObj><w:docPartGallery w:val="$gallery"/>'
                '<w:docPartUnique/></w:docPartObj>',
          ),
        );
        expect(_lines(tables.single), _looseLines, reason: gallery);
      }
    });

    test('a manual gallery table has no field and is not listed', () {
      expect(
        _tables(
          _sdt(
            _p('${_text('Giriş')}${_run('<w:tab/>')}${_text('1')}', 'T1'),
            pr:
                '<w:docPartObj><w:docPartGallery '
                'w:val="Table of Contents"/></w:docPartObj>',
          ),
        ),
        isEmpty,
      );
    });

    test('one in a table cell is listed, and all in reading order', () {
      final List<DocxTableOfContents> tables = _tables(
        '${_table('<w:tr>${_cell(_loose())}</w:tr>')}'
        '${_p(_field(r'TOC \u', ''))}',
      );
      expect(
        <String>[for (final DocxTableOfContents t in tables) t.instruction],
        <String>[_full, r'TOC \u'],
      );
      expect(_lines(tables.first), _looseLines);
    });

    test('a field ending in another cell is not a contents table', () {
      expect(
        _tables(
          '${_table('<w:tr>${_cell(_p('${_begin()}${_text('a')}', 'T1'))}'
          '${_cell(_p(_end))}</w:tr>')}${_p(_field(r'TOC \u', ''))}',
        ).single.instruction,
        r'TOC \u',
      );
    });

    test('one inside another field is not listed, in either shape', () {
      expect(_tables(_p(_field(' IF 1 = 1 ', _field(_full, '')))), isEmpty);
      expect(
        _tables('${_p(_begin(' QUOTE '))}${_loose()}${_p(_end)}'),
        isEmpty,
      );
    });

    test('a simple field and one in a header are not listed', () {
      final DocxDocument doc = _open(
        _p('<w:fldSimple w:instr="TOC \\u">${_text('a')}</w:fldSimple>'),
      );
      doc.sections.single.header.addParagraph().addField(
        DocxField(r' TOC \u '),
      );
      expect(doc.body.tablesOfContents, isEmpty);
    });

    test('broken marks list nothing and throw nothing', () {
      for (final String body in <String>[
        _p(_begin()),
        '${_p(_end)}${_p(_run(_mark('separate')))}',
        _p('${_run(_mark('separate'))}$_end${_begin()}'),
        _p('${_begin()}${_run('<w:fldChar w:fldCharType="x"/>')}$_end'),
        '${_p(_begin())}${_p('<w:ins w:id="1" w:author="a">$_end</w:ins>')}',
      ]) {
        expect(_tables(body), isEmpty, reason: body);
      }
    });

    test('a mark lost in kept content does not hide the next table', () {
      expect(
        _lines(
          _tables(
            '${_p(_begin(' QUOTE '))}'
            '${_p('<w:ins w:id="1" w:author="a">$_end</w:ins>')}${_loose()}',
          ).single,
        ),
        _looseLines,
      );
      expect(
        _lines(
          _tables(
            '${_p(_begin(' QUOTE '))}'
            '${_table(_sdt('<w:tr>${_cell(_p(_end))}</w:tr>'))}${_loose()}',
          ).single,
        ),
        _looseLines,
      );
    });

    test('a begin without an end does not hide the next table', () {
      final String stray = _p(_begin(' QUOTE '));
      for (final String before in <String>[
        stray,
        _table('<w:tr>${_cell(stray)}</w:tr>'),
        // A table that lost its end is not listed itself.
        _p('${_begin()}${_entry('Eski', '_Toc9', '1')}', 'T1'),
      ]) {
        expect(
          _lines(_tables('$before${_loose()}').single),
          _looseLines,
          reason: before,
        );
      }
    });

    test('those after several such begins come in reading order', () {
      final String stray = _p(_begin(' QUOTE '));
      String named(String n) => _p(_field('TOC \\u \\* $n', ''));
      expect(
        <String>[
          for (final DocxTableOfContents t in _tables(
            '${named('A')}$stray${named('B')}$stray$stray${named('C')}',
          ))
            t.instruction,
        ],
        <String>[r'TOC \u \* A', r'TOC \u \* B', r'TOC \u \* C'],
      );
    });

    test('one an outer field may hold, its end lost, is not listed', () {
      final String lost = '<w:ins w:id="1" w:author="a">$_end</w:ins>';
      expect(
        _lines(
          _tables(
            '${_p(_begin(' QUOTE '))}${_loose(instruction: r'TOC \u')}'
            '${_p(lost)}${_loose()}',
          ).single,
        ),
        _looseLines,
      );
    });

    test('one whose outer field ends later is still not listed', () {
      expect(
        _tables('${_p(_begin(' QUOTE '))}${_loose()}${_p(_end)}'),
        isEmpty,
      );
    });

    test('many fields that never end are read in one pass', () {
      final DocxDocument doc = _open('${_p(_begin() * 20000)}${_loose()}');
      expect(_lines(doc.body.tablesOfContents.single), _looseLines);
    });

    test('using every one of many tables is one pass, not one each', () {
      // A pass over the body for each member of each view took minutes here.
      const int count = 4000;
      final String field = _field(_full, _entry('Giriş', '_Toc1', '2'));
      for (final String body in <String>[
        _p(field) * count,
        _p(field * count),
      ]) {
        final List<DocxTableOfContents> tables = _tables(body);
        expect(tables, hasLength(count));
        for (final (int i, DocxTableOfContents table) in tables.indexed) {
          expect(table.instruction, _full);
          expect(table.entries.single.text, 'Giriş');
          // Not between two others in one paragraph.
          expect(
            table.canUpdate,
            body.startsWith(_p(field)) || i == 0 || i == count - 1,
          );
        }
      }
    });

    test('one inserted with tracked changes is not listed', () {
      expect(
        _tables(
          _p(
            '<w:ins w:id="1" w:author="a">${_field(_full, _text('a'))}</w:ins>',
          ),
        ),
        isEmpty,
      );
    });
  });

  group('entries', () {
    DocxContentsEntry entry(String inner, {String instruction = _full}) =>
        _tables(
          '${_p('${_begin(instruction)}$inner', 'T1')}${_p(_end)}',
        ).single.entries.single;

    test('a list number stays in the text, before its tab', () {
      final DocxContentsEntry e = entry(
        '<w:hyperlink w:anchor="_Toc1">${_text('Madde 1.')}'
        '${_run('<w:tab/>')}${_text('Konu')}${_run('<w:tab/>')}'
        '${_field(r' PAGEREF _Toc1 \h ', _text('4'))}</w:hyperlink>',
      );
      expect((e.text, e.pageText, e.anchor), ('Madde 1.\tKonu', '4', '_Toc1'));
    });

    test('no page number gives null, with a tab and without', () {
      final DocxContentsEntry tab = entry(_entry('Giriş', '_Toc1', ''));
      expect((tab.text, tab.pageText), ('Giriş', null));
      final DocxContentsEntry none = entry(_text('Giriş'));
      expect((none.text, none.pageText, none.anchor), ('Giriş', null, null));
    });

    test('a page field without a tab before it is the page', () {
      final DocxContentsEntry e = entry(
        '${_text('1.')}${_run('<w:tab/>')}${_text('Konu ')}'
        '${_field(r' PAGEREF _Toc1 \h ', _text('5'))}',
        instruction: r'TOC \o "1-3" \h \p " "',
      );
      expect((e.text, e.pageText, e.anchor), ('1.\tKonu', '5', '_Toc1'));
    });

    test('without a page field the last tab parts the page', () {
      // As LibreOffice writes one. Nothing tells a page from a title there.
      DocxContentsEntry plain(String last) =>
          entry('${_text('1.')}${_run('<w:tab/>')}${_text('Konu')}$last');
      final DocxContentsEntry page = plain('${_run('<w:tab/>')}${_text('5')}');
      expect((page.text, page.pageText), ('1.\tKonu', '5'));
      final DocxContentsEntry none = plain('');
      expect((none.text, none.pageText), ('1.', 'Konu'));
    });

    test(r'a table without page numbers (\n) keeps the label and text', () {
      final DocxContentsEntry e = entry(
        '${_text('1.')}${_run('<w:tab/>')}${_text('Konu')}',
        instruction: r'TOC \o "1-3" \n',
      );
      expect((e.text, e.pageText), ('1.\tKonu', null));
    });

    test('an entry without a link has the anchor of its PAGEREF', () {
      expect(
        entry(
          '${_text('Giriş')}${_run('<w:tab/>')}'
          '${_field(r' PAGEREF _Toc7 \h ', _text('4'))}',
        ).anchor,
        '_Toc7',
      );
    });

    test('a HYPERLINK field gives the anchor, its own text too', () {
      final String page = _field(r' PAGEREF _Toc8 \h ', _text('4'));
      for (final String name in <String>['"_Toc9"', '_Toc9']) {
        final DocxContentsEntry e = entry(
          _field(
            ' HYPERLINK \\l $name ',
            '${_text('Giriş')}${_run('<w:tab/>')}$page',
          ),
        );
        expect((e.text, e.pageText, e.anchor), ('Giriş', '4', '_Toc9'));
      }
    });

    test('nested marks that share a run are still no text', () {
      final String page = _run(
        '${_mark('begin')}<w:instrText>PAGEREF _Toc3</w:instrText>'
        '${_mark('separate')}<w:t>4</w:t>${_mark('end')}',
      );
      final DocxContentsEntry e = entry(
        '${_text('Giriş')}${_run('<w:tab/>')}$page',
      );
      expect((e.text, e.pageText, e.anchor), ('Giriş', '4', '_Toc3'));
    });

    test('a style that is no toc style, or none, has no level', () {
      final DocxTableOfContents table = _tables(
        '${_p('${_begin()}${_text('a')}')}${_p(_text('b'), 'Balk1')}'
        '${_p(_text('c'), 'Yok')}${_p(_text(' '), 'T1')}${_p('', 'T1')}'
        '${_p(_end)}',
      ).single;
      expect(_lines(table), <String>[
        'null|a|null|null',
        'null|b|null|null',
        'null|c|null|null',
      ]);
    });

    test('text around the field in its paragraphs is no entry', () {
      final DocxTableOfContents table = _tables(
        '${_p('${_text('önce')}${_begin()}${_text('a')}', 'T1')}'
        '${_p('${_text('b')}$_end${_text('sonra')}', 'T2')}',
      ).single;
      expect(_lines(table), <String>['1|a|null|null', '2|b|null|null']);
    });
  });

  group('canUpdate', () {
    bool canUpdate(String body, {String? styles}) =>
        _open(body, styles: styles).body.tablesOfContents.single.canUpdate;

    test('each switch the library does not know makes it false', () {
      for (final String more in <String>[
        r'\t "Madde;1"',
        r'\b Bölüm',
        r'\f',
        r'\l 1-2',
        r'\n',
        r'\c "Şekil"',
        r'\a Şekil',
        r'\d "-"',
        r'\p "."',
        r'\s Tablo',
        r'\w',
        r'\x',
      ]) {
        expect(
          canUpdate(_loose(instruction: '$_full $more')),
          isFalse,
          reason: more,
        );
      }
      expect(canUpdate(_loose(instruction: r'TOC \o "3-1"')), isFalse);
      expect(canUpdate(_loose(instruction: r'TOC \h')), isFalse);
      expect(canUpdate(_loose(instruction: '$_full \\* MERGEFORMAT')), isTrue);
    });

    test('a locked field makes it false, in either shape', () {
      for (final String on in <String>['1', 'true', 'on']) {
        final String lock = ' w:fldLock="$on"';
        expect(canUpdate(_loose(attributes: lock)), isFalse, reason: on);
        expect(canUpdate(_p('${_begin(_full, lock)}$_end')), isFalse);
      }
      expect(canUpdate(_loose(attributes: ' w:fldLock="0"')), isTrue);
    });

    test('a field in the instruction makes it false', () {
      expect(
        canUpdate(
          _p(
            '${_run(_mark('begin'))}${_instruction(r'TOC \o ')}'
            '${_field(' DOCVARIABLE x ', _text('1-3'))}'
            '${_run(_mark('separate'))}$_end',
          ),
        ),
        isFalse,
      );
    });

    test('a heading in a control around a cell makes canUpdate false', () {
      String row(String cell) => _table('<w:tr>${_sdt(cell)}</w:tr>');
      expect(
        canUpdate('${_loose()}${row(_cell(_p(_text('x'), 'Balk1')))}'),
        isFalse,
      );
      expect(
        canUpdate('${_loose()}${row(_cell(_p(_text('x'), 'Madde')))}'),
        isFalse,
      );
      expect(canUpdate('${_loose()}${row(_cell(_p(_text('x'))))}'), isTrue);
    });

    test('so does one in a control around a row, or a kept block', () {
      final String heading = _p(_text('x'), 'Balk2');
      expect(
        canUpdate(
          '${_table(_sdt('<w:tr>${_cell(heading)}</w:tr>'))}${_loose()}',
        ),
        isFalse,
      );
      expect(
        canUpdate(
          '<w:customXml w:element="x">$heading</w:customXml>${_loose()}',
        ),
        isFalse,
      );
    });

    test('a hidden heading counts by the switches of the table', () {
      String hidden(String style) =>
          '<w:customXml w:element="x">${_p(_text('x'), style)}</w:customXml>';
      const String styles12 = r'TOC \o "1-1"';
      expect(
        canUpdate('${_loose(instruction: styles12)}${hidden('Balk2')}'),
        isTrue,
      );
      expect(
        canUpdate('${_loose(instruction: r'TOC \o "1-3"')}${hidden('Madde')}'),
        isTrue,
      );
      const String own =
          '<w:customXml w:element="x"><w:p><w:pPr><w:outlineLvl w:val="0"/>'
          '</w:pPr></w:p></w:customXml>';
      expect(canUpdate('${_loose()}$own'), isFalse);
      expect(canUpdate('${_loose(instruction: r'TOC \o "1-3"')}$own'), isTrue);
    });

    test('a bookmark in a tracked insertion of a read heading does not', () {
      final String heading = _p(
        '<w:ins w:id="5" w:author="a"><w:bookmarkStart w:id="1" '
            'w:name="_Toc1"/>${_text('Giriş')}<w:bookmarkEnd w:id="1"/></w:ins>',
        'Balk1',
      );
      expect(canUpdate('${_loose()}$heading'), isTrue);
    });

    test('a hidden bookmark an entry names makes it false', () {
      String hidden(String name) =>
          '<w:customXml w:element="x"><w:p><w:bookmarkStart w:id="1" '
          'w:name="$name"/><w:bookmarkEnd w:id="1"/></w:p></w:customXml>';
      expect(canUpdate('${_loose()}${hidden('_Toc2')}'), isFalse);
      expect(canUpdate('${_loose()}${hidden('_Toc3')}'), isTrue);
      // Between the blocks it hides no heading.
      expect(
        canUpdate(
          '${_loose()}<w:bookmarkStart w:id="1" w:name="_Toc2"/>'
          '<w:bookmarkEnd w:id="1"/>',
        ),
        isTrue,
      );
    });

    test('a styles part that cannot be read makes it false', () {
      final DocxTableOfContents table = _open(
        _loose(),
        styles: '<w:styles',
      ).body.tablesOfContents.single;
      expect(table.canUpdate, isFalse);
      expect(_lines(table).first, 'null|Giriş|2|_Toc1');
    });
  });

  group('a view', () {
    test('it shows later edits of the entries', () {
      final DocxDocument doc = _open(_loose());
      final DocxTableOfContents table = doc.body.tablesOfContents.single;
      (doc.body.blocks[1] as DocxParagraph).addRun('!');
      expect(table.entries.last.pageText, '3!');
    });

    test('it shows what an undo, a redo and a failed edit leave', () {
      final DocxDocument doc = _open('${_loose()}${_p(_text('x'), 'Madde')}');
      final DocxTableOfContents table = doc.body.tablesOfContents.single;
      String? page() => table.entries.last.pageText;
      void edit() => (doc.body.blocks[1] as DocxParagraph).addRun('!');
      expect(page(), '3');
      final ChangeLog log = changeLogOf(doc);
      final ChangeSet set = log.transaction(edit);
      expect(page(), '3!');
      log.revertSet(set);
      expect(page(), '3');
      log.reapplySet(set);
      expect(page(), '3!');
      log.revertSet(set);
      expect(
        () => log.transaction(() {
          edit();
          expect(page(), '3!');
          throw const FormatException();
        }),
        throwsFormatException,
      );
      expect(page(), '3');
    });

    test('a removed contents table throws', () {
      final DocxDocument doc = _open(_loose());
      final DocxTableOfContents table = doc.body.tablesOfContents.single;
      final DocxBlock first = doc.body.blocks.first;
      doc.body.removeBlockAt(0);
      expect(() => table.instruction, throwsStateError);
      expect(() => table.entries, throwsStateError);
      expect(() => table.canUpdate, throwsStateError);
      expect(doc.body.tablesOfContents, isEmpty);
      doc.body.insertBlock(0, first);
      expect(_lines(table), _looseLines);
    });

    test('two views of one table are equal', () {
      final DocxBody body = _open('${_loose()}${_loose()}').body;
      expect(body.tablesOfContents, body.tablesOfContents);
      expect(body.tablesOfContents.first, isNot(body.tablesOfContents.last));
      expect(
        body.tablesOfContents.first.hashCode,
        body.tablesOfContents.first.hashCode,
      );
    });

    test('reading every member changes nothing', () {
      final Uint8List input = _docx(
        '${_sdt(_loose())}${_p(_text('x'), 'Balk1')}',
      );
      final DocxDocument doc = DocxDocument.open(input);
      for (final DocxTableOfContents t in doc.body.tablesOfContents) {
        expect(_lines(t), _looseLines);
        expect(t.canUpdate, isTrue);
        expect(t.instruction, _full);
      }
      final DocxResult saved = doc.save();
      expect(comparePackages(input, saved.bytes), isEmpty);
      expect(saved.warnings, isEmpty);
    });
  });
}
