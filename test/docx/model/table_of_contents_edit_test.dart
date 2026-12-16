// Tests of what an update of a table of contents is made from (decision 0032,
// point 3): the headings a table lists, their text and level, and the bookmark
// each entry links to. What Word itself lists in the open cases (a heading in
// a table cell, an empty one, a custom style's level) is compared in
// `table_of_contents_owner_test.dart`. The documents are built in memory, so
// these tests run on the web as well.
import 'dart:typed_data';

import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart'
    show changeLogOf, contentsSourceOf;
import 'package:jet_office/src/docx/model/inlines.dart'
    show newContentsBookmarkStart;
import 'package:jet_office/src/docx/model/table_of_contents.dart'
    show ContentsSource;
import 'package:jet_office/src/docx/model/table_of_contents_edits.dart';
import 'package:jet_office/src/docx/toc_instruction.dart';
import 'package:jet_office/src/opc/change_log.dart';
import 'package:jet_office/src/opc/ooxml.dart' show Ns;
import 'package:test/test.dart';

import '../../../tool/src/part_compare.dart';
import '../support/localized_document.dart';
import '../support/styles_documents.dart';
import '../support/template_documents.dart' show templateWithHeader;

/// The styles of a Turkish Word file: `Balk1` to `Balk3` are the headings,
/// `T1` to `T3` the entries; `Madde` is based on `heading 2`, and `DnguA` and
/// `DnguB` are based on each other.
final String _styles = stylesXmlOf(<String>[
  styleXml('paragraph', 'Normal', 'Normal', attributes: ' w:default="1"'),
  for (int i = 1; i <= 3; i++) ...<String>[
    styleXml(
      'paragraph',
      'Balk$i',
      'heading $i',
      children: '<w:pPr><w:outlineLvl w:val="${i - 1}"/></w:pPr>',
    ),
    styleXml('paragraph', 'T$i', 'toc $i'),
  ],
  styleXml(
    'paragraph',
    'Madde',
    'Madde',
    children: '<w:basedOn w:val="Balk2"/>',
  ),
  styleXml(
    'paragraph',
    'Numaral',
    'Numaral',
    children:
        '<w:basedOn w:val="Balk1"/>'
        '<w:pPr><w:numPr><w:numId w:val="1"/></w:numPr></w:pPr>',
  ),
  styleXml(
    'paragraph',
    'NumaralAlt',
    'NumaralAlt',
    children: '<w:basedOn w:val="Numaral"/>',
  ),
  styleXml('paragraph', 'DnguA', 'A', children: '<w:basedOn w:val="DnguB"/>'),
  styleXml('paragraph', 'DnguB', 'B', children: '<w:basedOn w:val="DnguA"/>'),
]);

Uint8List _docx(String body) => docxWithStyles(
  document:
      '<w:document xmlns:w="${Ns.w}"><w:body>$body'
      '<w:p><w:r><w:t>Son</w:t></w:r></w:p><w:sectPr/></w:body></w:document>',
  styles: _styles,
);

DocxDocument _open(String body) => DocxDocument.open(_docx(body));

String _run(String content) => '<w:r>$content</w:r>';

String _text(String text) => _run('<w:t xml:space="preserve">$text</w:t>');

String _p(String inner, [String? style, String pPr = '']) =>
    '<w:p><w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}$pPr'
    '</w:pPr>$inner</w:p>';

String _h(String text, [int level = 1]) => _p(_text(text), 'Balk$level');

String _mark(String type) => _run('<w:fldChar w:fldCharType="$type"/>');

String _begin([String instruction = r'TOC \o "1-3" \u']) =>
    '${_mark('begin')}'
    '${_run('<w:instrText xml:space="preserve">$instruction</w:instrText>')}'
    '${_mark('separate')}';

final String _end = _mark('end');

String _bookmark(String inner, String name, {int id = 1}) =>
    '<w:bookmarkStart w:id="$id" w:name="$name"/>$inner'
    '<w:bookmarkEnd w:id="$id"/>';

String _link(String text, String anchor) =>
    '<w:hyperlink w:anchor="$anchor">${_text(text)}${_run('<w:tab/>')}'
    '${_text('1')}</w:hyperlink>';

String _cell(String blocks) =>
    '<w:tc><w:tcPr><w:tcW w:w="0" w:type="auto"/></w:tcPr>$blocks</w:tc>';

String _table(String cells) =>
    '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="100"/></w:tblGrid>'
    '<w:tr>$cells</w:tr></w:tbl>';

String _sdt(String content) =>
    '<w:sdt><w:sdtPr/><w:sdtContent>$content</w:sdtContent></w:sdt>';

List<ContentsHeading> _headings(
  DocxDocument doc, [
  String instruction = r'TOC \o "1-3" \u',
]) => contentsHeadingsIn(
  contentsSourceOf(doc),
  parseTocInstruction(instruction)!,
  doc.styles,
);

/// Each heading as `level|text`.
List<String> _lines(String body, [String instruction = r'TOC \o "1-3" \u']) =>
    <String>[
      for (final ContentsHeading h in _headings(_open(body), instruction))
        '${h.level}|${h.text}',
    ];

/// The bookmark names of the headings of [doc], made where they lack one.
List<String> _names(DocxDocument doc, {Set<String> used = const <String>{}}) {
  final ContentsSource source = contentsSourceOf(doc);
  final List<ContentsHeading> headings = _headings(doc);
  final ContentsBookmarks bookmarks = ContentsBookmarks(source, used: used);
  return <String>[
    for (final ContentsHeading h in headings) bookmarks.nameFor(h),
  ];
}

/// Puts a heading `Bir` first in [doc].
void _headingFirst(DocxDocument doc) {
  final DocxParagraph heading = DocxParagraph.text('Bir');
  doc.body.insertBlock(0, heading);
  heading.style = doc.styles.ensure(DocxBuiltInStyle.heading1);
}

/// The inlines of [paragraph] as a line: `[` and `]` for bookmark marks, the
/// text of the others.
String _shape(DocxParagraph paragraph) => paragraph.inlines
    .map(
      (DocxInline i) => switch (i) {
        DocxBookmarkStart(:final String name) => '[$name ',
        DocxBookmarkEnd() => ']',
        _ => '<${i.text}>',
      },
    )
    .join();

DocxParagraph _paragraphAt(DocxDocument doc, int index) =>
    doc.body.blocks[index] as DocxParagraph;

void main() {
  group('which paragraphs are headings', () {
    test("a Turkish document's Balk1 counts, in the range only", () {
      final String body = '${_h('Bir')}${_h('İki', 2)}${_h('Üç', 3)}';
      expect(_lines(body, r'TOC \o "1-3"'), <String>['1|Bir', '2|İki', '3|Üç']);
      expect(_lines(body, r'TOC \o "2-2"'), <String>['2|İki']);
      expect(_lines(body, r'TOC \o'), hasLength(3));
    });

    test(r'a custom style based on heading 2 counts with \u', () {
      final String body = _p(_text('Madde 1'), 'Madde');
      expect(_lines(body), <String>['2|Madde 1']);
      expect(_lines(body, r'TOC \o "1-3"'), isEmpty);
      expect(_lines(body, r'TOC \o "1-1" \u'), isEmpty);
    });

    test(r"a paragraph's own outline level counts with \u", () {
      final String body = _p(_text('Elle'), null, '<w:outlineLvl w:val="4"/>');
      expect(_lines(body, r'TOC \u'), <String>['5|Elle']);
      expect(_lines(body), isEmpty);
      expect(
        _lines(_p(_text('Metin'), 'Madde', '<w:outlineLvl w:val="9"/>')),
        isEmpty,
        reason: 'body text set by hand',
      );
    });

    test('styles based on each other end the walk', () {
      expect(_lines(_p(_text('Döngü'), 'DnguA'), r'TOC \u'), isEmpty);
    });

    test('in reading order, through tables and content controls', () {
      expect(
        _lines(
          '${_h('A')}'
          '${_table('${_cell(_h('B', 2))}${_cell(_sdt(_h('C', 3)))}')}'
          '${_sdt(_h('D'))}${_h('E')}',
        ),
        <String>['1|A', '2|B', '3|C', '1|D', '1|E'],
      );
    });

    test('one in a header does not count', () {
      final DocxDocument doc = DocxDocument();
      doc.sections.last.header.addParagraph('Üst bilgi').style = doc.styles
          .ensure(DocxBuiltInStyle.heading1);
      expect(_headings(doc), isEmpty);
    });

    test('an empty heading gives no entry', () {
      expect(
        _lines(
          '${_p('', 'Balk1')}${_h('  ')}${_p(_run('<w:br/>'), 'Balk1')}'
          '${_h('Dolu')}',
        ),
        <String>['1|Dolu'],
      );
    });
  });

  group('around a contents table', () {
    test('what stands in one does not count', () {
      expect(
        _lines(
          '${_h('Önce')}${_p('${_begin()}${_text('Eski')}', 'Balk1')}'
          '${_h('İçinde')}${_table(_cell(_h('Hücre')))}${_p(_end)}'
          '${_h('Sonra')}',
        ),
        <String>['1|Önce', '1|Sonra'],
      );
    });

    test('a heading where the field begins or ends counts without it', () {
      expect(
        _lines(
          '${_p('${_text('Baş')}${_begin()}${_text('Eski')}', 'Balk1')}'
          '${_p('${_text('Eski')}$_end${_text('Son')}', 'Balk2')}',
        ),
        <String>['1|Baş', '2|Son'],
      );
    });

    test('one whose field is whole in the paragraph', () {
      expect(
        _lines(
          _p(
            '${_text('Baş')}${_begin()}${_text('Eski')}$_end${_text(' son')}',
            'Balk1',
          ),
        ),
        <String>['1|Baş son'],
      );
    });

    test('marks and text that share a run', () {
      const String begin =
          '<w:t>Baş</w:t><w:fldChar w:fldCharType="begin"/>'
          r'<w:instrText>TOC \u</w:instrText>'
          '<w:fldChar w:fldCharType="separate"/><w:t>Eski</w:t>';
      const String end =
          '<w:t>Eski</w:t><w:fldChar w:fldCharType="end"/><w:t>Son</w:t>';
      expect(
        _lines('${_p(_run(begin), 'Balk1')}${_p(_run(end), 'Balk1')}'),
        <String>['1|Baş', '1|Son'],
      );
    });

    test('another field in a heading shows its result', () {
      expect(
        _lines(
          _p(
            '${_text('Yıl ')}${_begin(' DATE ')}${_text('2026')}$_end',
            'Balk1',
          ),
        ),
        <String>['1|Yıl 2026'],
      );
    });
  });

  group('the text of a heading', () {
    test('a heading with a break is one line', () {
      expect(
        _lines(
          _p(
            '${_text('Uzun')}${_run('<w:br/>')}${_text('başlık')}'
                '${_run('<w:tab/>')}${_text('sonu')}',
            'Balk1',
          ),
        ),
        <String>['1|Uzun başlık sonu'],
      );
    });

    test('a page break before it leaves no space', () {
      expect(
        _lines(_p('${_run('<w:br w:type="page"/>')}${_text('Yeni')}', 'Balk1')),
        <String>['1|Yeni'],
      );
    });

    test("Word's own table of numbered headings is up to date", () {
      const String numbered = '<w:numPr><w:numId w:val="1"/></w:numPr>';
      final DocxDocument doc = _open(
        '${_p('${_begin()}${_link('1.</w:t><w:tab/><w:t>Kapsam', 'a')}', 'T1')}'
        '${_p(_link('2.</w:t><w:tab/><w:t>Süre', 'b'), 'T1')}'
        '${_p(_link('3.</w:t><w:tab/><w:t>Bedel', 'c'), 'T1')}'
        '${_p(_link('4.</w:t><w:tab/><w:t>Düz', 'd'), 'T1')}'
        '${_p(_end)}'
        '${_p(_text('Kapsam'), 'Balk1', numbered)}'
        '${_p(_text('Süre'), 'Numaral')}'
        '${_p(_text('Bedel'), 'NumaralAlt')}'
        '${_h('Düz')}',
      );
      final List<DocxContentsEntry> entries =
          doc.body.tablesOfContents.single.entries;
      expect(entries.first.text, '1.\tKapsam');
      final List<ContentsHeading> headings = _headings(doc);
      expect(
        <bool>[for (int i = 0; i < 4; i++) headings[i].isShownBy(entries[i])],
        <bool>[true, true, true, false],
        reason: 'the last heading has no number',
      );
      expect(headings[0].isShownBy(entries[1]), isFalse);
    });

    test('a list number taken off by hand is none', () {
      final DocxDocument doc = _open(
        _p(
          _text('Kapsam'),
          'Numaral',
          '<w:numPr><w:numId w:val="0"/></w:numPr>',
        ),
      );
      expect(_headings(doc).single.isNumbered, isFalse);
    });

    test('an entry of another level or text does not show it', () {
      final DocxDocument doc = _open(
        '${_p('${_begin()}${_link('Uzun başlık', 'a')}', 'T1')}'
        '${_p(_link('Uzun başlık', 'a'), 'T2')}${_p(_end)}'
        '${_p('${_text('Uzun')}${_run('<w:br/>')}${_text('başlık')}', 'Balk1')}',
      );
      final List<DocxContentsEntry> entries =
          doc.body.tablesOfContents.single.entries;
      final ContentsHeading heading = _headings(doc).single;
      expect(heading.isShownBy(entries[0]), isTrue);
      expect(heading.isShownBy(entries[1]), isFalse);
    });
  });

  group('bookmarks', () {
    test('a heading without one gets the first free name', () {
      final DocxDocument doc = _open('${_h('Bir')}${_h('İki', 2)}');
      expect(_names(doc), <String>['_Toc100000001', '_Toc100000002']);
      expect(_shape(_paragraphAt(doc, 0)), '[_Toc100000001 <Bir>]');
    });

    test('no bookmarkNameRepaired, and the saved marks pair', () {
      final DocxDocument doc = _open(_h('Bir'));
      _names(doc);
      final DocxResult saved = doc.save();
      expect(saved.warnings, isEmpty);
      final DocxParagraph p = _paragraphAt(DocxDocument.open(saved.bytes), 0);
      expect(_shape(p), '[_Toc100000001 <Bir>]');
      expect(
        (p.inlines.first as DocxBookmarkStart).id,
        (p.inlines.last as DocxBookmarkEnd).id,
      );
    });

    test('a second update adds no bookmark', () {
      final DocxDocument doc = _open('${_h('Bir')}${_h('İki')}');
      final List<String> names = _names(doc);
      expect(_names(doc), names);
      final Uint8List saved = doc.save().bytes;
      final DocxDocument again = DocxDocument.open(saved);
      expect(_names(again), names);
      expect(comparePackages(saved, again.save().bytes), isEmpty);
    });

    test('undo gives the input back', () {
      final Uint8List input = _docx('${_h('Bir')}${_h('İki')}');
      final DocxDocument doc = DocxDocument.open(input);
      final ChangeSet set = changeLogOf(doc).transaction(() => _names(doc));
      changeLogOf(doc).revertSet(set);
      expect(comparePackages(input, doc.save().bytes), isEmpty);
    });

    test('the one the old entry used, else the last _Toc one', () {
      final String body = _p(
        _bookmark(
          _bookmark(_bookmark(_text('Bir'), '_Toc7', id: 3), '_Toc5', id: 2),
          'Benim',
        ),
        'Balk1',
      );
      expect(_names(_open(body)), <String>['_Toc7']);
      expect(_names(_open(body), used: <String>{'_Toc5'}), <String>['_Toc5']);
      expect(_names(_open(body), used: <String>{'Benim'}), <String>['Benim']);
      expect(_names(_open(body), used: <String>{'Yok'}), <String>['_Toc7']);
    });

    test('one of the author alone is not used, and stays', () {
      final DocxDocument doc = _open(
        _p(_bookmark(_text('Bir'), 'Benim'), 'Balk1'),
      );
      expect(_names(doc), <String>['_Toc100000001']);
      expect(_shape(_paragraphAt(doc, 0)), '[Benim [_Toc100000001 <Bir>]]');
    });

    test('one inside a link of the heading counts', () {
      expect(
        _names(
          _open(
            _p(
              '<w:hyperlink w:anchor="x">${_bookmark(_text('Bir'), '_Toc9')}'
                  '</w:hyperlink>',
              'Balk1',
            ),
          ),
        ),
        <String>['_Toc9'],
      );
    });

    test('a name two headings share goes to the first', () {
      expect(
        _names(
          _open(
            '${_p(_bookmark(_text('Bir'), '_Toc9'), 'Balk1')}'
            '${_p(_bookmark(_text('İki'), '_toc9', id: 2), 'Balk1')}',
          ),
        ),
        <String>['_Toc9', '_Toc100000001'],
        reason: 'Word keeps the first bookmark of a name',
      );
    });

    test('a start without an end is no bookmark', () {
      expect(
        _names(
          _open(
            _p(
              '<w:bookmarkStart w:id="4" w:name="_Toc9"/>${_text('Bir')}',
              'Balk1',
            ),
          ),
        ),
        <String>['_Toc100000001'],
      );
    });

    test('an end in a later paragraph or between blocks is one', () {
      const String start = '<w:bookmarkStart w:id="4" w:name="_Toc9"/>';
      const String end = '<w:bookmarkEnd w:id="4"/>';
      for (final String after in <String>[_p(end), end]) {
        expect(
          _names(_open('${_p('$start${_text('Bir')}', 'Balk1')}$after')),
          <String>['_Toc9'],
        );
      }
    });

    test('a new name avoids every one of the body', () {
      expect(
        _names(
          _open(
            '<w:bookmarkStart w:id="4" w:name="_Toc100000001"/>'
            '<w:bookmarkEnd w:id="4"/>'
            '${_p(_bookmark('', '_TOC100000002', id: 5))}${_h('Bir')}',
          ),
        ),
        <String>['_Toc100000003'],
      );
    });

    test('a new name avoids one used in a header', () {
      final DocxDocument doc = DocxDocument.open(
        templateWithHeader(
          headerInline: _bookmark(_text('Üst'), '_Toc100000001'),
        ),
      );
      _headingFirst(doc);
      expect(_names(doc), <String>['_Toc100000002']);
    });

    test('a new name avoids one of an unsaved header', () {
      final DocxDocument doc = DocxDocument();
      doc.body.addParagraph('Bir').style = doc.styles.ensure(
        DocxBuiltInStyle.heading1,
      );
      final DocxParagraph p = doc.sections.last.header.addParagraph('');
      p.insertInline(0, newContentsBookmarkStart('_Toc100000001'));
      expect(_names(doc), <String>['_Toc100000002']);
    });

    test('where the field ends, it goes around the text outside', () {
      final DocxDocument doc = _open(
        '${_p('${_begin()}${_text('Eski')}', 'T1')}'
        '${_p('${_text('Eski')}$_end${_text('Son')}', 'Balk1')}',
      );
      expect(_names(doc), <String>['_Toc100000001']);
      expect(_shape(_paragraphAt(doc, 1)), '<Eski><>[_Toc100000001 <Son>]');
    });

    test('where the field begins, too', () {
      final DocxDocument doc = _open(
        '${_p('${_text('Baş')}${_begin()}${_text('Eski')}', 'Balk1')}'
        '${_p(_end)}',
      );
      _names(doc);
      expect(
        _shape(_paragraphAt(doc, 0)),
        startsWith('[_Toc100000001 <Baş>]<>'),
      );
    });

    test('text on both sides of the field: only the first is inside it', () {
      final DocxDocument doc = _open(
        _p(
          '${_text('Baş')}${_begin()}${_text('Eski')}$_end${_text('son')}',
          'Balk1',
        ),
      );
      expect(_headings(doc).single.text, 'Başson');
      _names(doc);
      expect(
        _shape(_paragraphAt(doc, 0)),
        allOf(startsWith('[_Toc100000001 <Baş>]<'), endsWith('<son>')),
      );
    });

    test('text that shares a run with a mark gets an empty one beside it', () {
      final DocxDocument doc = _open(
        '${_p('${_begin()}${_text('Eski')}', 'T1')}'
        '${_p(_run('<w:fldChar w:fldCharType="end"/><w:t>Son</w:t>'), 'Balk1')}',
      );
      _names(doc);
      expect(_shape(_paragraphAt(doc, 1)), '<Son>[_Toc100000001 ]');
    });

    test('one inside the field is not used: an update takes it away', () {
      final DocxDocument doc = _open(
        '${_p('${_begin()}${_text('Eski')}', 'T1')}'
        '${_p('${_bookmark(_text('Eski'), '_Toc9')}$_end${_text('Son')}', 'Balk1')}',
      );
      expect(_names(doc), <String>['_Toc100000001']);
    });

    test('a page break before the text stays before the bookmark', () {
      final DocxDocument doc = _open(
        _p('${_run('<w:br w:type="page"/>')}${_text('Yeni')}', 'Balk1'),
      );
      _names(doc);
      expect(_shape(_paragraphAt(doc, 0)), '<\n>[_Toc100000001 <Yeni>]');
    });

    test('a heading that holds the section break keeps it', () {
      final DocxDocument doc = _open(
        _p(_text('Bölüm'), 'Balk1', '<w:sectPr/>'),
      );
      _names(doc);
      expect(_paragraphAt(doc, 0).section, isNotNull);
      expect(doc.save().warnings, isEmpty);
    });

    test('two tables that list one heading share its bookmark', () {
      final DocxDocument doc = _open(_h('Bir'));
      final ContentsBookmarks bookmarks = ContentsBookmarks(
        contentsSourceOf(doc),
      );
      expect(bookmarks.nameFor(_headings(doc).single), '_Toc100000001');
      expect(
        bookmarks.nameFor(_headings(doc, r'TOC \o "1-1"').single),
        '_Toc100000001',
      );
      expect(_paragraphAt(doc, 0).inlines, hasLength(3));
    });
  });

  test('the names of a part that breaks are those before it broke', () {
    final Uint8List bytes = templateWithHeader(
      headerInline: '${_bookmark(_text('Üst'), '_Toc100000001')}</w:p><w:bozuk',
    );
    final DocxDocument doc = DocxDocument.open(bytes);
    _headingFirst(doc);
    expect(_names(doc), <String>['_Toc100000002']);
  });
}
